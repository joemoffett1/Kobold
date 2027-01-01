-- Native catalogue. Reuse WikiItem's sliced list and the gear source job.
-- Only visible rows ask for icons, quality colours, tooltips or formatted cells.
local N = KoboldsCandleNS
local WI, D = N.WikiItem, N.CompendiumItemsData
local Items = {}
N.CompendiumItems = Items
local G=N.CompendiumGearStats
local stats,rules,ruleName=G.stats,G.rules,G.name
Items.stats=stats
local suffix,nextRule,removeRule=G.suffix,G.find,G.remove
local function shown(stat,n)
  if G.percent[stat] then return string.format("%.2f%%",n) end
  if stat=="armor" then return tostring(n) end
  if stat=="dps" then return string.format("%.1f",n) end
  if stat=="speed" then return string.format("%.2f",n) end
  -- Table cells are totals. Only the comparison's Change column is signed.
  return tostring(n)
end
local methods={kill="Drop",open="Open",item="Open",object="Open",fish="Fish",skin="Skin",pick="Pocket"}
local function method(way)
  if way.kind and way.kind~="Drop" then return way.kind end
  local how=way.how
  if how=="spell" then how=N.WikiData.gatherOf(way.spell,way.id) end
  return methods[how]
end
-- Keep broad searches from decoding and retaining every World record.
-- These are the same packed prefixes as KoboldDB_World/World.lua.
local waysCache=setmetatable({},{__mode="k"})
local function knownWays(r)
  local id=r.item
  local raw=KoboldDB and KoboldDB.raw and KoboldDB.raw.world
  if not raw or not ((raw.drops and raw.drops[id]) or (raw.dropsShared and raw.dropsShared[id])) then return end
  -- WikiItem replaces the list records whenever its optional packs change.
  if waysCache[r] then return waysCache[r] end
  local world=raw and KoboldDB.part("World")
  if not world then return end
  local found={}
  for _,k in ipairs({"drops","dropsShared"}) do
    local lines=raw[k] and raw[k][id]
    if lines then
      for line in lines:gmatch("[^,]+") do
        local prefix=line:sub(1,1)
        local how=world.HOW and world.HOW[prefix]
        local holder,target
        if prefix=="x" then
          local spell,at=line:match("^x(%d+)_(%d+)")
          target=tonumber(at)
          if target then how,holder=N.WikiData.gatherOf(tonumber(spell),target) end
        elseif methods[how] and not found[methods[how]] then
          target=tonumber(line:match("^%a(%d+)"))
          holder=how=="item" and "item" or how=="object" and "object" or how=="fish" and "place" or "creature"
        end
        local name=methods[how]
        if name and not found[name] and target and not N.WikiData.hidden(holder,target) then found[name]=true end
      end
    end
  end
  waysCache[r]=found
  return found
end
local dropFilters={Drop=true,Open=true,Fish=true,Skin=true,Pocket=true}
local function dropKind(w)
  return w.dropType or N.CompendiumSources.classify(w)
end
-- A group accepts alternatives. Different groups must all match.
local function matches(choice,value)
  return choice==nil or choice==value or (type(choice)=="table" and choice[value])
end
local function choiceText(value,labels)
  if type(value)~="table" then return labels and labels[value] or value end
  local names={}
  for v in pairs(value) do names[#names+1]=labels and labels[v] or v end
  table.sort(names)
  return table.concat(names,", ")
end
local function source(r,chosen,zone)
  if r.sources then
    if #r.sources==0 and not zone and matches(chosen,"Unknown") then return "Unknown" end
    for _,way in ipairs(r.sources) do
      local kind=method(way)
      if (not zone or matches(zone,(way.zoneName or ""):lower()))
          and (matches(chosen,dropKind(way)) or matches(chosen,"Drop") and way.kind=="Drop") then
        return dropKind(way) or kind or "Unknown",way
      end
    end
    return
  end
  local id=r.item
  local first=r.acquisition and r.acquisition:match("^%a+")
  if first and (not chosen or first==chosen) then return first end
  -- WikiItem's example source is just one vendor or drop. Check the other
  -- reverse lists too when a particular source is requested.
  if not r.sources and (not chosen or dropFilters[chosen]) then
    local known=knownWays(r)
    if known then
      if chosen then return known[chosen] and chosen end
      for _,kind in ipairs({"Drop","Skin","Pocket","Open","Fish"}) do if known[kind] then return kind end end
    end
  end
  local c=N.WikiData.compendium()
  if (not chosen or chosen=="Crafted") and c and c.recipesOf then
    local recipes=c.recipesOf(id)
    if recipes and recipes.makes and #recipes.makes>0 then return "Crafted" end
  end
  if (not chosen or chosen=="Quest") and c and c.questsOf then
    for _,q in ipairs(c.questsOf("item",id) or {}) do
      if q.role=="choice" or q.role=="reward" then return "Quest" end
    end
  end
end

local function chance(id,way)
  local world=KoboldDB and KoboldDB.part("World")
  if not world or not way or way.kind~="Drop" then return end
  for _,d in ipairs(world.drops(id)) do
    if d.id==way.id and d.spell==way.spell and (d.spell or d.how==way.how) then
      local rate=N.DB.dropRate(id,d.id,d.how,d)
      if rate then return N.Wiki.pct(rate),d.label=="open-old",rate end
    end
  end
end
local function tokens(text)
  local t={}
  for word in text:gmatch("%S+") do t[#t+1]=word end
  return t
end
local function containsAll(text,parts)
  for _,word in ipairs(parts) do if not text:find(word,1,true) then return false end end
  return true
end
local effects={[0]="Use","Equip","On hit",any="Any effect"}
local function triggerMatch(choice,trigger)
  return choice=="any" or matches(choice,trigger)
end
local function effectFacts(spell,cache)
  if not spell then return "" end
  if cache[spell] then return cache[spell] end
  local sheet=D and D.effects and D.effects[spell]
  local facts=N.Wiki.spellFacts(spell) or {}
  local name,terms=facts.name or "",facts.text or ""
  if sheet then name=name.." "..sheet[1] terms=terms.." "..sheet[2] end
  cache[spell]=(name.." "..terms):lower()
  return cache[spell]
end
local function effectText(id,selected,tip,filter)
  local I=KoboldDB and KoboldDB.part("Items")
  if not (I and I.effects) then return "-" end
  local label
  local needle=filter and filter~="" and tokens(filter:lower())
  for _,fx in ipairs(I.effects(id) or {}) do
    if triggerMatch(selected,fx.trigger) and (not needle or containsAll(effectFacts(fx.spell,{}),needle)) then
      local t=effects[fx.trigger] or "Other"
      local sheet=D and D.effects and D.effects[fx.spell]
      local name=N.Wiki.spellName(fx.spell) or sheet and sheet[1]
      tip[#tip+1]=t.." - "..(name or ("Spell "..tostring(fx.spell)))
      label=label or name or t
    end
  end
  return label or "-"
end

Items.source,Items.effectText=source,effectText

local binds={[0]="Unbound","BoP","BoE","BoU","Quest"}
local function binding(r)
  return binds[r.bonding]
end
local function statKey(id) return "stat:"..G.byId[id][3] end
local function statOf(key)
  local pair=G.byToken[key:match("^stat:(.+)$")]
  return pair and pair[1]
end
local colours={}
local icons={Quest="INV_Misc_Note_01",Vendor="INV_Misc_Coin_01",Crafted="Trade_BlackSmithing",Container="INV_Box_01",
  ["Dungeon boss"]="INV_Misc_Bone_HumanSkull_01",["Raid boss"]="INV_Misc_Head_Dragon_01",["World drop"]="INV_Misc_Map_01",
  ["Dungeon trash"]="INV_Misc_Bone_01",["Raid trash"]="INV_Misc_Bone_02",["PvP vendor"]="INV_BannerPVP_02"}
local gain,loss={.43,.87,.47},{1,.42,.32}
local function present(r,s,refresh,bestRoll,columns)
  local id=r.item
  local chosen=s.preview==id and s.roll or bestRoll
  local note
  local links,inks,pics=nil,{},{}
  local kind,way=source(r,s.source,s.zone)
  local cells={r.slot or WI.CLASS[r.class] or "Other",r.reqLevel and r.reqLevel>0 and r.reqLevel or "-",r.itemLevel or "-",
    WI.QUALITY[r.quality] or "?",kind or "-"}
  local tip={r.name.."  #"..id,WI.kindOf(r.class,r.subclass) or ""}
  if r.sources then
    local byKey={class=cells[1],reqLevel=cells[2],itemLevel=cells[3],quality=cells[4],
      subtype=r.subtype,drop=kind or "Unknown",source=way and way.name or "Unknown",bind=binding(r)}
    local rolls=D and D.rolls[id]
    local roll=rolls and rolls[chosen]
    local target=Items.target(id,s)
    local old
    if chosen then tip[#tip+1]="Suffix: "..D.suffixes[chosen] end
    cells={}
    for i=2,#columns do
      local k=columns[i].key
      local stat=statOf(k)
      local delta
      if stat then
        local v,other,change=Items.delta(id,roll,target,stat)
        delta=change
        byKey[k]=v and shown(stat,v) or delta and "0"
        if byKey[k] then tip[#tip+1]=ruleName[stat].." "..byKey[k] end
      elseif k=="itemLevel" and target.compare then
        local other=WI.head(target.compare)
        if other and other.itemLevel and r.itemLevel then delta=r.itemLevel-other.itemLevel end
      elseif k=="chance" then
        local rate,prior=chance(id,way)
        old=prior
        byKey[k]=rate and (old and rate.."*" or rate)
      elseif k=="effect" then byKey[k]=effectText(id,s.effect,tip,s.words)
      elseif k=="drop" and icons[kind] then pics[i-1]="Interface\\Icons\\"..icons[kind] end
      if delta and delta~=0 then inks[i-1]=delta>0 and gain or loss end
      cells[i-1]=byKey[k] or "-"
    end
    note=(kind or "Source").." - "..(byKey.source or "-")
    tip[#tip+1]=note
    if chosen then note=note.."\n"..D.suffixes[chosen]..". The game links the base item." end
    if way and way.zoneName then tip[#tip+1]=way.zoneName end
    if old then tip[#tip+1]="* Original game rate, unconfirmed in Forever" end
  else
    local example=r.acquisition and r.acquisition:match("^%a+")==kind
    tip[#tip+1]=example and r.acquisition or cells[5]
    -- A secondary source filter may no longer describe this example.
    if example and r.targetKind and r.targetID then
      links={[5]={kind=r.targetKind,id=r.targetID,tip=r.acquisition}}
    end
  end
  local q=r.quality or 1
  if not colours[q] then colours[q]={N.Skin.qualityColour(q)} end
  local icon=r.icon
  if not icon then
    local items=KoboldDB.part("Items")
    local it=items and items.item and items.item(id)
    icon=it and it.icon
  end
  local open={kind="item",id=id}
  if r.sources and D and D.rolls[id] then
    open=function()
      local roll=s.preview==id and s.roll or s.suffix or bestRoll
      local ok=N.Compendium.open("item",id)
      local entry,visit=N.Wiki.current(),N.Wiki.visit()
      if roll and visit and entry and entry.kind=="item" and entry.id==id then
        visit.redesign=visit.redesign or {}
        visit.redesign.itemSuffix=roll
        refresh()
      end
      return ok
    end
  end
  local pick
  if r.sources then
    tip[#tip+1]="Right-click to open item"
    pick=function()
      s.preview,s.menu,s.roll=id,nil,nil
      refresh()
    end
  end
  return {label=r.name,sub=chosen and D.suffixes[chosen],cellColours=inks,cellIcons=pics,colour=colours[q],icon=icon or {item=id},cells=cells,
    action=pick or open,cellActions=links,tip=tip,selected=r.sources and s.preview==id,
    preview=pick and open,item=id,itemNote=note}
end
-- One view per query, never one closure per item. Keep at most two
-- screens of formatted cells while the list is being scrolled.
local proxy={__index=function(p,key)
  local view=rawget(p,"view")
  if not view then return end
  local row=view.shown[p]
  if not row then
    row=present(p.record,view.state,view.refresh,rawget(p,"bestRoll"),view.columns)
    if #view.queue==64 then
      view.shown[view.queue[view.next]]=nil
      view.queue[view.next]=p
      view.next=view.next%64+1
    else view.queue[#view.queue+1]=p end
    view.shown[p]=row
  end
  return row[key]
end}
local cache=setmetatable({},{__mode="k"})
local function records(raw)
  if cache[raw] then return cache[raw] end
  local rows={}
  local fallback=not N.WikiData.compendium() and N.SearchView and N.SearchView.junkName
  for _,r in ipairs(raw) do
    local name=r.name
    if name and not r.temporary and not r.notInGame and not r.junk and
        not (fallback and fallback(name)) and not name:find("^%[TEMP%]") then
      rows[#rows+1]={record=r,fold=name:lower()}
    end
  end
  cache[raw]=rows
  return rows
end

-- Run from the same time-budgeted source job as the raw gear scan. No
-- combined catalogue is published until crafting, bundles and sort finish.
function Items.indexer(cat)
  local rows,byId,seen={slotCounts={},coverage={},rolls=0,byId={},view={}}, {}, {}
  local crafts=cat.V
  local recipes=crafts and crafts.recipeIds and crafts.recipeIds() or {}
  local side=cat.env.side
  local at,recipe,final,bucket,index=0,0,0,0,0
  local buckets,levels={},{}
  local function byName(a,b)
    if a.fold~=b.fold then return a.fold<b.fold end
    return a.key<b.key
  end
  local fallback=not N.WikiData.compendium() and N.SearchView and N.SearchView.junkName
  return function()
    if at<#cat.items then
      at=at+1
      local a=cat.items[at]
      local it=a.it
      if it.name and (it.quality or 0)<=5 and not it.name:find("^%[TEMP%]") and not (fallback and fallback(it.name)) then
        local r={name=it.name,item=it.id,class=it.class,subclass=it.subclass,quality=it.quality,
          reqLevel=it.required_level,itemLevel=it.item_level,slot=it.slot==28 and "Relic" or a.slot,
          icon=it.icon,sources=a.sources,subtype=a.type,bonding=it.bonding}
        rows[#rows+1]=setmetatable({record=r,fold=it.name:lower(),key=it.id,view=rows.view},proxy)
        byId[it.id]=r
      end
    elseif recipe<#recipes then
      recipe=recipe+1
      local spell=recipes[recipe]
      local rec=crafts.recipe(spell)
      local r=rec and byId[rec.item]
      if r then
        if not r.crafted then
          local copy={}
          for i,v in ipairs(r.sources) do copy[i]=v end
          r.sources,r.crafted=copy,true
        end
        local name=N.WikiProfData.name(rec.skill_line) or "Crafted"
        r.sources[#r.sources+1]={id=spell,kind="Crafted",holder="recipe",name=name}
      end
    elseif final<#rows then
      final=final+1
      local p=rows[final]
      local r=p.record
      if N.CompendiumSources then r.sources=N.CompendiumSources.gear(r.item,r.sources,side) end
      local level=r.itemLevel or -1
      if not buckets[level] then buckets[level]={} levels[#levels+1]=level end
      local list=buckets[level]
      list[#list+1]=p
      if r.slot then rows.slotCounts[r.slot]=(rows.slotCounts[r.slot] or 0)+1 end
      if D and D.rolls[r.item] then rows.rolls=rows.rolls+1 end
      G.collect(rows.coverage,seen,r.item)
      if final==#rows then table.sort(levels) end
    elseif bucket<#levels then
      local list=buckets[levels[#levels-bucket]]
      table.sort(list,byName)
      for _,p in ipairs(list) do
        index=index+1
        rows[index]=p
        rows.byId[p.key]=p
      end
      bucket=bucket+1
    else
      -- The finished index holds all source lists and scalar fields we use.
      -- Release the duplicate inputs only after the last indexing slice.
      cat.finder,cat.items=rows,nil
      return false
    end
    return true
  end
end

local function queryJob(rows,s,sort,desc)
  local out,view={},{}
  local job={rows=out,view=view,byId={}}
  local query=(s.query or ""):lower():match("^%s*(.-)%s*$")
  local id=tonumber(query)
  if id and rows.byId then rows={rows.byId[id],slotCounts=rows.slotCounts} end
  local I=KoboldDB and KoboldDB.part("Items")
  local counts={}
  local needle=tokens(s.words and s.words:lower() or "")
  local words={}
  local nameParts=rows.slotCounts and tokens(query)
  local suffixMatches={}
  local active=G.active(s)
  local values,bestRoll,allowed
  -- All name terms must occur in the base name and ONE matching suffix.
  -- The same suffix must also satisfy every numeric rule.
  local function matchesName(p,item)
    allowed=nil
    if query=="" or item==id then return true end
    if not nameParts then
      if p.fold:find(query,1,true) then return true end
      local example=p.record.acquisition
      return not id and example and example:lower():find(query,1,true)
    end
    if containsAll(p.fold,nameParts) then return true end
    if not D or not D.rolls[item] then return false end
    local missing={}
    for _,part in ipairs(nameParts) do
      if not p.fold:find(part,1,true) then missing[#missing+1]=part end
    end
    local key=table.concat(missing," ")
    allowed=suffixMatches[key]
    if not allowed then
      allowed={}
      for k,name in ipairs(D.suffixes) do
        if containsAll(name:lower(),missing) then allowed[k]=true end
      end
      suffixMatches[key]=allowed
    end
    return next(allowed)~=nil
  end
  local function matchStats(item)
    local ok
    ok,values,bestRoll=G.match(item,active,s.suffix,allowed)
    return ok
  end
  local function effect(item)
    if not s.effect and #needle==0 then return true end
    if I and I.effects then
      for _,fx in ipairs(I.effects(item) or {}) do
        if triggerMatch(s.effect,fx.trigger) then
          if #needle==0 then return true end
          if containsAll(effectFacts(fx.spell,words),needle) then return true end
        end
      end
    end
  end
  local key=sort
  local stat=key and statOf(key)
  local function sortValue(r,roll)
    if stat then return G.value(r.item,stat,D and D.rolls[r.item] and D.rolls[r.item][roll]) end
    if key=="bind" then return binding(r) end
    if key=="reqLevel" and (r.reqLevel or 0)<=0 then return end
    if key=="subtype" then return r.subtype end
    if key=="class" then return r.slot or WI.CLASS[r.class] end
    if key=="effect" then
      local name=effectText(r.item,s.effect,{},s.words)
      if name~="-" then return name end
      return
    end
    if key=="chance" or key=="source" or key=="drop" then
      local kind,way=source(r,s.source,s.zone)
      if key=="source" then return way and way.name end
      if key=="drop" then return kind~="Unknown" and kind or nil end
      local _,_,rate=chance(r.item,way)
      return rate
    end
    return r[key]
  end
  local function accept(p)
    local r=p.record
    if (not s.class or s.class==r.class)
      and matches(s.subtype,r.subtype) and matches(s.quality,r.quality)
      and (not s.lo or (r.reqLevel or 0)>0 and r.reqLevel>=s.lo)
      and (not s.hi or not rows.slotCounts and (r.reqLevel or 0)<=s.hi or (r.reqLevel or 0)>0 and r.reqLevel<=s.hi)
      and (not s.ilo or (r.itemLevel or 0)>0 and r.itemLevel>=s.ilo)
      and (not s.ihi or (r.itemLevel or 0)>0 and r.itemLevel<=s.ihi)
      and (not s.bind or r.bonding==s.bind)
      and matchesName(p,r.item) and matchStats(r.item) and effect(r.item)
      and (not (s.source or s.zone) or source(r,s.source,s.zone)) then
      if rows.slotCounts and r.slot then counts[r.slot]=(counts[r.slot] or 0)+1 end
      if matches(s.slot,r.slot) then
        local entry=setmetatable({record=r,key=r.item,view=view,values=values,bestRoll=bestRoll,
          allowed=allowed,sortValue=key and sortValue(r,bestRoll)},proxy)
        out[#out+1]=entry
        job.byId[r.item]=entry
      end
    end
  end
  local function before(a,b)
    local x,y=rawget(a,"sortValue"),rawget(b,"sortValue")
    if (x==nil)~=(y==nil) then return x~=nil end
    if x==y and s.stat2 and stat==s.stat then
      for i=2,#a.values do
        x,y=a.values[i],b.values[i]
        if x~=y then break end
      end
    end
    if x==y then
      local a,b=a.record,b.record
      if (a.itemLevel or 0)~=(b.itemLevel or 0) then return (a.itemLevel or 0)>(b.itemLevel or 0) end
      if a.name~=b.name then return a.name<b.name end
      return a.item<b.item
    end
    if desc then return x>y end
    return x<y
  end
  local at,sortStep=0,nil
  local clock=N.SearchView.realClock
  job.counts=counts
  function job.cancel() job.cancelled=true end
  function job.step()
    if job.cancelled or job.ready then return false end
    local start=clock()
    repeat
      if at<#rows then
        local stop=math.min(at+64,#rows)
        for i=at+1,stop do accept(rows[i]) end
        at=stop
      else
        if key and not sortStep then sortStep=N.Wiki.sliceSort(out,before,1024) end
        if not sortStep or not sortStep() then
          job.ready=true
          job.step,job.cancel=nil,nil
          return false
        end
      end
    until clock()-start>=3
    return true
  end
  return job
end

-- Mirrors Candle's legacy equipment slot textures in Filters.lua.
local order={"Head","Neck","Shoulders","Back","Chest","Shirt","Tabard","Wrists","Hands","Waist","Legs","Feet",
  "Finger","Trinket","Main hand","One-hand","Two-hand","Off hand","Ranged","Relic"}
local slots={Relic="Interface\\Icons\\INV_Relics_IdolofRejuvenation",Head=136516,Neck=136519,Shoulders=136526,Back="Interface\\Icons\\INV_Misc_Cape_11",Chest=136512,Wrists=136530,Hands=136515,
  Waist=136529,Legs=136517,Feet=136513,Finger=136514,Trinket=136528,Shirt=136525,Tabard=136527,
  ["Main hand"]=136518,["Off hand"]=136524,Ranged=136520,["One-hand"]="Interface\\Icons\\INV_Sword_04",
  ["Two-hand"]="Interface\\Icons\\INV_Axe_09"}
-- Edit the same state used by the visible buttons. Only commit a fully parsed query.
local lists={
  {"slot","slot",order},
  {"type","subtype",{"Cloth","Leather","Mail","Plate","Shield","Axe","Mace","Sword","Dagger","Fist Weapon","Staff","Polearm","Bow","Gun","Crossbow","Wand","Thrown","Libram","Idol","Totem","Ring","Necklace","Trinket","Cosmetic","Shirt","Tabard","Off-hand item","Fishing Pole","Miscellaneous","Other"}},
  {"rarity","quality",{[0]="Poor","Common","Uncommon","Rare","Epic","Legendary"},true},
  {"get","source",{"Quest","Dungeon boss","Dungeon trash","Raid boss","Raid trash","Vendor","PvP vendor","World drop","Container","Crafted","Unknown","Drop"}},
  {"effect","effect",{[0]="Use","Equip","Chance on hit",any="Any"},true},
  {"binds","bind",{[0]="Unbound","Pickup","Equip","Use","Quest"},true},
  {"suffix","suffix",D and D.suffixes or {},true}
}
local aliases={Shoulders="shoulder",Wrists="wrist"}
local function token(label) return aliases[label] or label:lower():gsub(" ","-") end
local function quoted(text)
  return '"'..text:gsub('[\\"]','\\%0')..'"'
end
local function writeQuery(s)
  local words={}
  for _,group in ipairs(lists) do
    local choice=s[group[2]]
    if choice then
      local values={}
      for k,v in pairs(group[3]) do
        if matches(choice,group[4] and k or v) then values[#values+1]=token(v) end
      end
      table.sort(values)
      words[#words+1]=group[1]..":"..table.concat(values,",")
    end
  end
  local function range(key,a,b)
    if a or b then words[#words+1]=key..":"..(a or "").."-"..(b or "") end
  end
  range("lvl",s.lo,s.hi)
  range("ilvl",s.ilo,s.ihi)
  for _,rule in ipairs(G.active(s)) do words[#words+1]=rule.pair[3]..rule.op..G.number(rule.value) end
  if s.zone then
    local zones={}
    if type(s.zone)=="table" then
      for zone in pairs(s.zone) do zones[#zones+1]=quoted(zone) end
      table.sort(zones)
    else zones[1]=quoted(s.zone) end
    words[#words+1]="in:"..table.concat(zones,",")
  end
  if s.words and s.words~="" then words[#words+1]="effect:"..quoted(s.words) end
  if s.query and s.query~="" then words[#words+1]=quoted(s.query) end
  return table.concat(words," ")
end
local function parseQuery(text)
  -- Protect quoted literals before splitting on spaces or commas. Keep the
  -- spelling of names such as BKP 42 "Ultra" even though searches fold case.
  local q,literals={},{}
  if text:find("\1",1,true) then return nil,"Invalid character in query" end
  text=text:gsub('\\([\\"])',{['"']="\1",["\\"]="\\"})
  local _,quotes=text:gsub('"','')
  if quotes%2~=0 then return nil,"Close the quotation mark" end
  local safe=text:gsub('"([^"]*)"',function(value)
    literals[#literals+1]=value:gsub("\1",'"')
    return '"'..#literals..'"'
  end):lower()
  local function literal(word)
    local i=word:match('^"(%d+)"$')
    local value=i and literals[tonumber(i)]
    if value and value~="" then return value end
  end
  local function read(word)
    local name=literal(word)
    if name then
      if q.query then return end
      q.query=name
      return true
    end
    local key,op,value=word:match("^([%w%-]+)([:<>=]+)(.+)$")
    if not key then return end
    if key=="lvl" or key=="ilvl" then
      if key=="lvl" and (q.lo or q.hi) or key=="ilvl" and (q.ilo or q.ihi) then return end
      local a,b
      if op==":" then
        a,b=value:match("^(%d*)%-(%d*)$")
        a,b=tonumber(a),tonumber(b)
      elseif value:match("^%d+$") then
        if op==">=" or op=="=" then a=tonumber(value) end
        if op=="<=" or op=="=" then b=tonumber(value) end
      end
      local maxLevel=key=="lvl" and 60 or 999
      if not (a or b) or (a and b and a>b) or (a or 0)>maxLevel or (b or 0)>maxLevel then return end
      if key=="lvl" then q.lo,q.hi=a,b else q.ilo,q.ihi=a,b end
      return true
    end
    if op==":" then
      if key=="effect" and literal(value) then
        if q.words then return end
        q.words=literal(value)
        return true
      end
      if value:find(",,") or value:match("^,") or value:match(",$") then return end
      for _,group in ipairs(lists) do
        if key==group[1] or key=="in" then
          local selected={}
          for name in value:gmatch("[^,]+") do
            if key=="get" and name=="chest" then name="container" end
            local choice
            if key=="in" then
              local zone=literal(name)
              choice=zone and zone:lower()
            else
              for k,v in pairs(group[3]) do
                if name==token(v) then choice=group[4] and k or v break end
              end
            end
            if choice==nil then return end
            selected[choice]=true
          end
          local first=next(selected)
          local many=next(selected,first)
          if many and (key=="binds" or key=="suffix" or selected.any) then return end
          local field=key=="in" and "zone" or group[2]
          if q[field] then return end
          q[field]=many and selected or first
          return true
        end
      end
    else
      local pair=G.byToken[key]
      local n=pair and G.read(pair[1],op,value)
      if not n then return end
      local _,duplicate=nextRule(q,pair[1])
      if duplicate then return end
      G.set(q,pair[1],op,n)
      return true
    end
  end
  for word in safe:gmatch("%S+") do
    if not read(word) then
      return nil,"Check "..word:gsub('"(%d+)"',function(i) return quoted(literals[tonumber(i)]) end)
    end
  end
  return q
end
-- Raw ratings keep their historic tokens. The direct panel uses the
-- separate percentage-point rules. Column keys always identify a stat,
-- never a position which could point at a different rule after deletion.
local defaultStats={7,"armor",6}
local metadata={
  {"class","Slot",1.26,true},{"reqLevel","Req",.84,true,"Required level"},{"itemLevel","iLvl",.85,true,"Item level"},
  {"subtype","Type",1.4},{"quality","Quality",1.2},{"effect","Effect",2.3},
  {"drop","Drop type",1.8,true},{"source","Source",2.56,true},{"bind","Binds",.95,true},{"chance","Chance",1.15},
}
local defs={name={"Item",4.24}}
for _,d in ipairs(metadata) do defs[d[1]]={d[2],d[3],d[5]} end
for _,pair in ipairs(rules) do
  local label=({[7]="Stamina",[5]="Intellect",[6]="Spirit",[4]="Strength",[3]="Agility"})[pair[1]] or pair.short
  defs[statKey(pair[1])]={label,math.max(1.08,#label*.109+.48),pair[2]}
end
local function defaults(s)
  local keys,used={},{}
  for i=1,3 do
    local id=s["stat"..suffix(i)] or defaultStats[i]
    if used[id] then
      for _,other in ipairs(defaultStats) do if not used[other] then id=other break end end
    end
    keys[#keys+1]=statKey(id)
    used[id]=true
  end
  return keys
end
local function layout(s)
  local visible,enabled={}, {name=true}
  local picked=s.manual or defaults(s)
  local function append(key)
    visible[#visible+1]=key
    enabled[key]=true
  end
  for i,d in ipairs(metadata) do
    if i==4 then for _,key in ipairs(picked) do append(key) end end
    local show=d[4]
    if s.meta and s.meta[d[1]]~=nil then show=s.meta[d[1]] end
    if show then append(d[1]) end
  end
  if s.sort and not enabled[s.sort] then s.sort,s.desc=nil,nil end
  local sort=s.sort or (s.stat and enabled[statKey(s.stat)] and statKey(s.stat)) or (enabled.itemLevel and "itemLevel" or picked[1] or "name")
  local desc=s.sort and s.desc or not s.sort and sort~="name"
  return visible,enabled,sort,desc,picked
end
function Items.prepare(j,s)
  local rows=j.catalog.finder
  if not rows then return end
  local _,_,sort,desc=layout(s)
  local q=writeQuery(s)
  local key=q.."|"..tostring(s.class).."|"..sort.."|"..tostring(desc)
  local old=j.search
  if old and not old.cancelled and old.key==key then return end
  if old and old.cancel then old.cancel() end
  local job
  local byLevel=sort=="itemLevel" and desc
  if q=="" and not s.class and byLevel then
    job={rows=rows,counts=rows.slotCounts,view=rows.view,byId=rows.byId,ready=true}
  else
    -- Snapshot the scalar filter values. A new keystroke replaces the job
    -- before any late result can be published to the current visit.
    local filters={}
    for k,v in pairs(s) do filters[k]=v end
    local orderKey=sort
    if byLevel then orderKey=nil end
    job=queryJob(rows,filters,orderKey,desc)
    job.step()
  end
  job.key=key
  j.search=job
end
local function redraw(job,s,ctx,m)
  local view=job.view
  view.state,view.refresh,view.columns=s,ctx.refresh,m.columns
  view.shown,view.queue,view.next={},{},1
  m.rows,m.slotCounts,m.byId,m.view=job.rows,job.counts,job.byId,view
end

local function controls(ctx,m,gear)
  local s=ctx.state
  local keys={ctx.kind}
  for _,field in ipairs({"query","class","subtype","quality","source","lo","hi","slot","suffix","stat","stat2","minimum","minimum2","op","op2","effect","words","ilo","ihi","zone","bind"}) do
    keys[#keys+1]=tostring(choiceText(s[field],field=="quality" and WI.QUALITY or field=="effect" and effects) or "")
  end
  if s.stat3 then keys[#keys+1]=writeQuery(s) end
  m.cursorKey=table.concat(keys,"|")
  local function changed()
    s.scroll,s.shellCursor,s.shellTarget=0,nil,nil
    if gear then N.Wiki.refresh() else ctx.refresh() end
  end
  m.rowHeight=gear and 36 or 19
  if gear then
    m.activeRules=G.active(s)
    m.saveStat=function(id,op,text)
      local n=G.read(id,op,text)
      if not n then return false end
      G.set(s,id,op,n)
      s.preview,s.roll,s.menu,s.editor=nil,nil,nil,nil
      s.columnShift=nil
      changed()
      return true
    end
    m.editQuery=function()
      s.editor=nil
      s.draft,s.problem,s.menu=writeQuery(s),nil,nil
      ctx.refresh()
    end
    m.applyQuery=function(text)
      local q,problem=parseQuery(text or s.draft or "")
      if not q then s.problem=problem ctx.refresh() return false end
      local expanded,manual,more,meta=s.expanded,s.manual,s.more,s.meta
      for k in pairs(s) do s[k]=nil end
      for k,v in pairs(q) do s[k]=v end
      s.expanded,s.manual,s.more,s.meta=expanded,manual,more,meta
      changed()
      return true
    end
  end
  m.setFilter=function(k,v)
    if k=="expanded" or k=="more" then s[k]=v ctx.refresh() return end
    if (k=="lo" or k=="hi") and v then v=math.min(60,math.max(0,v)) end
    s[k]=v
    s.preview,s.menu,s.roll=nil,nil,nil
    if k=="subtype" then s.class=nil end
    if not v and k:match("^stat%d*$") then
      removeRule(s,tonumber(k:sub(5)) or 1)
      s.editor,s.statStart,s.columnShift=nil,nil,nil
    end
    changed()
  end
  m.toggle=function(key,value)
    local group={}
    local current=s[key]
    if key=="effect" and current=="any" then current=nil end
    if type(current)=="table" then
      for v in pairs(current) do group[v]=true end
    elseif current~=nil then group[current]=true end
    group[value]=not group[value] or nil
    local first=next(group)
    m.setFilter(key,first and next(group,first) and group or first)
  end
  m.filter={placeholder=gear and "Item name or ID" or "Item name, ID or source",value=s.query or "",change=function(q) m.setFilter("query",q) end}
  m.tabs={{label="All items",active=not gear,action=gear and {kind="items"} or nil}}
  local first=ctx.model.sections and ctx.model.sections[1]
  if gear or first and first.headLink and first.headLink.kind=="gear" then
    m.tabs[2]={label="Gear finder",active=gear,action=not gear and {kind="gear"} or nil}
  end
  if gear then
    m.iconBar={}
    for _,slot in ipairs(order) do
      m.iconBar[#m.iconBar+1]={icon=slots[slot],tip=slot,active=s.slot~=nil and matches(s.slot,slot),action=function()
        m.toggle("slot",slot)
      end}
    end
    m.choices=function(key)
      local options={}
      local multi=key=="slot" or key=="subtype" or key=="quality" or key=="effect"
      local function add(value,label,icon)
        local active=s[key]==value or s[key]~=nil and matches(s[key],value)
        options[#options+1]={label=label,icon=icon,value=value,active=active,action=function()
          if multi and value~=nil and value~="any" then m.toggle(key,value)
          else m.setFilter(key,value) end
        end}
      end
      if key=="slot" then
        for _,v in ipairs(m.iconBar) do add(v.tip,v.tip,v.icon) end
      elseif key=="subtype" then
        for _,name in ipairs(lists[2][3]) do add(name,name) end
      elseif key=="quality" then
        for id=0,5 do add(id,WI.QUALITY[id]) end
      elseif key=="source" then
        for _,name in ipairs(lists[4][3]) do add(name,name) end
      elseif key=="bind" then
        for i,label in ipairs({"Unbound","Bind on pickup","Bind on equip","Bind on use","Quest item"}) do add(i-1,label) end
      elseif key=="effect" then
        add("any","With any effect")
        add(0,"Use") add(1,"Equip") add(2,"Chance on hit")
      elseif key=="suffix" then
        for id,name in ipairs(D and D.suffixes or {}) do add(id,name) end
      end
      return options,multi
    end
    m.clearStats=function()
      while s.stat do removeRule(s,1) end
      s.preview,s.editor,s.roll=nil,nil,nil
      changed()
    end
  else
    local lines={}
    local function menu(key,label,active)
      m.tabs[#m.tabs+1]={label=label,active=active or s.menu==key,action=function()
        if s.menu==key then s.menu=nil else s.menu=key end
        ctx.refresh()
      end}
      if s.menu==key then m.detail={title=label,lines=lines} return true end
    end
    local function option(key,value,label)
      lines[#lines+1]={label=label,value=s[key]==value and "Selected" or nil,action=function()
        s[key],s.menu=value,nil
        changed()
      end}
    end
    if menu("class","Type",s.class) then
      option("class",nil,"All types")
      for id=0,15 do if WI.CLASS[id] then option("class",id,WI.CLASS[id]) end end
    end
    if menu("quality","Quality",s.quality) then
      option("quality",nil,"All qualities")
      for id=0,7 do option("quality",id,WI.QUALITY[id]) end
    end
    if menu("source","Source",s.source) then
      option("source",nil,"All sources")
      for _,name in ipairs({"Drop","Vendor","Quest","Crafted","Fish","Skin","Pocket","Open"}) do option("source",name,name) end
    end
    if menu("level","Level",s.lo or s.hi) then
      lines[1]={label="Any level",action=function() s.lo,s.hi,s.menu=nil,nil,nil changed() end}
      for _,key in ipairs({"lo","hi"}) do
        local title=key=="lo" and "Minimum" or "Maximum"
        lines[#lines+1]={label=title,value=s[key] or "Any"}
        for _,delta in ipairs({-10,-1,1,10}) do
          lines[#lines+1]={label=title..string.format(" %+d",delta),action=function()
            s[key]=math.min(60,math.max(0,(s[key] or (key=="lo" and 0 or 60))+delta))
            changed()
          end}
        end
      end
    end
  end
  m.tabs[#m.tabs+1]={label="Reset",action=function()
    local manual,expanded,meta=s.manual,s.expanded,s.meta
    for k in pairs(s) do s[k]=nil end
    s.manual,s.expanded,s.meta=manual,expanded,meta
    changed()
  end}
  local function column(key,label,width)
    local c={label=label,width=width,key=key}
    if key then
      c.action=function()
        local high=statOf(key)~=nil or key=="chance"
        if m.sort==key then s.desc=not m.desc else s.desc=high end
        s.sort=key
        changed()
      end
      if s.sort==key then c.label=label..(s.desc and " -" or " +")
      elseif gear and not s.sort and key==(s.stat and "amount" or "itemLevel") then c.label=label.." -" end
    end
    return c
  end
  if gear then
    local visible,enabled,sort,desc,picked=layout(s)
    m.sort,m.desc=sort,desc
    m.enabled,m.picked,m.metadata,m.defs=enabled,picked,metadata,defs
    m.follow=function() s.manual,s.columnShift=nil,nil N.Wiki.refresh() end
    m.restore=function() s.manual,s.meta,s.columnShift=nil,nil,nil N.Wiki.refresh() end
    m.toggleColumn=function(key)
      if key=="name" or not defs[key] then return end
      if statOf(key) then
        local keys={}
        for _,k in ipairs(picked) do if k~=key then keys[#keys+1]=k end end
        if not enabled[key] then keys[#keys+1]=key end
        s.manual=keys
      else
        s.meta=s.meta or {}
        s.meta[key]=not enabled[key]
      end
      s.columnShift=nil
      N.Wiki.refresh()
    end
    local cols={}
    local function append(key)
      local d=defs[key]
      local c=column(key,d[1],d[2])
      c.label,c.tip,c.active,c.desc=d[1],{d[3] or d[1]},key==sort,desc
      c.numeric=statOf(key)~=nil or key=="reqLevel" or key=="itemLevel" or key=="chance"
      cols[#cols+1]=c
    end
    append("name")
    for _,key in ipairs(visible) do append(key) end
    m.columns,m.allColumns=cols,cols
  else
    m.sort,m.desc=s.sort,s.desc
    m.columns={column("name","Item",3.6),column("class","Type",1.65),
      column("reqLevel","Req.",.85),column("itemLevel","iLvl",.85),
      column("quality","Quality",1.45),column(nil,"Source",1.35)}
  end
end

local Skin=N.Skin
local dark,picked,gold={.067,.051,.043},{.25,.185,.108},Skin.C.wkGold
local panel,rowShade,border,chosen={.147,.11,.081},{.169,.13,.097},{.31,.253,.179},{.71,.534,.27}
local paper={.95,.896,.78}
local function fontSize(object,role,size)
  if rawget(object,"gearSize")~=size then
    Skin.font(object,role,size)
    object.gearSize=size
  end
end
local function place(f,p,x,y,w,h)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
  f:SetSize(w,h)
  f:Show()
end
local function input(p,page,key,value,hint,x,y,w,change,id,op,colour)
  local e=rawget(p,key)
  if not e then
    e=CreateFrame("EditBox",nil,p)
    p[key]=e
    e:SetAutoFocus(false)
    Skin.font(e,"input")
    Skin.rect(e,dark):SetAllPoints(e)
    Skin.edge(e,Skin.C.edge)
    Skin.call(e,"SetTextInsets",5,4,0,0)
    e.placeholder=Skin.text(e,"line")
    Skin.ink(e.placeholder,{.68,.61,.5})
    e.placeholder:SetText(hint)
    e:SetScript("OnTextChanged",function(box,user)
      if user==false or rawget(box,"mute") or not rawget(box,"change") then return end
      if box:GetText()~="" then box.placeholder:Hide() end
      box.change(box:GetText())
    end)
    for _,event in ipairs({"OnArrowPressed","OnEscapePressed","OnEnterPressed"}) do
      local _,callback=Skin.call(page.edit,"GetScript",event)
      if callback then e:SetScript(event,callback) end
    end
    if key=="query" then
      for _,event in ipairs({"OnEditFocusGained","OnEditFocusLost","OnKeyDown"}) do
        local _,callback=Skin.call(page.edit,"GetScript",event)
        if callback then e:SetScript(event,callback) end
      end
    else
      e:SetScript("OnArrowPressed",nil)
      e:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
      e:SetScript("OnEnterPressed",function(box) box:ClearFocus() end)
      if key=="lo" or key=="hi" or key=="ilo" or key=="ihi" then
        Skin.call(e,"SetNumeric",true)
        Skin.call(e,"SetMaxLetters",3)
      elseif key:sub(1,6)=="direct" then Skin.call(e,"SetMaxLetters",9) end
    end
    e:SetScript("OnHide",function(box) box:ClearFocus() box.change=nil end)
  end
  e.change=change
  fontSize(e,"input",page.w>=1220 and 14 or 13)
  e.placeholder:SetText(hint)
  place(e,p,x,y,w,24)
  local text=tostring(value or "")
  if id then text=N.CompendiumGearPicker.paintNumber(e,id,op,text,colour)
  elseif e:GetText()~=text then e.mute=true e:SetText(text) e.mute=nil end
  if text=="" or id then place(e.placeholder,e,5,0,w-5,24) end
  if text~="" then e.placeholder:Hide() end
end

-- Toolbar frames are pooled for the life of the client. Drop closures that
-- own the catalogue when a toolbar retires, including hidden query fields.
local function retireToolbar(p)
  for _,key in ipairs({"query","words","lo","hi","ilo","ihi","draft"}) do
    local e=rawget(p,key)
    if e then
      e.change=nil
      e:ClearFocus()
      if key=="draft" then
        e:SetScript("OnEnterPressed",nil)
        e:SetScript("OnEscapePressed",nil)
      end
    end
  end
  for _,e in pairs(rawget(p,"direct") or {}) do
    e:ClearFocus()
    e.change=nil
    e:SetScript("OnEscapePressed",nil)
  end
  for _,k in ipairs({"lo","hi","ilo","ihi"}) do
    local e=rawget(p,k)
    if e then e:SetScript("OnEscapePressed",nil) end
  end
  for _,b in ipairs(p.pool) do b.action,b.tip=nil,nil end
  if N.CompendiumGearPicker.dismiss then N.CompendiumGearPicker.dismiss(p) end
  N.CompendiumGearPicker.hide(p)
end
local function toolbar(p,w,page,m,ctx,gear)

  if not rawget(p,"pool") then
    p.pool={}
    p.filterBg=Skin.rect(p,panel,"BACKGROUND",-5)
    p:SetScript("OnHide",retireToolbar)
  end
  local s,n=ctx.state,0
  local wide=w>=1110
  local roomy=w>=1200
  local function button(label,x,y,width,h,action,active,icon,tip,ink)
    n=n+1
    local b=p.pool[n]
    if not b then
      b=CreateFrame("Button",nil,p)
      p.pool[n]=b
      b.edge=Skin.edge(b,Skin.C.edge)
      b.bg=Skin.rect(b,dark)
      b.bg:SetAllPoints(b)
      Skin.rect(b,gold,"HIGHLIGHT",0,.12):SetAllPoints(b)
      b.line=Skin.rect(b,gold,"OVERLAY")
      b.pic=b:CreateTexture(nil,"ARTWORK")
      b.caption=Skin.text(b,"line")
      Skin.call(b.caption,"SetJustifyH","CENTER")
      b:SetScript("OnClick",function() Skin.tipHide() if rawget(b,"action") then page.activate(b.action) end end)
      b:SetScript("OnEnter",function()
        b.hover=true
        if rawget(b,"tip") then Skin.tipShow(b,{b.tip}) end
      end)
      local function leave()
        if rawget(b,"hover") then b.hover=nil Skin.tipHide() end
      end
      b:SetScript("OnLeave",leave)
      b:SetScript("OnHide",function() leave() b.action,b.tip=nil,nil end)
    end
    if rawget(b,"hover") and b.tip~=tip then
      if tip then Skin.tipShow(b,{tip}) else Skin.tipHide() end
    end
    b.action,b.tip,b.menuKey=action,tip,nil
    place(b,p,x,y,width,h)
    if rawget(b,"arrow") then for _,tex in ipairs(b.arrow) do tex:Hide() end end
    local surface=active and picked or action and dark or y>=35 and panel or {.077,.063,.054}
    Skin.fill(b.bg,surface)
    Skin.edgeColour(b.edge,active and chosen or action and border or surface)
    fontSize(b.caption,"line",roomy and 14 or 12)
    if active then place(b.line,b,0,h-2,width,2) else b.line:Hide() end
    local top,left=0,1
    if icon then
      b.pic:SetTexture(icon)
      Skin.call(b.pic,"SetDesaturated",false)
      b.pic:SetTexCoord(.06,.94,.06,.94)
      if h<=19 then
        place(b.pic,b,4,1,16,16)
        left=23
      else
        Skin.call(b.pic,"SetDesaturated",label=="One-hand" or label=="Two-hand" or label=="Relic")
        place(b.pic,b,(width-26)/2,3,26,26)
        top=29
      end
    else b.pic:Hide() end
    if rawget(b,"countText") then b.countText:Hide() end
    if label then
      if h<=19 and left==1 then left=5 end
      Skin.call(b.caption,"SetJustifyH",h<=19 and "LEFT" or "CENTER")
      place(b.caption,b,left,top,width-left-1,h-top)
      Skin.ink(b.caption,ink or (active and gold or {.91,.87,.76}))
      b.caption:SetText(label)
    else b.caption:Hide() end
  end
  local function flat(b,c)
    Skin.fill(b.bg,c)
    Skin.edgeColour(b.edge,c)
  end
  local function arrow(b,width)
    b.arrow=rawget(b,"arrow") or {}
    for i=1,3 do
      local line=b.arrow[i] or Skin.rect(b,{.71,.61,.47},"ARTWORK")
      b.arrow[i]=line
      place(line,b,width-9-i,14-i,i*2-1,1)
    end
    place(b.caption,b,4,0,width-17,24)
    Skin.call(b.caption,"SetJustifyH","LEFT")
  end
  local tabs={}
  for _,t in ipairs(m.tabs) do tabs[t.label]=t end
  local function tab(name,x,y,width,label)
    local key=gear and ({Columns="columns",Slot="slot",Types="subtype",Binding="bind",Source="source",Suffix="suffix",Effect="effect"})[name]
    if key then
      button(label or name,x,y,width,24,function()
        N.CompendiumGearPicker.menu(p,page,m,s,key,x,y+26,width)
      end,s[key]~=nil,nil,name)
      local b=p.pool[n]
      b.menuKey=key
      if key=="columns" then
        b.pic:SetTexture("Interface\\AddOns\\KoboldsCandle\\Art\\icon_cog.tga")
        b.pic:SetTexCoord(0,1,0,1)
        place(b.pic,b,4,4,16,16)
        place(b.caption,b,19,0,width-20,24)
      elseif width>=97 then arrow(b,width) end
      return
    end
    local t=tabs[name]
    if t then button(label or name,x,y,width,24,t.action,t.active,nil,label and name) end
  end
  local x,y=0,wide and 53 or 36
  local start=wide and 254 or 148
  local top=wide and 13 or 6
  tab("All items",start,top,wide and 90 or 78)
  tab("Gear finder",start+(wide and 96 or 81),top,wide and 111 or 94)
  if wide then
    for i=1,n do flat(p.pool[i],{.077,.063,.054}) end
    if not rawget(p,"badge") then
      p.badge=p:CreateTexture(nil,"ARTWORK")
      p.badge:SetTexture("Interface\\Icons\\INV_Chest_Chain_05")
      p.badge:SetTexCoord(.07,.93,.07,.93)
    end
    place(p.badge,p,4,8,34,34)
  elseif rawget(p,"badge") then p.badge:Hide() end
  p.heading=rawget(p,"heading") or Skin.text(p,"zone",Skin.C.wkTitle)
  fontSize(p.heading,"pgHead",wide and 24 or 16)
  place(p.heading,p,wide and 47 or 4,wide and 6 or 4,wide and 205 or 143,wide and 38 or 28)
  p.heading:SetText("Items and gear")
  p.filterBg:Hide()
  local extra=0
  if gear then
    m.gearTable=true
    Items.preview(ctx,m,wide)
    -- Pin Item. In a narrow comparison, retain the watched stats ahead
    -- of metadata. Long custom layouts scroll horizontally by column.
    local cols,shown=m.allColumns,{}
    local cap=m.detail and (wide and 7 or 4) or 10
    local maxShift=math.max(0,#cols-cap)
    local shift=m.detail and 0 or math.min(maxShift,s.columnShift or 0)
    -- Keep a sorted header in view through column edits. An explicit
    -- horizontal scroll can still move away from it.
    if maxShift>0 and not m.detail and s.columnShift==nil then
      for i=cap+1,#cols do
        if cols[i].active then shift=i-cap break end
      end
    end
    shown[1]=cols[1]
    if m.detail and not wide then
      for i=2,#cols do
        if statOf(cols[i].key) and #shown<cap then shown[#shown+1]=cols[i] end
      end
      for i=2,#cols do
        if not statOf(cols[i].key) and #shown<cap then shown[#shown+1]=cols[i] end
      end
    else
      for i=2+shift,math.min(#cols,cap+shift) do shown[#shown+1]=cols[i] end
    end
    m.columns=shown
    if m.view then
      m.view.columns=shown
      m.view.shown,m.view.queue,m.view.next={},{},1
    end
    local expanded=s.expanded
    if expanded==nil then expanded=wide end
    local filterStart=y-4
    local function finish()
      if y>filterStart+4 then place(p.filterBg,p,0,filterStart,w,y-filterStart) end
      if N.CompendiumGearPicker.update then N.CompendiumGearPicker.update(p,page,m,s) end
      if maxShift>0 and not m.detail then
        local function move(step) s.columnShift=math.min(maxShift,math.max(0,shift+step)) ctx.refresh() end
        button("<",w-205,y,32,22,function() move(-1) end,shift>0,nil,"Previous column")
        button((shift+1).." - "..(shift+cap-1).." of "..(#cols-1).." columns",w-171,y,137,22,nil,false,nil,nil,gold)
        button(">",w-32,y,32,22,function() move(1) end,shift<maxShift,nil,"Next column")
        y=y+25
      end
      for i=n+1,#p.pool do p.pool[i]:Hide() end
      return y+5
    end
    local right=w-339
    local searchX=wide and math.max(563,right-290) or 409
    local count=m.total and m.slotCounts and (#m.rows..(#m.rows==1 and " item" or " items"))
      or m.empty:find("Loading") and "Loading..." or m.empty:find("Searching") and "Searching..." or "Unavailable"
    button(count,wide and searchX-97 or 327,top,wide and 94 or 78,24,nil,false,nil,m.subtitle or m.empty,gold)
    input(p,page,"query",s.query,m.filter.placeholder,searchX,top,right-searchX-4,m.filter.change)
    button("Edit query",right,top,82,24,m.editQuery,s.draft~=nil)
    tab("Reset",right+85,top,56)
    button(expanded and "Hide filters" or "Show filters",right+144,top,98,24,function()
      s.expanded=not expanded s.menu=nil ctx.refresh()
    end,expanded)
    tab("Columns",right+245,top,94)
    local show=expanded and not s.draft
    if not show then
      for _,key in ipairs({"lo","hi","ilo","ihi","words"}) do
        local field=rawget(p,key)
        if field then field:ClearFocus() field:Hide() end
      end
      N.CompendiumGearPicker.hide(p)
    end
    if not show or not wide then
      for _,field in pairs(rawget(p,"direct") or {}) do field:ClearFocus() field:Hide() end
    end
    if s.draft then
      local width=w-153
      local focus=not rawget(p,"draft") or not p.draft:IsShown()
      input(p,page,"draft",s.draft,"slot:head type:cloth int>=10 sta>=8",0,y,width,function(t) s.draft=t end)
      local function cancel() p.draft:ClearFocus() s.draft,s.problem=nil,nil ctx.refresh() end
      local function apply() p.draft:ClearFocus() m.applyQuery(p.draft:GetText()) end
      p.draft:SetScript("OnEnterPressed",apply)
      p.draft:SetScript("OnEscapePressed",cancel)
      if focus then p.draft:SetFocus() p.draft:HighlightText() end
      button("Apply",width+5,y,70,24,apply,true)
      button("Cancel",width+78,y,72,24,cancel)
      y=y+28
      if s.problem then button(s.problem,0,y,w,24,nil,false,nil,s.problem,gold) y=y+26 end
      return finish()
    elseif rawget(p,"draft") then
      p.draft:ClearFocus()
      p.draft:Hide()
      p.draft:SetScript("OnEnterPressed",nil)
      p.draft:SetScript("OnEscapePressed",nil)
    end
    if not show then return finish() end
    local lead=wide and 78 or 0
    if wide then button("Slots",0,y+4,lead-3,24,nil,false,nil,nil,gold) end
    local stride=math.floor((w-lead-(wide and math.min(540,w-678) or 316))/20)
    for i,v in ipairs(m.iconBar) do
      local count=m.slotCounts and (m.slotCounts[v.tip] or 0) or m.empty
      button(nil,lead+(i-1)*stride,y,stride-2,32,v.action,v.active,v.icon,v.tip.." ("..count..")")
    end
    local function choices(k,default,labels)
      if type(s[k])=="table" then
        local count=0
        for _ in pairs(s[k]) do count=count+1 end
        return count.." "..default
      end
      return choiceText(s[k],labels) or default
    end
    x=lead+stride*20
    local step=math.floor((w-x)/(wide and 4 or 3))
    tab("Slot",x,y+4,step-3,choices("slot","Slots"))
    tab("Types",x+step,y+4,step-3,choices("subtype","Types"))
    tab("Source",x+step*2,y+4,step-3,choices("source","Drop type"))
    if wide then tab("Binding",x+step*3,y+4,step-3,choices("bind","Binding",binds)) end
    y=y+(wide and 41 or 37)
    if wide then button("Quality",0,y,lead-3,24,nil,false,nil,nil,gold) end
    x=lead
    for i=0,5 do
      local name=WI.QUALITY[i]
      local width=18+#name*7
      button(name,x,y,width,24,function() m.toggle("quality",i) end,s.quality and matches(s.quality,i),nil,name,{Skin.qualityColour(i)})
      x=x+width+3
    end
    local function range(title,lo,hi,limit)
      local draft=s.ranges or {}
      local function read(k) return draft[k] or tostring(s[k] or "") end
      local function valid(t) return t=="" or t:match("^%d+$") and tonumber(t)<=limit end
      local function edit(k,t)
        draft[k]=t
        s.ranges=draft
        local a,b=read(lo),read(hi)
        if not valid(a) or not valid(b) or (tonumber(a) or 0)>(tonumber(b) or limit) then
          s[lo.."Error"]=true ctx.refresh() return
        end
        s[lo.."Error"],draft[lo],draft[hi]=nil,nil,nil
        s[lo],s[hi]=tonumber(a),tonumber(b)
        s.scroll,s.preview,s.roll,s.shellCursor=0,nil,nil,nil
        N.Wiki.refresh()
      end
      local err=s[lo.."Error"]
      button(err and title.." !" or title,x,y,60,24,nil,false,nil,"Min must be at most max, up to "..limit,err and {1,.34,.2} or gold)
      for i,key in ipairs({lo,hi}) do
        input(p,page,key,read(key),i==1 and "Min" or "Max",x+62+(i-1)*49,y,46,function(t) edit(key,t) end)
        p[key]:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
        p[key]:SetScript("OnEscapePressed",function(e) e:ClearFocus() draft[lo],draft[hi],s[lo.."Error"]=nil,nil,nil ctx.refresh() end)
      end
      x=x+161
    end
    range("Req","lo","hi",60)
    range("iLvl","ilo","ihi",999)
    if not wide then tab("Binding",x,y,115,choices("bind","Binding",binds)) x=0 y=y+29 end
    step=math.floor((w-x)/4)
    tab("Effect",x,y,step-3,choices("effect","Any effect",effects))
    input(p,page,"words",s.words,"Effect words",x+step,y,step-3,function(t) m.setFilter("words",t) end)
    tab("Suffix",x+step*2,y,step-3,s.suffix and D.suffixes[s.suffix] or "Any suffix")
    local moreX,moreY,moreW=x+step*3,y+26,step-3
    button("More stats",moreX,y,moreW,24,function()
      N.CompendiumGearPicker.menu(p,page,m,s,"more",moreX,moreY,moreW)
    end,#m.activeRules>0,nil,"Search all available stats")
    p.pool[n].menuKey="more"
    y=y+(wide and 34 or 29)
    if wide then
      p.direct=rawget(p,"direct") or {}
      local width=math.floor(w/4.3)
      local schools={"Arcane","Fire","Frost","Nature","Shadow"}
      local art={136096,135812,135846,136048,136197}
      for index,ids in ipairs(G.panel) do
        local left=math.min(3,index-1)*width
        local span=index<4 and width-12 or w-left
        local fieldW=math.floor(width*.31)
        local edge=left+span-(index==4 and fieldW+31 or 0)
        local name=({"Primary attributes","Modifiers","Defense","Damage","Resistance"})[index]
        button(name,index>=4 and edge-fieldW or left,y,index>=4 and fieldW or span,22,nil,false,nil,nil,gold)
        if index==4 then button("School",left,y,edge-left-fieldW-3,22,nil,false,nil,nil,gold) end
        if index<=4 then
          Skin.call(p.pool[n].caption,"SetJustifyH","LEFT")
          place(p.pool[n].caption,p.pool[n],8,0,edge-left-fieldW-12,22)
        end
        for i,id in ipairs(ids) do
          local at,found=G.find(s,id)
          local k=suffix(at)
          local op=found and s["op"..k] or ">="
          local value=found and G.number(s["minimum"..k] or 1) or ""
          local line=y+25+(i-1)*29
          local pair=G.byId[id]
          if index~=5 then
            local label=index==4 and schools[i] or id==41 and "Spell healing" or pair[2]
            button(label,left,line,edge-left-fieldW-3,24,function() m.saveStat(id,op,value~="" and value or 1) end,found,nil,pair[2])
            local labelButton=p.pool[n]
            flat(labelButton,found and picked or i%2==0 and panel or rowShade)
            local inset=index==4 and 29 or 8
            Skin.call(labelButton.caption,"SetJustifyH","LEFT")
            place(labelButton.caption,labelButton,inset,0,edge-left-fieldW-inset-6,24)
          else
            button(nil,edge-fieldW-26,line,24,24,function() m.saveStat(id,op,value~="" and value or 1) end,found,nil,pair[2])
          end
          if index>=4 then
            local pic=p.pool[n].pic
            pic:SetTexture(art[i])
            pic:SetTexCoord(.06,.94,.06,.94)
            Skin.call(pic,"SetDesaturated",false)
            place(pic,p.pool[n],3,3,18,18)
          end
          button(op,edge-fieldW,line,29,24,function()
            N.CompendiumGearPicker.menu(p,page,m,s,"operator",edge-fieldW,line+25,29,id)
          end,found,nil,"Change operator for "..pair[2])
          local key="direct"..tostring(id)
          input(p,page,key,value,"-",edge-fieldW+30,line,fieldW-30,function(t)
            if t=="" and found then m.setFilter("stat"..k,nil)
            elseif t~="" and not m.saveStat(id,op,t) then Skin.ink(p[key],{1,.35,.2}) end
          end,id,op,found and gold or paper)
          local field=p[key]
          p.direct[id]=field
          field:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
          field:SetScript("OnEscapePressed",function(e) e:ClearFocus() ctx.refresh() end)
        end
      end
      y=y+174
    end
    if s.more or not wide then
      N.CompendiumGearPicker.draw(p,page,m,s,4,y,math.min(480,w-8),w-8)
      y=y+75
    else N.CompendiumGearPicker.hide(p) end
    return finish()
  end
  local width=w-602
  input(p,page,"query",s.query,m.filter.placeholder,x,y,width,m.filter.change)
  x=x+width+6
  if not gear then
    tab("Type",x,y,112,WI.CLASS[s.class] or "All types")
    tab("Quality",x+116,y,107,WI.QUALITY[s.quality] or "All qualities")
    tab("Source",x+227,y,109,s.source or "All sources")
    x=x+340
  end
  tab("Level",x,y,50)
  input(p,page,"lo",s.lo,"Min",x+54,y,41,function(t) m.setFilter("lo",tonumber(t)) end)
  input(p,page,"hi",s.hi,"Max",x+99,y,41,function(t) m.setFilter("hi",tonumber(t)) end)
  if not gear then
    tab("Reset",x+144,y,52)
    button(tostring(#m.rows),x+198,y,56,24,nil,false,nil,nil,gold)
  end
  for i=n+1,#p.pool do p.pool[i]:Hide() end
  return y+28+extra
end

function Items.build(ctx)
  local gear=ctx.kind=="gear"
  local m={title=gear and "Gear finder" or "Items and gear",rows={},empty="Item information unavailable."}
  controls(ctx,m,gear)
  m.toolbarKey=ctx.kind
  m.toolbar=function(p,w,page) return toolbar(p,w,page,m,ctx,gear) end
  local section=ctx.model.sections and ctx.model.sections[1]
  if not section then return m end
  if section.loading then m.empty="Loading items..." return m end
  local job=gear and ctx.model.gear and ctx.model.gear.job
  if gear and (not job or job.missing.Items) then return m end
  local raw=gear and job.catalog.finder or section.rows
  if not raw or #raw==0 then m.empty=section.empty or m.empty return m end
  local s=ctx.state
  if gear then
    local catalogue=job.catalog.finder
    if not catalogue then return m end
    m.coverage=function() return G.coverage(catalogue) end
    m.total,m.rolls=#catalogue,catalogue.rolls
    if not job.search or not job.search.ready then m.empty="Searching gear..." return m end
    redraw(job.search,s,ctx,m)
  else
    local catalogue=records(raw)
    local result=queryJob(catalogue,s,s.sort,s.desc)
    while result.step() do end
    redraw(result,s,ctx,m)
    m.total=#catalogue
  end
  m.empty="No matching items. Try Reset."
  if #m.rows==0 then
    if s.lo and s.hi and s.lo>s.hi then
      m.empty="Minimum level is above maximum. Change either level to see items."
    elseif gear and #m.activeRules>0 then
      m.empty="No single piece meets all filters. Edit a stat or remove a rule."
      for _,rule in ipairs(m.activeRules) do
        if m.coverage()[rule.id]==0 then
          m.empty="No pieces in this catalogue have "..rule.pair[2]..". Remove that stat to keep the other filters."
          break
        end
      end
    end
  end
  local summary={#m.rows..(#m.rows==1 and " item" or " items")}
  local function add(x) if x then summary[#summary+1]=x end end
  add(choiceText(s.slot)) add(choiceText(s.subtype)) add(WI.CLASS[s.class]) add(choiceText(s.quality,WI.QUALITY)) add(choiceText(s.source))
  if s.lo or s.hi then add("Lv "..(s.lo or 0).."-"..(s.hi or 60)) end
  if s.suffix then add(D.suffixes[s.suffix]) end
  for i=1,nextRule(s)-1 do
    local k=suffix(i)
    add(ruleName[s["stat"..k]].." "..(s["op"..k] or ">=")..(s["minimum"..k] or 1))
  end
  if s.effect then add(choiceText(s.effect,effects)) end
  if s.words and s.words~="" then add(s.words) end
  if s.ilo or s.ihi then add("iLvl "..(s.ilo or 0).."-"..(s.ihi or "")) end
  if s.zone then add(choiceText(s.zone)) end
  if s.bind then add(binds[s.bind]) end
  m.subtitle=table.concat(summary,"  /  ")
  return m
end
N.Redesign.register("Items",Items.build)
