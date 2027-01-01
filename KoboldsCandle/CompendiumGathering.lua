-- Gathering and quest objects share CandleMap. A source can be known in a zone
-- even when its total population or exact positions are unavailable.
local NS=KoboldsCandleNS
local Items=NS.CompendiumItemActions
local G={}
NS.CompendiumGathering=G
local trades={{182,"Herbalism"},{186,"Mining"},{393,"Skinning"},{356,"Fishing"}}
local PD=NS.WikiProfData
local min,max,floor=math.min,math.max,math.floor
local function byName(a,b) return a.label<b.label end
local function slug(name) return name:lower():gsub("'",""):gsub("[^%w]+","-"):gsub("%-$","") end
function G.count(n) return n==nil and "?" or tostring(n) end

-- Combine duplicate objects, e.g. the three records for Gold Vein. Prefer
-- Gold Ore to incidental drops even when it is not first in the loot table.
local cached,index
local function catalog(data)
  if data==cached then return index end
  local all={byId={},available={},counts={}}
  local k=KoboldDB
  if k and k.zones and k.zone then
    for _,key in ipairs(k.zones()) do
      local z=k.zone(key)
      if z and z.kind=="zone" and z.map and z.map~=947 and z.map~=1414 and z.map~=1415 and PD.zoneName(z.map) then all.available[z.map]=0 end
    end
  end
  for _,trade in ipairs(trades) do
    local id=trade[1]
    local rows,seen={},{}
    all[id]=rows
    local function add(src,name,item)
      local r=seen[name]
      if not r then
        r={label=name,key=slug(name),sources={},zones={},item=item,skill=src.skill}
        rows[#rows+1]=r
        seen[name]=r
      end
      r.sources[#r.sources+1]=src
      for _,z in ipairs(src.zones or {}) do
        if z.map then
          local t=r.zones[z.map] or {n=0}
          r.zones[z.map]=t
          if z.count then t.n=t.n+z.count else t.unknown=true end
        end
      end
      if src.kind~="node" then
        all.byId[item]=id
        all.byId[r.key]=id
        all.byId["id"..item]=r.key
      end
      if src.kind=="node" then
        all.byId[src.src]=id
        all.byId[r.key]=id
        all.byId["id"..src.src]=r.key
      end
    end
    for _,s in ipairs((data.of[id] or {}).sources or {}) do
      if s.kind=="node" then
        local name=s.name or ("Node "..s.src)
        local target=name:gsub(" Deposit$"," Ore"):gsub(" Vein$"," Ore"):gsub("^Small ",""):gsub("^Rich ","")
        local item
        for _,it in ipairs(s.items) do
          local n=(PD.item(it.item) or {}).name
          if n==target or n==name or not item then item=it.item end
        end
        add(s,name,item)
      else
        for _,it in ipairs(s.items) do
          add(s,(PD.item(it.item) or {}).name or ("Item "..it.item),it.item)
        end
      end
    end
    local counts={}
    all.counts[id]=counts
    for _,r in ipairs(rows) do
      r.pick="pick:"..id..":"..r.key
      local product=r.item and PD.item(r.item)
      r.yieldName=product and product.name
      r.lower=r.label:lower()
      r.product=(r.yieldName or ""):lower()
      r.ids={}
      if r.item then r.ids[tostring(r.item)]=true end
      for _,source in ipairs(r.sources) do
        if source.kind=="node" then r.ids[tostring(source.src)]=true end
      end
      for map in pairs(r.zones) do
        counts[map]=(counts[map] or 0)+1
        all.available[map]=(all.available[map] or 0)+1
      end
    end
    table.sort(rows,function(a,b)
      if a.skill~=b.skill then return (a.skill or 9999)<(b.skill or 9999) end
      return byName(a,b)
    end)
  end
  cached,index=data,all
  return all
end

function G.groups(points,size)
  local groups,cells={},{}
  for _,p in ipairs(points) do
    local x,y=floor(p.x/size),floor(p.y/size)
    local group
    for dx=-1,1 do
      for dy=-1,1 do
        local g=cells[(x+dx)..":"..(y+dy)]
        if g and math.abs(p.x-g.x)<size and math.abs(p.y-g.y)<size then group=g break end
      end
      if group then break end
    end
    if not group then
      group={x=p.x,y=p.y,points={}}
      groups[#groups+1]=group
      cells[x..":"..y]=group
    end
    group.points[#group.points+1]=p
  end
  return groups
end

local function pickKey(trade,key)
  return "pick:"..trade..":"..key
end
local draw
local function change(ctx,key,value)
  local s=ctx.state
  s[key]=value
  s.scroll,s.rowOffset=0,0
  if key=="map" then s.yieldOffset,s.coordOffset=0,0 end
  ctx.refresh()
end
local function zoneRows(ctx,m,maps)
  for id,n in pairs(maps) do
    local map=id
    local name=PD.zoneName(id) or ("Map "..id)
    local unit=ctx.kind=="object" and (n==1 and "position" or "positions")
      or #m.picks>0 and "selected" or (n==1 and "resource" or "resources")
    m.zones[#m.zones+1]={label=name,name=name,key="m"..id,count=n,map=id,tip=name.."  /  "..n.." "..unit,
      selected=ctx.state.map==map,action=function() change(ctx,"map",map) end}
  end
  table.sort(m.zones,byName)
end
local function drop(row,kind,id,owner)
  local item=kind=="item" and id or nil
  local name=row.name or (item and PD.item(item) or {}).name or (kind.." "..id)
  return {label=name,item=item,link={kind=kind,id=id},owner=owner,
    rate=row.chance and string.format("%.2f",row.chance):gsub("%.?0+$","").."%" or "Unknown"}
end
local function addYield(m,r,source)
  if source.kind=="node" then
    for _,entry in ipairs(NS.WikiData.objectDrops(source.src) or {}) do
      local k=r.key..":"..entry.item
      if not m.seen[k] then
        m.seen[k]=true
        m.yields[#m.yields+1]=drop(entry,"item",entry.item,r.label)
      end
    end
  else
    for _,it in ipairs(source.items) do
      if it.item==r.item then
        local creature=source.kind=="creature"
        m.yields[#m.yields+1]=drop({name=creature and source.name or r.label,chance=it.chance},
          creature and "creature" or "item",creature and source.src or r.item,r.label)
      end
    end
  end
end
-- A filter edit shouldn't decompress every selected source again. Keep
-- decoded positions for just the last zone, scoped to this catalog.
local function positions(all,source,map)
  if all.lastMap~=map then all.lastMap,all.lastPoints=map,{} end
  local pts=all.lastPoints[source]
  if not pts then
    pts=PD.sourcePoints(source,map) or {}
    all.lastPoints[source]=pts
  end
  return pts
end
local function build(ctx)
  local s=ctx.state
  local m={title="Gathering",yields={},seen={},zones={},resources={},picks={},points={},tabs={},selected=0,ctx=ctx}
  local function tab(label,active,action) m.tabs[#m.tabs+1]={label=label,active=active,action=action} end
  m.world=function() change(ctx,"map",nil) end
  local function finish()
    -- The map can retain several resources and switch trades in place. Use
    -- the visible trade as the parent, never the first node's stale name.
    if m.profession then
      m.pageTrail={{text="Professions",kind="profs"},
        {text=m.professionName,kind="profession",id=m.profession.id},{text=m.title}}
    elseif ctx.kind=="object" then
      m.pageTrail={{text=m.title}}
    end
    m.ownHeader=true
    m.customKey="Gathering"
    m.custom=function(host,w,h) draw(host,w,h,m) end
    return m
  end
  if ctx.kind=="object" then
    local id=tonumber(ctx.id)
    local obj=id and NS.DB.object(id)
    if not obj then return {title="Object",empty="No object record available."} end
    m.title=obj.name or ("Object "..id)
    m.subtitle="Object  /  "..id
    local maps={}
    for map,points in pairs(obj.spawns or {}) do maps[map]=#points end
    zoneRows(ctx,m,maps)
    if not s.started then
      s.started=true
      s.map=m.zones[1] and m.zones[1].map
      if m.zones[1] then m.zones[1].selected=true end
    end
    tab("World",not s.map,m.world)
    if s.map then
      m.openZone={kind="place",id=s.map}
      tab("Zone",false,m.openZone)
    end
    m.contents,m.locations={},{}
    for _,entry in ipairs(NS.WikiData.objectDrops(id) or {}) do
      m.contents[#m.contents+1]=drop(entry,"item",entry.item)
    end
    for _,p in ipairs((obj.spawns or {})[s.map] or {}) do
      local pos={x=p[1],y=p[2],label=m.title,map=s.map}
      m.points[#m.points+1]=pos
      m.locations[#m.locations+1]={label=string.format("%.1f, %.1f",pos.x,pos.y),
        action=function() NS.WikiMap.show(pos) end}
    end
    return finish()
  end

  local data=PD.data()
  if not data.ready then return {title=m.title,empty="Reading gathering sources..."} end
  local all=catalog(data)
  if not s.started then
    local node,zone=tostring(ctx.id):match("^([^/]+)/(%d+)$")
    local id=tonumber(node or ctx.id) or node or ctx.id
    local prof=ctx.kind=="node" and all.byId[id] or tonumber(ctx.id)
    if ctx.kind=="node" and not all.byId[id] then return {title="Resource",empty="No matching resource."} end
    s.trade=all[prof] and prof or 182
    if ctx.kind=="node" then s[pickKey(s.trade,all.byId["id"..id] or id)]=true end
    s.started=true
    s.map=tonumber(zone or ctx.variant)
  end
  tab("Professions",false,{kind="profs"})
  for _,trade in ipairs(trades) do
    local id=trade[1]
    if id==s.trade then
      m.profession={kind="profession",id=id}
      m.professionName=trade[2]
    end
    tab(trade[2],s.trade==id,function() s.q=nil s.pickPage=1 change(ctx,"trade",id) end)
    if s.map then m.tabs[#m.tabs].count=all.counts[id][s.map] or 0 end
  end
  tab("World",not s.map,m.world)
  tab("Reset",false,function(currentOnly)
    for _,trade in ipairs(trades) do
      if not currentOnly or trade[1]==s.trade then
        for _,r in ipairs(all[trade[1]]) do s[r.pick]=nil end
      end
    end
    s.pickPage=1
    change(ctx,"q",nil)
  end)
  m.filter={value=s.q or "",placeholder="Find a resource",change=function(v) change(ctx,"q",v) end}
  local rows=all[s.trade]
  if #rows==0 then m.empty="No gathering data for this profession." return m end
  local maps={}
  for map in pairs(all.available) do maps[map]=0 end
  local hidden,absent=0,{}
  local query=(s.q or ""):lower():match("^%s*(.-)%s*$")
  m.active,m.unmapped=0,0
  for _,trade in ipairs(trades) do
    local tid=trade[1]
    for _,r in ipairs(all[tid]) do
      local key=r.pick
      local selected=s[key]
      local match=tid==s.trade and (r.lower:find(query,1,true) or r.product:find(query,1,true) or r.ids[query])
      if selected or match then
        local z=r.zones[s.map]
        local rec={zones=r.zones,trade=tid,label=r.label,item=r.item,selected=selected,skill=r.skill,
          count=z and (z.unknown and "?" or z.n) or "-",
          action=function() s[key]=not s[key] s.yieldOffset=0 ctx.refresh() end}
        if match and (next(r.zones) or selected) then
          local bucket=(s.map and not z) and absent or m.resources
          bucket[#bucket+1]=rec
        end
        if selected then
          for map in pairs(r.zones) do maps[map]=maps[map]+1 end
          if tid==s.trade then m.selected=m.selected+1 end
          if not match then hidden=hidden+1 end
          rec.yieldName=r.yieldName
          m.picks[#m.picks+1]=rec
          if z then
            m.active=m.active+1
            local before=#m.points
            for _,source in ipairs(r.sources) do
              for _,location in ipairs(source.zones) do
                if location.map==s.map then
                  addYield(m,r,source)
                  for _,p in ipairs(positions(all,source,s.map)) do
                    m.points[#m.points+1]={x=p[1],y=p[2],item=r.item,label=r.label}
                  end
                  break
                end
              end
            end
            if #m.points==before then m.unmapped=m.unmapped+1 end
          end
        end
      end
    end
  end
  m.present=#m.resources
  for _,rec in ipairs(absent) do m.resources[#m.resources+1]=rec end
  m.total=all.available[s.map] or 0
  zoneRows(ctx,m,#m.picks==0 and all.available or maps)
  local n=#m.resources
  m.subtitle=#m.picks.." selected   /   "..n..(n==1 and " match" or " matches")
  if hidden>0 then m.subtitle=m.subtitle.."   /   "..hidden.." hidden" end
  return finish()
end
G.build=build
NS.Redesign.register("Gathering",build)

-- A bounded pool per visible column, plus one native map and its marker pool.
local Skin=NS.Skin
local gold,ink,muted={1,.83,.51},{.94,.88,.77},{.72,.65,.54}
local dark,brown,chosen={.061,.054,.048},{.095,.085,.078},{.25,.19,.115}
local function at(o,parent,x,y,w,h)
  o:ClearAllPoints()
  o:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
  o:SetSize(max(1,w),max(1,h))
  o:Show()
end
local function label(fs,parent,value,x,y,w,h,color)
  at(fs,parent,x,y,w,h)
  Skin.ink(fs,color or ink)
  fs:SetText(value)
  if Skin.textWidth(fs,"body")>w then
    local short=value
    repeat
      short=short:gsub("[^\128-\191][\128-\191]*$","")
      fs:SetText(short.."...")
    until #short==0 or Skin.textWidth(fs,"body")<=w
  end
end
local textures={}
function G.itemIcon(item)
  if textures[item] then return textures[item] end
  local rec=KoboldDB and KoboldDB.item and KoboldDB.item(item)
  local file=rec and tonumber(rec.icon)
  if file and file>0 then textures[item]=file return file end
  return NS.WikiPage.icon({item=item,fallback="Interface\\Icons\\INV_Misc_QuestionMark"}).file
end
local function icon(pic,parent,item,x,y,size)
  local t=item and {file=G.itemIcon(item)}
  if t and t.file then
    pic:SetTexture(t.file)
    pic:SetTexCoord(.07,.93,.07,.93)
    at(pic,parent,x,y,size,size)
  else pic:Hide() end
end
local function button(parent)
  local b=CreateFrame("Button",nil,parent)
  b.fill=Skin.rect(b,dark)
  b.fill:SetAllPoints(b)
  b.pic=b:CreateTexture(nil,"ARTWORK")
  b.text=Skin.text(b,"pgBody")
  b.count=Skin.text(b,"pgBody")
  b.count:SetJustifyH("RIGHT")
  Skin.rect(b,gold,"HIGHLIGHT",0,.14):SetAllPoints(b)
  b:SetScript("OnEnter",function()
    if not Items.enter(b) and b.tip then Skin.tipShow(b,b.tip) end
    if b.hover then b.hover(true) end
  end)
  b:SetScript("OnLeave",function()
    if not Items.leave(b) then Skin.tipHide() end
    if b.hover then b.hover(false) end
  end)
  b:SetScript("OnHide",function() Items.bind(b,nil) end)
  Items.wire(b,function(_,which)
    if not Items.leave(b) then Skin.tipHide() end
    if which=="RightButton" then
      if rawget(b,"alternate") then b.alternate() end
    elseif b.action then b.action() end
  end)
  return b
end
local function column(parent)
  local c=CreateFrame("Frame",nil,parent)
  Skin.rect(c,dark):SetAllPoints(c)
  c.head=Skin.text(c,"body")
  c.stat=Skin.text(c,"pgBody")
  c.stat:SetJustifyH("RIGHT")
  c.position=Skin.rect(c,{.49,.38,.21},"OVERLAY")
  c.position:Hide()
  c.pool={}
  c:EnableMouseWheel(true)
  c:SetScript("OnMouseWheel",function(_,dy)
    c.state[c.offset]=max(0,min(c.limit,c.state[c.offset]-dy*(c.step or 3)))
    c.render()
  end)
  return c
end
local function list(c,m,rows,offset,title,w,h,stat)
  local s=m.ctx.state
  local height=m.ctx.small and 21 or 24
  local visible=max(0,floor((h-30)/height))
  c.limit=max(0,#rows-visible)
  s[offset]=min(c.limit,s[offset] or 0)
  c.offset,c.state=offset,s
  local statWidth=stat and min(76,floor(w*.47)) or 0
  label(c.head,c,title,7,1,w-12-statWidth,27,gold)
  if stat then label(c.stat,c,stat,w-statWidth-8,1,statWidth,27,muted) else c.stat:Hide() end
  c.render=function()
    local n=min(#rows,visible)
    if c.limit>0 and visible>0 then
      local track=h-30
      local thumb=max(12,floor(track*n/#rows))
      at(c.position,c,w-4,28+floor((track-thumb)*s[offset]/c.limit),3,thumb)
    else c.position:Hide() end
    for i=1,n do
      local r=rows[i+s[offset]]
      local b=c.pool[i] or button(c)
      c.pool[i]=b
      at(b,c,2,28+(i-1)*height,w-4,height)
      Skin.fill(b.fill,r.selected and chosen or i%2==0 and brown or dark)
      local resource=r.trade~=nil
      local left=resource and 19 or 5
      local x=left+(r.item and height or 0)
      local right=resource and 20 or 0
      icon(b.pic,b,r.item,left,2,height-4)
      local number=r.rate or (s.map and r.count) or (r.skill and ("~"..r.skill)) or (r.map and r.count) or ""
      if number==0 or number=="-" then number="—" elseif resource and number=="?" then number="Here" end
      local nw=r.rate and 65 or 36
      local dim=resource and s.map and not r.zones[s.map]
      local caption=r.owner and r.owner~=r.label and (r.owner.."   /   "..r.label) or r.label
      label(b.text,b,caption,x,0,w-x-nw-right-9,height,r.selected and gold or dim and muted or r.link and {.49,.75,1} or ink)
      label(b.count,b,tostring(number),w-nw-right-12,0,nw,height,r.selected and gold or muted)
      b.action=r.action or function() if r.link then m.ctx.activate(r.link) end end
      b.hover=nil
      if r.map and not s.map then
        b.hover=function(on) if m.hoverZone then m.hoverZone(on and r or nil) end end
      elseif resource then
        b.hover=function(on) m.focus(on and r.label or nil,on and b.tip[#b.tip] or nil) end
      end
      b.tip={r.label,r.owner or (r.map and "Show this area" or "Open details")}
      b.alternate=nil
      if resource then
        if not b.tick then
          b.tick=CreateFrame("Frame",nil,b)
          Skin.edge(b.tick,muted)
          b.check=Skin.rect(b.tick,gold,"ARTWORK")
        end
        at(b.tick,b,3,floor((height-13)/2),13,13)
        at(b.check,b.tick,3,3,7,7)
        b.check:SetShown(r.selected==true)
        b.tip={r.label,r.selected and "Deselect resource" or "Select resource"}
        if r.skill then b.tip[#b.tip+1]="Skill ~"..r.skill end
        if s.map then
          b.tip[#b.tip+1]=dim and "Not recorded here" or r.count=="?" and "Coordinates unavailable" or "Recorded spawns  "..r.count
        else
          local zones=0
          for _ in pairs(r.zones) do zones=zones+1 end
          b.tip[#b.tip+1]=zones.." zones"
        end
      elseif b.tick then b.tick:Hide() end
      -- A mining node and its product have different labels. Keep the
      -- location and skill notes under the product's game tooltip.
      Items.bind(b,r.item,b.tip,nil,r.item and table.concat(b.tip,"\n",resource and 1 or 2) or nil)
      if resource and r.item then
        b.link=b.link or button(b)
        local link=b.link
        at(link,b,w-25,0,18,height)
        Skin.fill(link.fill,dark)
        label(link.text,link,">",5,0,13,height,gold)
        link.tip={"Open "..((PD.item(r.item) or {}).name or ("Item "..r.item))}
        link.action=function() m.ctx.activate({kind="item",id=r.item}) end
        Items.bind(link,r.item,link.tip)
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        b.alternate=link.action
      elseif b.link then b.link:Hide() end
    end
    for i=n+1,#c.pool do c.pool[i]:Hide() end
  end
  c.render()
end
-- Keep linked yields beside their owner, including when a long list of
-- skinning sources wraps or starts part way through a scrolled group.
function G.yieldRows(entries,capacity)
  local lines={}
  for _,entry in ipairs(entries) do
    local row=lines[#lines]
    if not row or row.owner~=entry.owner or #row>=capacity then
      row={owner=entry.owner}
      lines[#lines+1]=row
    end
    row[#row+1]=entry
  end
  return lines
end
local function yieldList(host,m,w,h)
  local c=host.yieldList
  local s=m.ctx.state
  local height=m.ctx.small and 22 or 25
  local ownerWidth=min(174,floor(w*.26))
  local capacity=max(1,floor((w-ownerWidth)/174))
  local rows=G.yieldRows(m.yields,capacity)
  local visible=max(1,floor((h-27)/height))
  c.state,c.offset,c.step=s,"yieldOffset",1
  c.limit=max(0,#rows-visible)
  s.yieldOffset=min(c.limit,s.yieldOffset or 0)
  c.controls=c.controls or {}
  for i,delta in ipairs({-1,1}) do
    local b=c.controls[i] or button(c)
    c.controls[i]=b
    b.action=function()
      s.yieldOffset=max(0,min(c.limit,s.yieldOffset+delta*visible))
      c.render()
    end
    b.tip={i==1 and "Previous yields" or "More yields"}
    at(b,c,w-69+(i-1)*34,2,32,21)
    label(b.text,b,i==1 and "<" or ">",12,0,18,21,gold)
  end
  c.render=function()
    local start=s.yieldOffset
    local page=c.limit>0 and ("   /   "..(start+1).."-"..(start+visible).." of "..#rows) or ""
    label(c.head,c,"Yield   /   chance"..page,7,0,w-81,25,gold)
    c.controls[1]:SetShown(start>0)
    c.controls[2]:SetShown(start<c.limit)
    local used=0
    local function take(x,y,width,fill)
      used=used+1
      local b=c.pool[used] or button(c)
      c.pool[used]=b
      at(b,c,x,y,width-1,height-1)
      Skin.fill(b.fill,fill)
      b.count:Hide()
      b.pic:Hide()
      return b
    end
    for i=1,min(visible,#rows) do
      local row=rows[start+i]
      local y=26+(i-1)*height
      local fill=i%2==0 and brown or dark
      local name=take(0,y,ownerWidth,fill)
      label(name.text,name,row.owner,6,0,ownerWidth-9,height,gold)
      name.tip={row.owner}
      name.action=nil
      Items.bind(name,nil)
      local hover=function(on) m.focus(on and row.owner or nil) end
      name.hover=hover
      local width=floor((w-ownerWidth)/#row)
      for j,r in ipairs(row) do
        local b=take(ownerWidth+(j-1)*width,y,width,fill)
        local left=r.item and height or 5
        icon(b.pic,b,r.item,2,2,height-5)
        label(b.text,b,r.label,left,0,width-left-64,height,{.49,.75,1})
        label(b.count,b,r.rate,width-61,0,56,height,muted)
        b.tip={r.label,row.owner.."  /  "..r.rate}
        b.hover=hover
        b.action=function() m.ctx.activate(r.link) end
        Items.bind(b,r.item,b.tip,nil,b.tip[2])
      end
    end
    for i=used+1,#c.pool do c.pool[i]:Hide() end
  end
  c.render()
end
-- Aggregate every material in a stack, including those beyond the old
-- ten-position tooltip limit. Only format the hovered stack during pans.
function G.pinTip(group)
  local names,counts={},{}
  for _,p in ipairs(group.points) do
    local key=p.data.label
    if not counts[key] then names[#names+1]=key end
    counts[key]=(counts[key] or 0)+1
  end
  local first=group.points[1].data
  local lines={string.format("%.1f, %.1f",first.x,first.y)}
  for _,name in ipairs(names) do lines[#lines+1]=name.." x "..counts[name] end
  return lines
end
local function enterPin(b)
  if b.group then
    local lines=G.pinTip(b.group)
    Skin.tipShow(b,lines)
    b.host.note:SetText(lines[1].."   /   "..lines[2]..(#lines>2 and ("   + "..(#lines-2).." more") or ""))
  end
end
local function paintPins(host)
  local map,m=host.map,host.model
  local v=map:View()
  local projected={}
  if v.drawn and m.ctx.state.map==v.map then
    for _,p in ipairs(m.points) do
      local x,y=NS.Map.toView(p.x/100,p.y/100,v.w,v.h,v.zoom,v.cx,v.cy)
      if x and y then
        projected[#projected+1]={x=max(10,min(v.w-10,x)),y=max(10,min(v.h-10,y)),data=p}
      end
    end
  end
  local groups=G.groups(projected,m.ctx.small and 18 or 22)
  for i,g in ipairs(groups) do
    local b=host.pins[i] or button(map.frame)
    if not host.pins[i] then
      host.pins[i]=b
      b.host=host
      b:SetScript("OnEnter",enterPin)
      b:SetScript("OnLeave",function() Skin.tipHide() host.note:SetText(host.noteText or "") end)
    end
    b.group=g
    b:SetAlpha(1)
    b:SetFrameLevel(map.pinLayer:GetFrameLevel()+2)
    at(b,map.frame,v.x+g.x-9,v.y+g.y-9,18,18)
    local first=g.points[1].data
    icon(b.pic,b,first.item,1,1,16)
    local dot=m.contents and #g.points==1
    if dot then at(b.fill,b,5,5,8,8) else b.fill:ClearAllPoints() b.fill:SetAllPoints(b) end
    Skin.fill(b.fill,dot and {.96,.38,.23} or first.item and dark or gold)
    b.text:Hide()
    if b.badge then b.badge:Hide() end
    if #g.points>1 then
      b.badge=b.badge or Skin.rect(b,dark,"OVERLAY")
      local width=#g.points>9 and 16 or 10
      at(b.badge,b,19-width,5,width,13)
      Skin.call(b.count,"SetDrawLayer","OVERLAY",3)
      label(b.count,b,tostring(#g.points),-4,3,22,15,ink)
      b.count:SetShadowColor(0,0,0,1)
      b.count:SetShadowOffset(1,-1)
    else b.count:Hide() end
    b.action=function() NS.WikiMap.show({map=v.map,x=first.x,y=first.y,label=first.label}) end
  end
  for i=#groups+1,#host.pins do host.pins[i].group=nil host.pins[i].action=nil host.pins[i]:Hide() end
end
-- Selection is independent of search. Every selected resource remains
-- removable here, even when the search box hides all matching rows.
local function chips(host,m,w,y)
  local pool,s=host.chips,m.ctx.state
  local per=max(1,floor(w/188))
  local pages=math.ceil(#m.picks/per)
  local page=min(max(s.pickPage or 1,1),max(1,pages))
  local count=min(per,#m.picks-(page-1)*per)
  local width=floor((w-(pages>1 and 68 or 0))/per)
  for i=1,count do
    local r=m.picks[(page-1)*per+i]
    local b=pool[i] or button(host)
    pool[i]=b
    at(b,host,(i-1)*width,y,width-4,38)
    Skin.fill(b.fill,brown)
    icon(b.pic,b,r.item,5,8,22)
    label(b.text,b,r.label,33,1,width-56,18,gold)
    local detail=r.yieldName or "Unknown yield"
    if r.skill then detail=detail.."  ~"..r.skill end
    b.sub=b.sub or Skin.text(b,"body")
    label(b.sub,b,detail,33,18,width-42,18,muted)
    label(b.count,b,"x",width-23,0,13,18,ink)
    b.action=r.action
    b.tip={r.label,detail,"Click to remove"}
    Items.bind(b,r.item,b.tip,nil,detail,"Click to remove")
  end
  for i=count+1,#pool do pool[i]:Hide() end
  if pages>1 then
    local b=host.more
    at(b,host,per*width,y,65,38)
    Skin.fill(b.fill,chosen)
    label(b.text,b,page.."/"..pages.." >",6,3,55,31,gold)
    b.tip={"Next selections"}
    b.action=function() s.pickPage=page%pages+1 m.ctx.refresh() end
  else host.more:Hide() end
end
local function toolbar(host,w,m,mw)
  local ctx=m.ctx
  local object=m.contents~=nil
  local bar=host.bar
  local function tab(i,x,y,width,name,action,active)
    local b=bar[i] or button(host)
    bar[i]=b
    at(b,host,x,y,width,26)
    Skin.fill(b.fill,dark)
    b.text:SetJustifyH("CENTER")
    label(b.text,b,name,3,0,width-6,26,active and gold or ink)
    b.action=action and function()ctx.activate(action)end
    b.tip={name}
    b.line=b.line or Skin.rect(b,gold,"OVERLAY")
    if active then at(b.line,b,2,24,width-4,2) else b.line:Hide() end
  end
  for _,b in pairs(bar) do b:Hide() end
  if host.banner then host.banner:Hide() end
  if object then
    host.banner=host.banner or Skin.rect(host,{.07,.10,.14})
    at(host.banner,host,0,0,w,44)
    host.edit:ClearFocus()
    host.edit:Hide()
    host.hint:Hide()
    label(host.name,host,m.title,14,0,w-28,44,gold)
    return 52
  end
  tab(1,0,0,128,"All professions",m.tabs[1].action)
  tab(2,130,0,95,"Gathering",nil,true)
  local tw=min(135,floor((w-395)/4))
  for i=2,5 do
    local t=m.tabs[i]
    tab(i+1,w-(6-i)*tw,0,tw-3,t.label..(t.count and "  "..t.count or ""),t.action,t.active)
  end
  local edit=host.edit
  local width=min(235,w-4*tw-245)
  at(edit,host,234,1,width,24)
  local q=m.filter.value
  if edit:GetText()~=q then host.muting=true edit:SetText(q) host.muting=false end
  label(host.hint,edit,q=="" and m.filter.placeholder or "",6,0,width-10,24,muted)
  if ctx.state.map then
    tab(7,0,31,106,"< World map",m.world)
    local zone=ctx.state.map
    tab(8,111,31,195,PD.zoneName(zone) or ("Map "..zone),{kind="place",id=zone})
    host.name:Hide()
  else
    label(host.name,host,"World map",4,30,166,28,gold)
  end
  if not ctx.state.map or mw>=444 then
    tab(9,mw-134,31,134,"Open "..m.professionName.." >",m.profession)
  end
  return 31
end
local function preview(host,m,zone)
  for i,b in ipairs(host.resources.pool) do
    local rec=m.resources[i+(m.ctx.state.rowOffset or 0)]
    if rec then Skin.fill(b.fill,rec.selected and chosen or zone and rec.zones[zone.map] and {.24,.20,.10} or i%2==0 and brown or dark) end
  end
  host.note:SetText(zone and zone.tip or host.noteText)
end
draw=function(host,w,h,m)
  host.model=m
  local s=m.ctx.state
  m.focus=function(name,detail)
    if host.model~=m then return end
    local note=detail and (name.."  ·  "..detail) or name or host.noteText or ""
    if m.noteY then label(host.note,host,note,4,m.noteY,m.noteWidth,23,muted) end
    if not s.map then return end
    for _,b in ipairs(host.pins) do
      if b.group then
        local match=not name
        if name then
          for _,p in ipairs(b.group.points) do
            if p.data.label==name then match=true break end
          end
        end
        b:SetAlpha(match and 1 or .24)
      end
    end
  end
  if not host.map then
    host.zones=column(host)
    host.resources=column(host)
    host.name=Skin.text(host,"title")
    host.bar={}
    host.atlas=CreateFrame("Frame",nil,host)
    host.details=column(host)
    host.yieldList=column(host)
    host.extra=column(host)
    host.summary=Skin.text(host,"body")
    host.edit=Skin.editBox(host,"body")
    host.hint=Skin.text(host.edit,"body")
    host.edit:SetScript("OnTextChanged",function(edit)
      if not host.muting and host.model.filter then host.model.filter.change(edit:GetText()) end
    end)
    host.edit:SetScript("OnEscapePressed",function(edit) edit:ClearFocus() end)
    host.edit:SetScript("OnEnterPressed",function(edit)
      local rows=host.model.resources
      if #rows==1 then rows[1].action() end
      edit:ClearFocus()
    end)
    host.note=Skin.text(host,"body")
    host.pins={}
    host.chips={}
    host.more=button(host)
    host.map=NS.Map.create(host,{
      onView=function(how,map)
        if not host.map or host.applying then return end
        local ctx=host.model.ctx
        if how=="map" and map:Current()~=host.actual then
          host.actual=map:Current()
          local id=host.actual
          if id==host.world then id=nil end
          host.area=id
          change(ctx,"map",id)
        else paintPins(host) end
      end,
      onZone=function(key)
        local id=tonumber(key:match("^m(%d+)$"))
        if id and id~=host.model.ctx.state.map then change(host.model.ctx,"map",id) end
      end,
      countText=function(key)
        for _,z in ipairs(host.model.zones) do
          if "m"..z.map==key and z.count>0 then return tostring(z.count) end
        end
      end,
    })
    host.map:SetMarkers(false)
    -- Use the external zone caption. The map title sits underneath its tiles.
    host.map.title:Hide()
  end
  local object=m.ctx.kind=="object"
  local zw=floor(w*(object and .425 or .19))
  local rw=object and 0 or floor(w*.25)
  local mw=w-rw-zw-10
  local top=toolbar(host,w,m,mw)
  local body=h-top
  local zh=object and min(floor(body*.35),55+#m.zones*25) or body
  at(host.zones,host,mw+5,top,zw,zh)
  local stat
  if not object then stat=#m.picks>0 and "Matches" or "Resources" end
  list(host.zones,m,m.zones,"zoneOffset",object and "Recorded locations" or "Zones",zw,zh,stat)
  local mapTop=top+(object and 0 or 30)
  local footer=#m.picks>0 and 44 or 0
  host.details:Hide()
  host.yieldList:Hide()
  host.extra:Hide()
  if object then
    host.resources:Hide()
    host.summary:Hide()
    local locationH=min(floor(body*.23),35+#m.locations*25)
    local y=top+zh+4
    if m.openZone then
      local open=host.open or button(host)
      host.open=open
      at(open,host,mw+5,y,zw,26)
      Skin.fill(open.fill,brown)
      label(open.text,open,"Open "..(PD.zoneName(s.map) or "zone").." >",8,0,zw-16,26,gold)
      open.action=function() m.ctx.activate(m.openZone) end
      y=y+28
      at(host.extra,host,mw+5,y,zw,locationH)
      list(host.extra,m,m.locations,"coordOffset","Coordinates",zw,locationH)
      y=y+locationH+4
    elseif host.open then host.open:Hide() end
    at(host.details,host,mw+5,y,zw,h-y)
    list(host.details,m,m.contents,"lootOffset",#m.contents>0 and "Contents" or "No contents recorded",zw,h-y)
  else
    if host.open then host.open:Hide() end
    local title=({[182]="Herbs",[186]="Ore",[393]="Skins",[356]="Catches"})[s.trade]
    at(host.resources,host,w-rw,top,rw,body-32)
    list(host.resources,m,m.resources,"rowOffset",title.."  "..m.present,rw,body-32,s.map and "Points" or "Skill")
    local reset=host.reset or button(host)
    host.reset=reset
    at(reset,host,w-57,h-27,56,24)
    Skin.fill(reset.fill,brown)
    label(reset.text,reset,"Reset",6,0,45,24,ink)
    reset.tip={"Clear all selections","Shift-click to clear this profession only"}
    reset.action=function() m.tabs[7].action(IsShiftKeyDown and IsShiftKeyDown()) end
    local extra=#m.picks-m.selected
    label(host.summary,host,#m.picks.." selected"..(extra>0 and ("  /  "..extra.." other") or ""),w-rw+4,h-29,rw-63,26,muted)
    if #m.yields>0 then
      local yh=body<550 and 77 or 111
      footer=footer+yh
      at(host.yieldList,host,0,h-yh,mw,yh)
      yieldList(host,m,mw,yh)
    end
  end
  if object and host.reset then host.reset:Hide() end
  local map=host.map
  local mapHeight=h-mapTop-footer-26
  chips(host,m,mw,h-footer)
  local world=not s.map and NS.CompendiumHomeMap
  if world then
    map.frame:Hide()
    at(host.atlas,host,0,mapTop,mw,mapHeight)
    m.preview=function(zone) preview(host,m,zone) end
    m.hoverZone=function(zone) world.hover(host.atlas,zone) end
    world.draw(host.atlas,mw,mapHeight,m,m.ctx)
  else
    host.atlas:Hide()
    at(map.frame,host,0,mapTop,mw,mapHeight)
    host.applying=true
    map:Layout(mw,mapHeight)
    if not host.started or host.area~=s.map then
      host.started,host.area=true,s.map
      map:Show(s.map)
    else map:Refresh() end
    host.actual=map:Current()
    host.applying=false
    paintPins(host)
  end
  local note=s.map and (#m.points>0 and (#m.points.." recorded position"..(#m.points==1 and "" or "s")) or "No recorded positions here.") or "Choose a zone"
  if not object and s.map and #m.picks>0 then
    if m.active==0 then note="No selected resources recorded here."
    elseif #m.points==0 then note="Present in this zone. Coordinates unavailable."
    else note=m.active.." of "..m.total.." resources   /   "..note..(m.unmapped>0 and "   /   Some locations unavailable" or "") end
  end
  if not object and s.q and s.q~="" then note=m.subtitle.."   /   "..note
  elseif not object and #m.picks==0 then note="Select resources across professions."
  elseif object and #m.zones==0 then note="No recorded positions for this object." end
  host.noteText=note
  m.noteY,m.noteWidth=mapTop+mapHeight,mw-8
  label(host.note,host,note,4,mapTop+mapHeight,mw-8,23,muted)
end
return G
