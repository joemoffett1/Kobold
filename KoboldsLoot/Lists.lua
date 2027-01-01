-- Virtual lists for the full-width monster and loot tables. Searches affect
-- only the rows on screen. The farm totals always refer to the selection.
local _,L=...
local K,C=L.K,L.K.c
local at,draw,text,block,cash=K.at,K.draw,K.text,K.block,K.cash
local floor,min,max=math.floor,math.min,math.max

function K.heading(b,x,y,w,h,label,on,descending,left)
  at(b,b:GetParent(),x,y,w,h)
  b:Show()
  K.clear(b)
  local t=text(b,"heading",4,0,w-(on and 19 or 9),h,label,on and C.gold or C.dim,13,left and "LEFT" or "RIGHT")
  if on then
    local sx=left and min(w-13,10+(t:GetStringWidth() or #label*7)) or w-11
    local sy=floor(h/2)
    for i=0,3 do
      block(b,"tip"..i,sx+i,sy+(descending and i-1 or 1-i),7-2*i,1,C.gold)
    end
  end
end

local function search(u,a,monsters)
  local e=K.edit(u.body)
  a.search=e
  local function target(start,delta)
    for i=start,delta>0 and #a.data or 1,delta do
      local r=a.data[i]
      if r and r.id then return i end
    end
  end
  e:SetScript("OnTextChanged",function(_,user)
    if user==false then return end
    a.cursor,a.offset=1,0
    L.paint()
  end)
  e:SetScript("OnTabPressed",function(self) self:ClearFocus() u.grip:FocusResize() end)
  e:SetScript("OnEditFocusGained",function() L.paint() end)
  e:SetScript("OnEditFocusLost",function() L.paint() end)
  e:SetScript("OnArrowPressed",function(_,key)
    if key~="UP" and key~="DOWN" then return end
    local delta=key=="UP" and -1 or 1
    a.cursor=target(a.cursor+delta,delta) or a.cursor
    a.offset=min(a.cursor-1,max(a.offset,a.cursor-a.visible))
    L.paint()
  end)
  e:SetScript("OnEnterPressed",function()
    local row=a.data[target(a.cursor,1)]
    if not row then return end
    e:ClearFocus()
    if monsters then L.choose(row.id) else L.openItem(row) end
  end)
end

local function sortButton(u,field,list)
  return K.button(u.body,function()
    if list==u.mobs then
      if u.mobKey==field then u.mobDesc=not u.mobDesc else u.mobDesc=field~="name" end
      u.mobKey=field
    else
      if u.sort==field then u.reverse=not u.reverse else u.reverse=field~="name" end
      u.sort=field
    end
    list.offset,list.cursor=0,1
    L.paint()
  end)
end

function L.lists(u)
  u.mobs,u.drops=K.list(u.body),K.list(u.body)
  search(u,u.mobs,true)
  search(u,u.drops,false)
  u.head,u.mobHead={},{}
  for _,k in ipairs({"name","qty","sessions","hits","rate","perKill","basis","each","value"}) do
    u.head[k]=sortButton(u,k,u.drops)
  end
  for _,k in ipairs({"name","kills","perKill","valuePerKill","value"}) do
    u.mobHead[k]=sortButton(u,k,u.mobs)
  end
  u.sortKills,u.sortEach,u.sortTotal=u.mobHead.kills,u.mobHead.valuePerKill,u.mobHead.value
end

local function selected(list,j)
  return list.search:HasFocus() and list.cursor==j+list.offset
end

local function mobRow(u)
  return K.button(u.mobs.frame,function(self) L.choose(self.data.id) end,function(b)
    return L.monsterTip(b.data)
  end)
end

local function mobColumns(w,z)
  local cols={{"name","Monster",0},{"kills","Kills",65}}
  if w>=584 then cols[#cols+1]={"perKill","Items / kill",z==13 and 96 or 108} end
  cols[#cols+1]={"valuePerKill","Value / kill",w>=790 and 151 or 125}
  if w>=725+(z-13)*24 then cols[#cols+1]={"value","Total",w>=790 and 139 or 122} end
  local left=w-19
  for _,c in ipairs(cols) do left=left-c[3] end
  cols[1][3]=left
  return cols
end

function L.monsterList(u,x,y,w,h)
  local a,z=u.mobs,u.size
  u.monsterChoices=K.sorted(u.listView.sources,nil,u.mobKey,u.mobDesc,true)
  local query=a.search:GetText() or ""
  local data=query=="" and u.monsterChoices or K.sorted(u.listView.sources,query,u.mobKey,u.mobDesc,true)
  a.data=data
  local step=z==13 and 68 or 73
  local used=a.layout(x,y+34,w,h-34,#data,step)
  local cols=mobColumns(a.width,z)
  local left=0
  for _,col in ipairs(cols) do
    col.x=left
    K.heading(u.mobHead[col[1]],x+left,y,col[3],34,col[2],u.mobKey==col[1],u.mobDesc,col[1]=="name")
    left=left+col[3]
  end
  for j=1,used do
    local b=a.rows[j] or mobRow(u)
    local r,rw=data[j+a.offset],a.width
    a.rows[j],b.data=b,r
    at(b,a.frame,0,(j-1)*step,rw,step)
    b:Show()
    K.clear(b)
    block(b,"bg",0,0,rw,step,selected(a,j) and C.lit or j%2==1 and C.row or C.alt,1,-4)
    local size=z==13 and 50 or 54
    local pad=5+K.portrait(b,r.id,5,floor((step-size)/2),size)
    local info=L.monster(r.id)
    local top=floor((step-43)/2)
    local nameW=cols[1][3]-pad-6
    local title=text(b,"name",pad,top,nameW,23,r.name,C.title,z+2)
    if (title:GetStringWidth() or 0)>nameW then K.font(title,z) end
    local label="Level "..info.level
    if info.rank and info.rank~="Normal" then label=label.."  ·  "..info.rank end
    text(b,"level",pad,top+23,nameW,20,label,C.dim,z-1)
    for i=2,#cols do
      local col=cols[i]
      local key,value=col[1],r[col[1]]
      local caption=key=="kills" and K.num(value) or key=="perKill" and K.decimal(value,2) or cash(value,col[3]<131)
      if r.missing>0 and (key=="value" or key=="valuePerKill") and value then caption="~"..caption end
      text(b,key,col.x+2,0,col[3]-7,step,caption,key=="perKill" and C.dim or C.ink,z+1,"RIGHT")
    end
    text(b,"open",rw-17,0,17,step,">",C.metal,12,"CENTER")
  end
  if used==0 then text(u.body,"noMobs",x,y+54,w,28,"No matching monsters",C.dim,15,"CENTER") end
  a.cursor=min(a.cursor,max(1,#data))
end

local function origins(u,row)
  local entries={}
  for npc,n in pairs(row.origins or {}) do
    local e=u.byID[npc]
    entries[#entries+1]={id=npc,name=e and e.name or "Unknown source",note="x "..K.num(n),
      npc=npc~=0 and npc or nil,qty=n}
  end
  table.sort(entries,function(a,b)
    if a.qty~=b.qty then return a.qty>b.qty end
    return a.name<b.name
  end)
  return entries
end

local function itemRow(u)
  local b=K.button(u.drops.frame,function(self,which)
    if which~="LeftButton" then return end
    local row=self.data
    if row.section and row.npc then L.choose(row.npc) return end
    if not row.id then return end
    local shift=L.call(IsShiftKeyDown)
    if shift==true or shift==1 then L.link(row.id,row.link)
    else L.openItem(row) end
  end,function(self)
    local row=self.data
    if row.id then return row end
    return row.name.."    "..cash(row.value)..(row.npc and "\nClick to filter this source" or "")
  end)
  b.from=K.button(b,function(button)
    local entries=button.entries
    if #entries==1 then L.choose(entries[1].id)
    elseif #entries>1 then u.monsterMenu:Open(button,entries,nil,292) end
  end,function(button)
    local lines={}
    for i,e in ipairs(button.entries) do
      if i>10 then lines[#lines+1]="… and "..(#button.entries-10).." more" break end
      lines[#lines+1]=e.name.."     "..e.note
    end
    return table.concat(lines,"\n")
  end)
  return b
end

local function columns(w,detail,costs,z)
  local money=w>=840 and 124 or z>13 and 112 or 105
  local cols={{"name",costs and "Consumable" or "Item",0}}
  local function add(k,label,width) cols[#cols+1]={k,label,width} end
  if not detail and not costs then add("from","From",min(256,floor(w*.255))) end
  add("qty",costs and "Used" or "Qty",55)
  if detail then
    if w>=810 then add("hits","Kills with item",110) end
    add("rate","Drop %",75)
    add("perKill","Items / kill",87)
  elseif costs then add("basis","Price",100)
  elseif w>=970 then add("sessions","Runs",60) end
  add("each","Each",money)
  add("value",costs and "Cost" or "Total",money+6)
  local remain=w
  for _,col in ipairs(cols) do remain=remain-col[3] end
  cols[1][3]=remain
  return cols
end

local function itemText(row,key,src,short)
  if key=="name" then return row.name,K.quality(row.quality) end
  if key=="basis" then return row.basis,C.dim end
  if key=="hits" then return row.rate and (row.hits.." / "..(row.sample or src.kills)) or "—",C.ink end
  if key=="rate" then return row.rate and (K.decimal(row.rate*100,2).."%") or "—",C.ink end
  if key=="perKill" then return K.decimal(row.perKill),C.title end
  if key=="each" or key=="value" then
    return row[key] and cash(row[key],short) or "Unpriced",row[key] and C.ink or C.partial
  end
  return K.num(row[key]),C.title
end

local function itemData(u,src)
  local query=u.drops.search:GetText() or ""
  if u.expenses then return K.sorted(src.supplies,query,u.sort,u.reverse) end
  local data={}
  local function append(group,headed)
    local rows=K.sorted(group.items,query,u.sort,u.reverse)
    local coin=group.coin>0 and query==""
    if #rows==0 and not coin then return end
    if headed then
      data[#data+1]={section=true,name=group.name,npc=group.id,value=group.value,partial=group.missing>0}
    end
    for _,row in ipairs(rows) do
      row.sample=group.kills
      data[#data+1]=row
    end
    if coin then data[#data+1]={coin=true,name="Coin",value=group.coin} end
  end
  local headed=src.groups and #src.groups>0 and
    (u.group=="location" or not u.source and (u.group=="monster" or #src.groups>1))
  if headed then
    for _,group in ipairs(src.groups) do append(group,true) end
  else append(src,false) end
  return data
end

local function itemCells(u,b,row,cols,src,step)
  local z=u.size
  local icon=z==13 and 22 or 25
  K.icon(b,row,4,floor((step-icon)/2),icon)
  for _,col in ipairs(cols) do
    local k,cw=col[1],col[3]
    if k=="from" then
      local entries=origins(u,row)
      b.from.entries=entries
      if #entries>0 then
        local label=#entries==1 and entries[1].name or #entries.." sources"
        K.clear(b.from)
        at(b.from,b,col.x,1,cw,step-2)
        b.from:Show()
        local t=text(b.from,"label",4,0,cw-8,step-2,label,C.dim,z)
        if #entries>1 then K.chevron(b.from,10+(t:GetStringWidth() or #label*7),floor(step/2)-3) end
      end
    else
      local value,tint=itemText(row,k,src,cw<115)
      local start=k=="name" and icon+12 or 2
      local size=(k=="each" or k=="value") and cw<110 and z-1 or z
      local field=text(b,k,col.x+start,0,cw-start-5,step,value,tint,size,k=="name" and "LEFT" or "RIGHT")
      if k=="name" then
        local natural=L.call(field.GetUnboundedStringWidth,field) or field:GetStringWidth() or 0
        if natural>cw-start-5 then K.font(field,max(12,z-2)) end
        field:SetWordWrap(true)
        field:SetMaxLines(2)
      end
    end
  end
end

function L.itemList(u,x,y,w,h)
  local z,a,src=u.size,u.drops,u.listView
  local data=itemData(u,src)
  a.data=data
  local step=z==13 and 30 or 36
  local used=a.layout(x,y+31,w,h-31,#data,step)
  local cols=columns(a.width,u.source and u.source~=0 and not u.expenses,u.expenses,z)
  local left=0
  for _,col in ipairs(cols) do
    local k,label,width=unpack(col)
    col.x=left
    if k=="from" then text(u.body,"fromTitle",x+left+4,y,width-6,31,label,C.dim,13)
    else K.heading(u.head[k],x+left,y,width,31,label,k==u.sort,u.reverse,k=="name") end
    left=left+width
  end
  a.cursor=min(a.cursor,max(1,#data))
  while a.cursor<#data and not data[a.cursor].id do a.cursor=a.cursor+1 end
  for j=1,used do
    local b=a.rows[j] or itemRow(u)
    local row=data[j+a.offset]
    a.rows[j],b.data=b,row
    at(b,a.frame,0,(j-1)*step,a.width,step)
    b:Show()
    K.clear(b)
    b.from:Hide()
    if row.section or row.coin then
      if row.section then block(b,"tint",0,0,a.width,step,C.band,1,-3) end
      text(b,"label",6,0,a.width-158,step,row.name,row.section and C.gold or C.dim,z)
      text(b,"sum",a.width-153,0,148,step,(row.partial and "~" or "")..cash(row.value),
        row.section and C.title or C.dim,z,"RIGHT")
    else
      local on=u.item==(row.key or row.id) or selected(a,j)
      block(b,"bg",0,0,a.width,step,on and C.lit or j%2==1 and C.row or C.alt,1,-4)
      itemCells(u,b,row,cols,src,step)
    end
  end
  if used==0 then
    local empty="No matching items"
    if (a.search:GetText() or "")=="" then
      if u.expenses then empty=src.tracked==0 and "No supply record for these runs." or "No consumables recorded."
      elseif u.source and not u.byID[u.source].data then empty="Encounter recorded. No linked loot or kill."
      elseif src.emptyLoot>0 then empty=L.emptyLabel(src).."  ·  No items or coin"
      elseif src.kills>0 then empty=K.count(src.kills,"kill").."  ·  No linked loot"
      else empty="No loot recorded" end
    end
    text(u.body,"noItems",x,y+49,w,28,empty,C.dim,15,"CENTER")
  end
end
