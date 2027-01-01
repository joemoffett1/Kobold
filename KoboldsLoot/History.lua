-- The farm rail and the visit table share one set of retained records.
local _,L=...
local K,C=L.K,L.K.c
local text,block,draw=K.text,K.block,K.draw
local floor,max,min=math.floor,math.max,math.min
local key=L.farmKey
local headings={dungeon="Dungeons",field="Open world",manual="Manual",mixed="Mixed"}
local priority={dungeon=1,field=2,manual=3,mixed=4}

-- Use the unfiltered history numbering even when the log is closed.
function L.visitNumber(run)
  if not run then return end
  local title,number=key(run),0
  for _,visit in ipairs(L.db.runs) do
    if key(visit)==title then number=number+1 end
    if visit==run then return number end
  end
end

function L.farmLabel(u)
  return u.lifetime and "All time" or u.archive and "Archived runs" or u.farm or headings[u.kind] or "All farms"
end


-- Checked and inspected visits are keyed by table identity. Index 1 can
-- become an entirely different run after deletion or automatic archiving.
function L.prepareHistory(u)
  local db=L.db
  local groups,byTitle,all,live,retained={},{},{},{},{}
  u.visitNumbers={}
  for i,run in ipairs(db.runs) do
    retained[run]=i
    local k=key(run)
    local g=byTitle[k]
    if not g then
      g={key=k,kind=run.kind,visits={},kills=0,elapsed=0}
      byTitle[k]=g
      groups[#groups+1]=g
    end
    g.name,g.last,g.index=L.runTitle(run),run,i
    if run.kind~=g.kind then g.kind="mixed" end
    -- Run again creates a manual visit. Keep a real place under its own
    -- heading with its own art, even if the most recent visit was manual.
    if run.kind=="dungeon" or run.kind=="field" then
      if g.autoKind and g.autoKind~=run.kind then g.autoKind="mixed" else g.autoKind=run.kind end
      if L.titleKey(L.runLocation(run))==k then g.place=run end
    end
    g.visits[#g.visits+1]=i
    u.visitNumbers[i]=#g.visits
    g.kills,g.elapsed=g.kills+run.kills,g.elapsed+run.elapsed
    all[#all+1]=i
    if u.checked[run] then live[run]=true end
  end
  u.checked=live
  if u.inspect and not retained[u.inspect] then
    u.inspect,u.pane,u.source,u.filterKind=nil,"visits",nil,nil
    u.item=nil
    if u.dialog then L.closeDialog(u) end
  end
  if u.farmKey and not byTitle[u.farmKey] then u.farmKey=nil end
  for _,g in ipairs(groups) do
    if g.place and g.autoKind~="mixed" then g.kind=g.autoKind end
  end
  table.sort(groups,function(a,b)
    if a.kind=="field" and b.kind=="field" then return a.key<b.key end
    if a.kind==b.kind then return a.index>b.index end
    return (priority[a.kind] or 5)<(priority[b.kind] or 5)
  end)
  u.groups,u.named=groups,byTitle
  local g=byTitle[u.farmKey]
  u.available=g and g.visits or all
  if u.kind and not g then
    u.available={}
    for _,index in ipairs(all) do
      if db.runs[index].kind==u.kind then u.available[#u.available+1]=index end
    end
  end
  local selected,checked={},0
  for _,i in ipairs(u.available) do
    if live[db.runs[i]] then checked=checked+1 selected[i]=true end
  end
  if checked==0 then for _,i in ipairs(u.available) do selected[i]=true end end
  u.checkedCount=checked
  if u.inspect then selected={[retained[u.inspect]]=true}
  elseif u.archive and db.past then selected={[0]=true} end
  u.runSelection=selected
  u.single=u.inspect
  u.farm=u.inspect and L.runTitle(u.inspect) or g and g.name or nil
  u.selected=selected
  if u.lifetime then u.selected=nil u.single=nil u.farm=nil end
  u.activeKey=not (u.lifetime or u.archive) and (u.inspect and key(u.inspect) or u.farmKey) or nil
  u.comparing=u.tab=="runs" and u.pane=="visits"
  u.expenses=u.tab=="runs" and u.pane=="costs"
  u.allGroup={name="All farms",visits=all,elapsed=0,kills=0}
  for _,group in ipairs(groups) do
    u.allGroup.elapsed=u.allGroup.elapsed+group.elapsed
    u.allGroup.kills=u.allGroup.kills+group.kills
  end
end

-- Price references are shared with the summary. Reload a skipped AH lookup
-- when the same item is needed as a replacement cost.
function L.priceFor(u,id,forCost)
  local variant=L.db.variants[id]
  u.visibleItems[variant and variant.id or id]=true
  local q=u.prices[id]
  if not q or forCost and q.skippedAH then
    q=L.lookup(id,forCost) or {}
    u.prices[id]=q
  end
  return q
end

local function runValue(u,run)
  if u.savedValues[run] then return u.savedValues[run] end
  local value,partial,cost=0,false
  for _,source in pairs(run.rows) do
    for id,qty in pairs(source.items) do
      if id==0 then value=value+qty
      else
        local each=L.unit(L.priceFor(u,id),L.db.edits[id] or L.db.mode)
        if each then value=value+each*qty else partial=true end
      end
    end
  end
  if run.supplies then
    cost=0
    for id,qty in pairs(run.supplies) do
      local each=L.costUnit(L.priceFor(u,id,true),L.db.costEdits[id])
      if not each then cost=nil break end
      cost=cost+each*qty
    end
  end
  local net=L.netReturn(value,cost,partial,run.costPartial)
  local row={value=value,partial=partial,cost=cost,net=net}
  u.savedValues[run]=row
  return row
end

local function stamp(run,fmt)
  return run.started and L.call(date,fmt,run.started) or "Saved"
end

local function check(b,x,y,w,h,on,partial)
  K.at(b,b:GetParent(),x,y,w,h)
  K.clear(b)
  local l,t=floor((w-16)/2),floor((h-16)/2)
  block(b,"box",l,t,16,16,on and C.gold or C.metal,1,-2)
  if not on then block(b,"in",l+1,t+1,14,14,C.band,1,-1)
  elseif partial then block(b,"dash",l+3,t+7,10,2,C.tree)
  else
    for i=0,3 do block(b,"a"..i,l+2+i,t+7+i,2,3,C.dark) end
    for i=0,7 do block(b,"b"..i,l+5+i,t+10-i,2,3,C.dark) end
  end
  b:Show()
end

local function toggleRun(u,run)
  u.checked[run]=not u.checked[run] or nil
  L.refresh()
end

local function farmOptions(u)
  local options={{id="all",name="All farms",note=K.count(#L.db.runs,"run")}}
  for _,kind in ipairs({"dungeon","field","manual"}) do
    options[#options+1]={id="kind:"..kind,name=headings[kind],note="Type"}
  end
  for _,g in ipairs(u.groups) do
    options[#options+1]={id="farm:"..g.key,name=g.name,note=K.count(#g.visits,"run")}
  end
  if L.db.past then options[#options+1]={id="archive",name="Archived runs",note=K.count(L.db.past.runs,"run")} end
  return options
end

function L.historyControls(u)
  local p=u.body
  u.sessions,u.visits=K.list(p),K.list(p)
  u.visitHead,u.visitKey,u.visitDesc={},"started",true
  u.allFarms=K.button(p,function() L.openFarm(nil) end,
    "Compare retained runs across all farms. All time also includes archived and outside kills.")
  u.archiveButton=K.button(p,function() L.openFarm(nil,true) end,"Older runs kept together as one total")
  u.farmMenu=K.picker(p,function(id)
    L.openFarm(id:match("^farm:(.*)"),id=="archive",id:match("^kind:(.*)"))
  end)
  u.farmPicker=K.button(p,function(b)
    local id=u.archive and "archive" or u.activeKey and "farm:"..u.activeKey or u.kind and "kind:"..u.kind or "all"
    u.farmMenu:Open(b,farmOptions(u),id,275)
  end,"Choose a farm")
  u.clearChecks=K.button(p,function() u.checked={} L.refresh() end,"Return to the entire farm")
  u.checkAll=K.button(p,function()
    local want=u.checkedCount<#u.available
    u.checked={}
    if want then for _,index in ipairs(u.available) do u.checked[L.db.runs[index]]=true end end
    L.refresh()
  end,"Select or clear all visits in this list")
  for _,name in ipairs({"zone","started","duration","kills","value","hourly","net","cost"}) do
    u.visitHead[name]=K.button(p,function()
      if u.visitKey==name then u.visitDesc=not u.visitDesc else u.visitDesc=name~="zone" end
      u.visitKey,u.visits.offset=name,0
      L.paint()
    end)
  end
end

local function farmRow(u)
  local row=K.frame(u.sessions.frame)
  row.pick=K.button(row,function() L.openFarm(row.group.key) end,function()
    local g=row.group
    return g.name.."\n"..K.count(#g.visits,"run").."   ·   "..K.count(g.kills,"kill")..
      "\n"..K.time(g.seconds).."    "..K.cash(g.value)..(g.partial and " (partial)" or "")..
      "\nValue per hour   "..K.cash(L.hourly(g.value,g.seconds))
  end)
  row.shuffle=K.button(row,function()
    K.shuffleArt(row.group.last)
    L.paint()
    L.refreshPop()
  end,"Choose a different illustration for this farm")
  return row
end

local function rate(u,b,g,now)
  if not g.value then
    g.value=0
    for _,index in ipairs(g.visits) do
      local v=runValue(u,L.db.runs[index])
      g.value,g.partial=g.value+v.value,g.partial or v.partial
    end
    g.live=g.visits[#g.visits]==#L.db.runs
  end
  local elapsed=g.elapsed+(g.live and L.db.since and max(0,now-L.db.since) or 0)
  g.seconds=elapsed
  local hourly=L.hourly(g.value,elapsed)
  local label=K.count(#g.visits,"run")
  local field=b.lootParts.meta
  local available=field:GetWidth()
  local compact=available<185
  local size=compact and 12 or u.size
  K.font(field,size)
  if hourly then
    local rate=compact and hourly>=10000 and hourly-hourly%100 or hourly
    label=label.."  ·  "..(g.partial and "~" or "")
    field:SetText(label..K.cash(rate,true).." / hr")
    local used=L.call(field.GetUnboundedStringWidth,field) or field:GetStringWidth() or 0
    if used>available then
      K.font(field,12)
      field:SetText(label..K.cash(rate,true).."/hr")
    end
  else field:SetText(label) end
end

local function paintFarm(u,b,g,w,h,on)
  K.clear(b)
  b:Show()
  local pad=w<200 and 11 or 16
  if g.last then K.placeArt(b,"place",g.place or g.last,0,0,w,h) end
  if on then
    block(b,"light",0,0,w,h,C.gold,.07,5)
    block(b,"active",0,0,3,h,C.gold,1,6)
  end
  local y=floor((h-48)/2)
  text(b,"name",pad,y,w-2*pad,25,g.name,on and C.gold or C.title,w<200 and 16 or u.size+4,nil,true)
  text(b,"meta",pad,y+26,w-2*pad,21,"",on and C.ink or C.dim,u.size)
  rate(u,b,g,L.now())
end

local sectionHeight=26
local function section(groups,index,first)
  local kind=groups[index].kind
  return first or kind=="manual" or groups[index-1].kind~=kind
end

-- Scrolling moves one farm at a time. Reserve the heading separately and
-- use the same page size at every offset so the scrollbar stays put.
local function farmPage(groups,room,step)
  local count=floor((room-sectionHeight)/step)
  for start=1,#groups do
    local left=room
    for i=start,min(start+count-1,#groups) do
      left=left-step-(section(groups,i,i==start) and sectionHeight or 0)
      if left<0 then count=i-start break end
    end
  end
  return max(count,1)
end

function L.rail(u,w,h)
  local p,a=u.body,u.sessions
  if w==0 then
    K.dropdown(u.farmPicker,8,5,179,29,L.farmLabel(u),true,"link")
    draw(u.ah,189,5,72,29,"AH first",L.db.mode=="ah","tab",12)
    draw(u.vendor,261,5,70,29,"Vendor",L.db.mode=="vendor","tab",12)
    return
  end
  block(p,"rail",0,0,w,h,C.tree,1,-6)
  block(p,"railLine",w-1,0,1,h,C.line,1,-5)
  K.at(u.allFarms,p,0,0,w-1,70)
  paintFarm(u,u.allFarms,u.allGroup,w-1,70,not u.activeKey and not u.lifetime and not u.archive and not u.kind)
  K.dropdown(u.farmPicker,w-40,4,36,34,"",false,"link")
  local footer=L.db.past and 76 or 42
  local step=u.size==13 and 74 or 80
  local room=h-70-footer
  local available=farmPage(u.groups,room,step)
  if u.reveal then
    for i,g in ipairs(u.groups) do
      if g.key==u.activeKey then a.offset=min(i-1,max(a.offset,i-available)) end
    end
    u.reveal=nil
  end
  local used=a.layout(0,70,w-1,room,#u.groups,step,available)
  local top=0
  for i=1,used do
    local row=a.rows[i] or farmRow(u)
    a.rows[i]=row
    local g=u.groups[i+a.offset]
    row.group=g
    local head=section(u.groups,i+a.offset,i==1)
    local y=head and sectionHeight or 0
    K.at(row,a.frame,0,top,a.width,step+y)
    top=top+step+y
    row:Show()
    K.clear(row)
    if head then text(row,"tag",16,0,a.width-83,sectionHeight,(headings[g.kind] or "Other"):upper(),C.dim,12) end
    row.shuffle:SetShown(g.kind=="manual")
    if g.kind=="manual" then draw(row.shuffle,a.width-73,0,68,sectionHeight,"Shuffle",false,"link",12) end
    K.at(row.pick,row,0,y,a.width,step-4)
    paintFarm(u,row.pick,g,a.width,step-4,u.activeKey==g.key)
  end
  if L.db.past then draw(u.archiveButton,12,h-footer,w-24,32,"Archived runs",u.archive,"link") end
  local left=floor(w/2)
  draw(u.ah,8,h-39,left-8,32,"AH first",L.db.mode=="ah","tab",13)
  draw(u.vendor,left,h-39,w-9-left,32,"Vendor",L.db.mode=="vendor","tab",13)
end

function L.historyClock(u,now)
  if u.sessions.frame:IsShown() then
    if u.allGroup.live then rate(u,u.allFarms,u.allGroup,now) end
    for i=1,u.sessions.used or 0 do
      local r=u.sessions.rows[i]
      if r.group.live then rate(u,r.pick,r.group,now) end
    end
  end
  if u.comparing and u.visitTime~=now and u.visitBounds then L.paintVisits(u,unpack(u.visitBounds)) end
end

local function comparisons(u,now)
  local rows={}
  for _,i in ipairs(u.available) do
    local run=L.db.runs[i]
    local live=run==L.tracking:current()
    local duration=live and L.elapsed(L.db,now) or run.elapsed
    local v=runValue(u,run)
    local amount=v.value
    if u.netRate then amount=v.net end
    rows[#rows+1]={index=i,run=run,number=u.visitNumbers[i],started=run.started or 0,
      zone=u.visitKey=="zone" and L.titleKey(L.runLocation(run) or L.runTitle(run)) or nil,
      live=live,duration=duration,kills=run.kills,value=v.value,cost=v.cost,net=v.net,
      partial=v.partial,hourly=L.hourly(amount,duration)}
  end
  table.sort(rows,function(a,b)
    local x,y=a[u.visitKey],b[u.visitKey]
    if x==y and u.visitKey=="zone" and a.started~=b.started then return a.started>b.started end
    if x==y then return a.index>b.index end
    if x==nil then return false end
    if y==nil then return true end
    if u.visitDesc then return x>y end
    return x<y
  end)
  return rows
end

local function visitRow(u)
  local b=K.button(u.visits.frame,function(self) L.inspectRun(self.run) end,function(self)
    local v=self.visit
    local r=v.run
    local s={L.runTitle(r).."  #"..v.number,stamp(r,"%b %d, %Y   %H:%M").."    "..(r.reason or ""),
      K.count(v.kills,"kill").."   ·   "..K.time(v.duration).."   ·   "..K.cash(v.value)}
    local zone,spot=L.runLocation(r),L.landmark(r)
    if spot or zone and zone~=L.runTitle(r) then s[#s+1]=zone..(spot and "  ·  "..spot or "") end
    if v.partial then s[#s+1]="Unpriced drops excluded" end
    if r.supplies then
      s[#s+1]="Supplies    "..K.cash(v.cost).."     Net    "..K.cash(v.net)
      if r.costPartial then s[#s+1]="Some usage was not recorded" end
    end
    if r.cleared then s[#s+1]="Cleared at "..K.time(r.cleared) end
    if r.bosses then
      for _,boss in ipairs(r.bosses) do
        s[#s+1]=K.time(boss.at or 0).."    "..(boss.name or "Boss")
      end
    end
    s[#s+1]="Open this run's loot"
    return table.concat(s,"\n")
  end)
  b.check=K.button(b,function() toggleRun(u,b.run) end,"Include or remove this visit")
  return b
end

local function visitColumns(u,rw)
  local money=rw>=810 and 136 or 118
  local cols={{"started","Started",0},{"duration","Time",85},{"kills","Kills",68},{"value","Value",money}}
  if u.hasCosts and rw>=945 then
    cols[#cols+1]={"cost","Costs",117}
    if rw>=1050 then cols[#cols+1]={"net","Net",money} end
  end
  cols[#cols+1]={"hourly",u.netRate and "Net / hr" or "Value / hr",money+12}
  local remain=rw-60
  for _,c in ipairs(cols) do remain=remain-c[3] end
  cols[1][3]=remain
  return cols
end

function L.paintVisits(u,x,y,w,h)
  local a,now,z=u.visits,L.now(),u.size
  u.visitTime,u.visitBounds=now,{x,y,w,h}
  local rows=comparisons(u,now)
  a.data=rows
  local step=z>13 and 50 or 46
  local used=a.layout(x,y+34,w,h-34,#rows,step)
  local columns=visitColumns(u,a.width)
  if not used or used==0 then
    text(u.body,"noRuns",x,y+45,w,55,"Start a run or enter a dungeon to record your first visit.",C.dim,15,"CENTER")
    return
  end
  check(u.checkAll,x,y,34,34,u.checkedCount>0,u.checkedCount<#rows)
  local left=36
  for _,col in ipairs(columns) do
    local k,label,width=unpack(col)
    col.x=left
    local inset=0
    if k=="started" and not u.farmKey then
      inset=55
      K.heading(u.visitHead.zone,x+left,y,inset,34,"Zone",u.visitKey=="zone",u.visitDesc,true)
    end
    K.heading(u.visitHead[k],x+left+inset,y,width-inset,34,label,k==u.visitKey,u.visitDesc,k=="started")
    left=left+width
  end
  for i=1,used do
    local b=a.rows[i] or visitRow(u)
    a.rows[i]=b
    local v=rows[i+a.offset]
    b.visit,b.run=v,v.run
    local on=u.checked[v.run]
    K.at(b,a.frame,0,(i-1)*step,a.width,step)
    K.clear(b)
    b:Show()
    block(b,"bg",0,0,a.width,step,on and C.lit or i%2==0 and C.alt or C.row,1,-4)
    check(b.check,0,0,34,step,on)
    local first=columns[1][3]
    local dateText=stamp(v.run,"%b %d   %H:%M")
    local label=v.live and (L.db.since and "Live" or "Paused") or "#"..v.number
    if not u.farmKey then
      local title=L.runTitle(v.run)
      local zone=v.zone and L.runLocation(v.run)
      if zone and zone~=title then title=zone.."  ·  "..title end
      text(b,"name",39,2,first-9,22,title,C.title,z+1)
      text(b,"date",39,23,first-9,20,label.."   "..dateText,v.live and C.live or C.dim,12)
    else
      local n=v.live and 61 or 44
      text(b,"name",39,0,n-2,step,label,v.live and C.live or C.title,z+1)
      text(b,"date",39+n,0,first-n-8,step,dateText,C.dim,z)
    end
    for j=2,#columns do
      local col=columns[j]
      local k=col[1]
      local amount=v[k]
      local s=k=="duration" and K.time(amount) or k=="kills" and K.num(amount) or K.cash(amount,col[3]<125)
      if (k=="value" or k=="hourly" and not u.netRate) and v.partial or k=="cost" and v.run.costPartial and amount then
        s="~"..s
      end
      local c=not amount and C.dim or k=="net" and (amount<0 and C.bad or C.live) or C.ink
      text(b,k,col.x+4,0,col[3]-9,step,s,c,z+1,"RIGHT")
    end
    text(b,"open",a.width-20,0,20,step,">",C.metal,12,"CENTER")
  end
end
