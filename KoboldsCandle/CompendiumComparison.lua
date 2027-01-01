-- Read the same player slot for the finder cells, the drawer and class sets.
-- Inventory types are mapped to character slots by CompendiumItemDetail.
local N=KoboldsCandleNS
local Items,WI=N.CompendiumItems,N.WikiItem
local G,D=N.CompendiumGearStats,N.CompendiumItemsData
local slotNames={[11]="Ring 1",[12]="Ring 2",[13]="Trinket 1",[14]="Trinket 2",[16]="Main hand",[17]="Off hand"}
local bindings={[0]="Unbound","BoP","BoE","BoU","Quest"}
local function read(fn,...)
  if type(fn)=="function" then
    local ok,value=pcall(fn,...)
    if ok then return true,value end
  end
  return false
end

-- A missing link alone can mean the client is fetching item data. A stale
-- link during an equipment change must not be compared with the new ID.
local function inventory(slot)
  local t={slot=slot,name=slotNames[slot] or "Equipped",status="Unknown"}
  local linked,link=read(rawget(_G,"GetInventoryItemLink"),"player",slot)
  local known,id=read(rawget(_G,"GetInventoryItemID"),"player",slot)
  local other=type(link)=="string" and tonumber(link:match("item:(%d+)"))
  local occupied=type(id)=="number" and id>0
  if other and other>0 and N.Game.itemVariant(other,link) and (not occupied or id==other) then
    t.id,t.link,t.occupied=other,link,true
    local item=WI.head(other)
    if item then
      t.status="Equipped"
      if D and D.rolls[other] then t.warning="Equipped suffix unknown"
      else t.compare,t.base=other,other end
    else t.warning="Equipped item data unavailable" end
  elseif occupied then
    t.status,t.occupied="Pending",true
  elseif linked and link==nil then
    local textured,texture=read(rawget(_G,"GetInventoryItemTexture"),"player",slot)
    if texture then t.status,t.occupied="Pending",true
    elseif (known and (id==nil or id==0)) or (textured and texture==nil) then t.status="Empty" end
  end
  return t
end

function Items.target(id,s)
  local head=WI.head(id)
  local slots=head and Items.slots[head.slot]
  if not slots then return {status="Unknown slot",name="Equipped"} end
  if head.slot==13 then
    local ok,dual=read(rawget(_G,"CanDualWield"))
    if ok and (dual==false or dual==0) then slots={16} end
  end
  local t=inventory(slots[1])
  if slots[2] then
    local alt=inventory(slots[2])
    local requested=s and s.targetSlot
    if requested==alt.slot or requested~=t.slot and alt.occupied and not t.occupied then t,alt=alt,t end
    t.alternate=alt
  end
  t.slots=slots
  -- Never show a green single-slot difference for a two-slot change.
  if head.slot==17 then
    local off=inventory(17)
    if off.status~="Empty" then
      t.warning=off.occupied and "Also replaces off hand" or "Off hand unknown"
      if off.occupied then t.displaced=off end
      t.compare=nil
    end
  elseif t.slot==17 then
    local main=t.alternate or inventory(16)
    local weapon=main.id and WI.head(main.id)
    if weapon and weapon.slot==17 or not weapon and main.status~="Empty" then
      t.warning=weapon and "Requires removing the two-handed weapon" or "Main hand unknown"
      if weapon then t.displaced=main end
      t.compare=nil
    end
  end
  return t
end

-- A missing attribute is a loss only when both stat blocks are known.
-- Armor, DPS and speed have their own sources, independent of bonuses.
function Items.delta(id,roll,t,stat)
  local v=G.value(id,stat,roll)
  local base=t.compare or t.base
  if not base then return v end
  local old=G.value(base,stat)
  if not v and not old then return end
  if not t.compare or D.rolls[id] and (not roll or not next(roll)) then return v,old end
  if stat=="armor" or stat=="dps" or stat=="speed" then
    if not v or not old then return v,old end
  elseif not (D.fixed[id] or roll) or not D.fixed[t.compare] then return v,old end
  return v,old,(v or 0)-(old or 0)
end

local function sourceLine(way,kind)
  if not way then return {label="Source",value=kind or "Unknown"} end
  local holder,id=way.holder,way.id
  local name=way.name or way.kind or "Unknown"
  if holder=="zone" then
    holder="place"
    id=way.zone and N.WikiPlaceData.idOf(way.zone) or id
  end
  local action=holder and id and {kind=holder,id=id}
  local what=kind or way.dropType or N.CompendiumSources.classify(way)
  return {label=name,value=not kind and way.zoneName or what,action=action,item=holder=="item" and id or nil,
    tip={name,what,way.zoneName}}
end

local function options(id,rolls,row,s,rules)
  local list,fit={},0
  local allowed=rawget(row,"allowed")
  for key in pairs(rolls) do
    local ok,values=G.match(id,rules,key,allowed)
    if s.suffix and key~=s.suffix then ok=false end
    if ok then fit=fit+1 end
    list[#list+1]={key=key,ok=ok,values=values}
  end
  table.sort(list,function(a,b)
    if a.ok~=b.ok then return a.ok end
    if a.ok and a.values then
      if G.better(a.values,b.values) then return true end
      if G.better(b.values,a.values) then return false end
    end
    return a.key<b.key
  end)
  return list,fit
end

local function addRolls(lines,ctx,list,fit,id,rolls,chosen)
  local s=ctx.state
  lines[#lines+1]={label="Variable stats",section=true,
    value=fit==#list and #list.." suffixes" or fit.." of "..#list.." fit"}
  for _,option in ipairs(list) do
    local key=option.key
    local info={D.suffixes[key]}
    for _,pair in ipairs(G.stats) do
      local n=rolls[key][pair[1]]
      if n then info[#info+1]=string.format("%s %+d",pair[2],n) end
    end
    if not info[2] then info[2]="Values unknown" end
    local value=key==chosen and "Selected" or not option.ok and "Outside filters" or info[2]
    lines[#lines+1]={label=info[1],tip=info,value=value,action=function()
      if s.roll==key then s.roll=nil else s.roll=key end
      s.preview=id
      ctx.refresh()
    end}
  end
end

local function format(stat,n)
  if not n then return "-" end
  if G.percent[stat] then return string.format("%.2f%%",n) end
  if stat=="speed" then return string.format("%.2f s",n) end
  if stat=="dps" then return string.format("%.1f",n) end
  return G.number(n)
end
local function addStats(lines,r,roll,t,other,rules,enabled)
  lines[#lines+1]={label="Stat",section=true,cells={"Equipped","Selected","Change"},
    tip={"Base item comparison","Excludes enchants and set bonuses."}}
  local used={}
  local function add(stat,explicit)
    if used[stat] then return end
    used[stat]=true
    local v,old,delta,label
    if stat=="itemLevel" then
      label="Item level"
      v,old=r.itemLevel,other and other.itemLevel
      if t.compare and v and old then delta=v-old end
    else
      label=G.name[stat]
      v,old,delta=Items.delta(r.item,roll,t,stat)
    end
    if not v and not old then return end
    -- Spell power and all resistance often account for several identical
    -- totals. Show those totals only when they add detail or were requested.
    if not explicit and type(stat)=="number" then
      local general=(stat==41 or stat==42) and 45 or stat>=51 and stat<=56 and 124
      if general and not (enabled and enabled["stat:"..G.byId[stat][3]])
          and v==G.value(r.item,general,roll) and old==(t.base and G.value(t.base,general)) then return end
    end
    local change=delta and (delta>0 and "+" or "")..format(stat,delta) or "-"
    local cells={format(stat,old),format(stat,v),change}
    local tip={label,"Equipped   "..cells[1],"Selected   "..cells[2],"Change   "..change}
    if G.percent[stat] then tip[5]="Contribution in percentage points"
    elseif stat==41 or stat==42 then tip[5]="Includes spell power"
    elseif type(stat)=="number" and stat>=51 and stat<=56 then tip[5]="Includes all resistances" end
    lines[#lines+1]={label=label,stat=stat,cells=cells,delta=delta,tip=tip}
  end
  add("itemLevel")
  add("armor")
  for _,rule in ipairs(rules) do add(rule.id,true) end
  for _,pair in ipairs(G.rules) do add(pair[1]) end
end

local function subtitle(r)
  local words={r.slot or "Equipment"}
  if r.subtype and r.subtype~=r.slot then words[#words+1]=r.subtype end
  if r.reqLevel and r.reqLevel>0 then words[#words+1]="Req "..r.reqLevel end
  if r.itemLevel then words[#words+1]="iLvl "..r.itemLevel end
  words[#words+1]=bindings[r.bonding]
  return table.concat(words," · ")
end
local function wornName(t)
  local item=t.id and WI.head(t.id)
  local name=item and item.name
  if t.link and (not name or D and D.rolls[t.id]) then name=t.link:match("%[([^%]]+)%]") or name end
  return name or t.status
end
local function equipped(t)
  local items=t.id and KoboldDB and KoboldDB.part("Items")
  local item=items and items.item and items.item(t.id)
  local icon=item and item.icon or t.id and N.CompendiumItemIcons and N.CompendiumItemIcons[t.id]
  return {label=t.name,value=wornName(t),item=t.id,icon=icon or t.id and {item=t.id},itemVariant=t.link,
    action=t.id and WI.head(t.id) and {kind="item",id=t.id,variant=t.link},itemNote="Comparison uses base item stats."}
end

function Items.preview(ctx,m,wide)
  local s=ctx.state
  if s.menu then return end
  local row=m.byId and m.byId[s.preview]
  if not row then m.detail,m.detailWidth=nil,nil return end
  local r=row.record
  local rules=m.activeRules or {}
  local rolls=D and D.rolls[r.item]
  local chosen=s.roll or s.suffix or rawget(row,"bestRoll")
  local roll=rolls and rolls[chosen]
  local note=roll and 'Totals include "'..D.suffixes[chosen]..'". Chat links the base item.' or nil
  local function close()
    s.preview,s.roll=nil,nil
    ctx.refresh()
  end
  local t=Items.target(r.item,s)
  local kind,way=Items.source(r,s.source,s.zone)
  local lines={
    {label="Open item",value=WI.QUALITY[r.quality],item=r.item,itemNote=note,action=row.preview},
    {label="Close preview",action=close},equipped(t),sourceLine(way,kind),
  }
  if t.alternate then
    local alt=t.alternate
    lines[#lines+1]={label="Compare with "..alt.name,value=wornName(alt),
      action=function() s.targetSlot=alt.slot ctx.refresh() end}
  end
  if t.displaced then
    local extra=equipped(t.displaced)
    extra.label=t.displaced.slot==17 and "Also replaces off hand" or "Removes two-hander"
    extra.itemNote="This swap affects both hands. No single-slot change is shown."
    lines[#lines+1]=extra
  elseif t.warning then lines[#lines+1]={label=t.warning} end
  local list,fit
  if rolls then
    list,fit=options(r.item,rolls,row,s,rules)
    local which=not roll and "Choose a suffix" or s.roll and "Selected" or s.suffix and "Filter" or "Best match"
    for _,option in ipairs(list) do
      if chosen==option.key and not option.ok then which="Outside filters" end
    end
    lines[#lines+1]={label=roll and D.suffixes[chosen] or "Suffix",value=which}
    if roll and not next(roll) then lines[#lines+1]={label="Suffix values unknown"} end
  end
  addStats(lines,r,roll,t,t.id and WI.head(t.id),rules,m.enabled)
  local fx={}
  Items.effectText(r.item,nil,fx)
  for _,text in ipairs(fx) do lines[#lines+1]={label=text,tip={text}} end
  if list then addRolls(lines,ctx,list,fit,r.item,rolls,chosen) end
  if r.sources and #r.sources>1 then
    lines[#lines+1]={label="Other sources",section=true,value=#r.sources-1}
    for _,alt in ipairs(r.sources) do
      if alt~=way then lines[#lines+1]=sourceLine(alt) end
    end
  end
  m.detail={key=table.concat({"gear",r.item,t.slot or "-",chosen or "-"},":"),compare=true,
    title=r.name,subtitle=subtitle(r),colour=row.colour,icon=row.icon,lines=lines,rowHeight=28,
    close=close,item=r.item,itemAction=row.preview,itemNote=note}
  m.detailWidth=wide and .32 or .43
end
