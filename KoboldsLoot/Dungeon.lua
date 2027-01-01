-- Source filters apply to the table. The selection and the headline always
-- refer to whole runs, including their coin, time and supply coverage.
local _,L=...
local K,C=L.K,L.K.c
local floor,min=math.floor,math.min
local kinds={{"all","All",38},{"boss","Bosses",62},{"trash","Trash",53},{"world","World",55},{"other","Other",53}}
local grouping={{id="type",name="Source type"},{id="monster",name="Monster"},
  {id="location",name="Location"},{id="none",name="None"}}
local groupName={}
for _,g in ipairs(grouping) do groupName[g.id]=g.name end

function L.sourceTip(e)
  local tip=e.data and L.monsterTip(e.data) or e.name.."\nNo linked loot"
  return tip..(e.at and "\nEncounter at  "..K.time(e.at) or "")
end

local function sourceOrder(a,b)
  if a.boss~=b.boss then return a.boss end
  if a.at~=b.at then return (a.at or math.huge)<(b.at or math.huge) end
  if a.value~=b.value then return a.value>b.value end
  return a.name<b.name
end

-- Keep encounter-only entries distinct from NPC rows. A matching encounter
-- can explain a missing drop but cannot supply a kill or a price.
function L.prepareSources(u)
  local choices,byID,types={},{},{}
  local function add(id,npc,name,src,boss,at)
    local e={id=id,npc=npc,name=name,data=src,boss=boss==true,at=at,value=src and src.value or 0}
    e.note=src and K.cash(src.value,true) or "No linked loot"
    byID[id]=e
    choices[#choices+1]=e
  end
  for i,run in ipairs(L.db.runs) do
    if not u.selected or u.selected[i] then
      for _,entry in ipairs(run.bosses or {}) do
        local npc=L.bossNPC(run,entry)
        local id=npc or "encounter:"..tostring(entry.id or entry.name)
        if not byID[id] then
          add(id,npc,entry.name or L.db.names[npc] or "Encounter",u.view.sources[id],true,u.single and entry.at)
        end
        types.boss=true
      end
    end
  end
  for id,src in pairs(u.view.sources) do
    types[src.kind]=true
    if src.kind=="mixed" then
      for i,run in ipairs(L.db.runs) do
        if (not u.selected or u.selected[i]) and run.rows[id] then types[L.sourceKind(run,id)]=true end
      end
    end
    if not byID[id] then add(id,id~=0 and id or nil,src.name,src,src.kind=="boss") end
  end
  table.sort(choices,sourceOrder)
  u.choices,u.byID,u.types=choices,byID,types
  if u.source and not byID[u.source] then u.source=nil end
  if u.filterKind and not types[u.filterKind] then u.filterKind=nil end
  if u.mobKind and not types[u.mobKind] then u.mobKind=nil end
end

function L.dungeonControls(u)
  local p=u.body
  u.tiles,u.filters={},{}
  for _,spec in ipairs(kinds) do
    local k=spec[1]
    u.filters[k]=K.button(p,function()
      local kind=k~="all" and k or nil
      if u.tab=="monsters" and not u.source then
        u.mobKind=kind
        u.mobs.offset,u.mobs.cursor=0,1
      else
        u.filterKind,u.source=kind,nil
        L.resetItems(u)
      end
      L.refresh()
    end)
  end
  u.allLoot=u.filters.all
  u.monsterMenu=K.picker(p,function(id) L.choose(id) end)
  u.findMonster=K.button(p,function(b)
    local choices=u.choices
    if u.tab=="monsters" and u.mobKind then
      choices={}
      for _,source in ipairs(u.monsterChoices or {}) do
        choices[#choices+1]={id=source.id,npc=source.id,name=source.name,data=source,note=K.cash(source.value,true)}
      end
    end
    u.monsterMenu:Open(b,choices,u.source,358)
  end,"Filter loot by a specific monster")
  u.groupMenu=K.picker(p,function(id)
    u.group=id
    L.db.options.groupLoot=id
    L.resetItems(u)
    L.refresh()
  end)
  u.groupBy=K.button(p,function(b) u.groupMenu:Open(b,grouping,u.group,166) end,
    "Group this selection by source type, monster or location")
  local pref=L.db.options.groupLoot
  u.group=groupName[pref] and pref or "type"
end

function L.drawGroup(u,x,y)
  K.text(u.body,"groupLabel",x-65,y,64,32,"Group by",C.dim,12,"RIGHT")
  K.dropdown(u.groupBy,x+4,y,111,32,groupName[u.group],true,"link")
  u.groupBy.txt:SetTextColor(unpack(C.gold))
end

local function tile(u)
  return K.button(u.body,function(b)
    if u.source==b.entry.id then L.choose(nil) else L.choose(b.entry.id) end
  end,function(b) return L.sourceTip(b.entry) end)
end

function L.filters(u,x,y,w,monsters)
  local left=0
  local selected=u.filterKind
  if monsters then selected=u.mobKind end
  local mixed=u.types.boss or u.types.trash or u.types.other
  for _,spec in ipairs(kinds) do
    local k,label,width=unpack(spec)
    if k=="all" or u.types[k] and (k~="world" or mixed) and (k~="other" or not monsters) then
      local on=(monsters or not u.source) and (selected or "all")==k
      K.draw(u.filters[k],x+left,y+13,width,31,label,on,"tab",u.size)
      left=left+width+2
    end
  end
  if monsters then return left end
  local picker=math.min(200,floor(w*.26))
  K.dropdown(u.findMonster,x+w-picker,y+12,picker,32,
    u.source and u.byID[u.source].name or "Find monster",u.source~=nil)
  left=left+12
  local index=0
  local remaining=w-picker-left-8
  local bosses=0
  for _,entry in ipairs(u.choices) do if entry.boss then bosses=bosses+1 end end
  local width=min(131,floor(remaining/math.max(1,bosses)))
  if width<108 then width=52 end
  for _,entry in ipairs(u.choices) do
    if entry.boss and left+width<=w-picker-5 then
      index=index+1
      local b=u.tiles[index] or tile(u)
      u.tiles[index]=b
      b.entry,b.source,b.npc,b.data,b.at=entry,entry.id,entry.npc,entry.data,entry.at
      K.at(b,u.body,x+left,y+2,width-4,52)
      b:Show()
      K.clear(b)
      if u.source==entry.id then
        K.block(b,"lit",0,0,width-4,52,C.lit,1,-2)
        K.block(b,"rule",0,50,width-4,2,C.gold)
      end
      if entry.npc then K.portrait(b,entry.npc,3,4,42)
      else K.image(b,"unknownBoss",7,7,36,36,137025) end
      if width>60 then
        local short=entry.name:gsub("^Lady ",""):gsub("^Lord ",""):gsub("^Chief ","")
        short=short:match("^([^ ]+)") or short
        K.text(b,"name",52,0,width-57,50,short,u.source==entry.id and C.gold or C.ink,12)
      end
      left=left+width
    end
  end
end
