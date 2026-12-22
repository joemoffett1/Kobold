-- Native catalogue. Reuse WikiItem's sliced list and the gear source job.
-- Only visible rows ask for icons, quality colours, tooltips or formatted cells.
local N = KoboldsCandleNS
local WI, D = N.WikiItem, N.CompendiumItemsData
local Items = {}
N.CompendiumItems = Items
local stats = {
  {3,"Agility","agi"},{4,"Strength","str"},{5,"Intellect","int"},{6,"Spirit","spi"},{7,"Stamina","sta"},
  {38,"Attack power","ap"},{39,"Ranged attack power","rap"},{45,"Spell power","sp"},{41,"Healing","healing"},{42,"Spell damage","spell-dmg"},
  {31,"Hit","hit"},{32,"Crit","crit"},{36,"Haste","haste"},{37,"Expertise","expertise"},{12,"Defense","defense"},{13,"Dodge","dodge"},{14,"Parry","parry"},
  {15,"Block","block"},{48,"Block value","block-value"},{43,"Mana per 5 sec","mp5"},{46,"Health per 5 sec","hp5"},
  {51,"Fire resistance","fire-res"},{52,"Frost resistance","frost-res"},{54,"Shadow resistance","shadow-res"},{55,"Nature resistance","nature-res"},
  {56,"Arcane resistance","arcane-res"},{53,"Holy resistance","holy-res"},{124,"All resistances","all-res"},{47,"Spell penetration","spell-pen"},
  {83,"Weapon damage","weapon-dmg"},{84,"Holy damage","holy-dmg"},{85,"Fire damage","fire-dmg"},{86,"Nature damage","nature-dmg"},
  {87,"Frost damage","frost-dmg"},{88,"Shadow damage","shadow-dmg"},{89,"Arcane damage","arcane-dmg"},
  {0,"Mana","mana"},{1,"Health","health"},{119,"Fire penetration","fire-pen"},{121,"Frost penetration","frost-pen"},{50,"Bonus armor","bonus-armor"},
  {131,"AP vs beasts","ap-vs-beasts"},{125,"AP vs humanoids","ap-vs-humanoids"},{128,"AP vs undead","ap-vs-undead"},{127,"AP vs demons","ap-vs-demons"},
  {126,"AP vs elementals","ap-vs-elementals"},{129,"AP vs dragonkin","ap-vs-dragonkin"},{132,"AP vs mechanicals","ap-vs-mechanicals"},
  {136,"Spell damage vs undead","spell-vs-undead"},{134,"Spell damage vs elementals","spell-vs-elementals"},{133,"Spell damage vs humanoids","spell-vs-humanoids"},
  {135,"Spell damage vs demons","spell-vs-demons"},{137,"Spell damage vs dragonkin","spell-vs-dragonkin"},
  {96,"Daggers","daggers"},{103,"Swords","swords"},{93,"Axes","axes"},{100,"Maces","maces"},{98,"Fist Weapons","fist-weapons"},
  {92,"2H swords","2h-swords"},{90,"2H axes","2h-axes"},{91,"2H maces","2h-maces"},{101,"Polearms","polearms"},{94,"Bows","bows"}
}
-- Armor, DPS and swing time are item facts, never bonus stats on suffixes or enchants.
Items.stats=stats
local rules={{"armor","Armor","armor"},{"dps","DPS","dps"}}
if D and D.speed then rules[#rules+1]={"speed","Speed","speed"} end
local function speed(id) return D and D.speed and D.speed[id] end
local ruleName={}
for _,pair in ipairs(stats) do rules[#rules+1]=pair end
for _,pair in ipairs(rules) do ruleName[pair[1]]=pair[2] end
local function suffix(i) return i==1 and "" or tostring(i) end
local function nextRule(s,id)
  local i=1
  while s["stat"..suffix(i)] do
    if s["stat"..suffix(i)]==id then return i,true end
    i=i+1
  end
  return i,false
end
local function removeRule(s,i)
  repeat
    local a,b=suffix(i),suffix(i+1)
    s["stat"..a],s["op"..a],s["minimum"..a]=s["stat"..b],s["op"..b],s["minimum"..b]
    i=i+1
  until not s["stat"..a]
end
local function compare(v,op,n)
  n=n or 1
  if op=="=" then return v==n end
  if op=="<=" then return v<=n end
  if op=="<" then return v<n end
  if op==">" then return v>n end
  return v>=n
end
local function better(a,b)
  for i=1,#a do
    if a[i]~=b[i] then return a[i]>b[i] end
  end
  return false
end
-- Match every rule against one attainable suffix. Compare in query order.
local function amount(id,s,only)
  local wanted=only or s.suffix
  if not s.stat and not wanted then return true end
  if not D then return false end
  local rolls=D.rolls[id]
  if wanted and not (rolls and rolls[wanted]) then return false end
  if not s.stat then return true end
  local fixed=D.fixed[id]
  local numbers,best
  local function test(roll)
    local values={}
    for i=1,#rules do
      local k=suffix(i)
      local stat=s["stat"..k]
      if not stat then break end
      local v
      if stat=="speed" then
        v=speed(id)
        if not v then return end
      elseif stat=="armor" or stat=="dps" then
        numbers=numbers or N.WikiData.cp("itemNumbers",id) or {}
        v=numbers[stat]
        if not v then return end
      else
        v=(fixed and fixed[stat] or 0)+(roll and roll[stat] or 0)
      end
      if not compare(v,s["op"..k],s["minimum"..k]) then return end
      values[i]=v
    end
    if not best or better(values,best) then best=values end
  end
  if wanted then test(rolls[wanted])
  elseif rolls then for _,roll in pairs(rolls) do test(roll) end
  else test() end
  return best~=nil,best and best[1],best
end
local function shown(stat,n)
  if stat=="armor" then return tostring(n) end
  if stat=="dps" then return string.format("%.1f",n) end
  if stat=="speed" then return string.format("%.2f",n) end
  return string.format("%+d",n)
end
local weaponSlot={["Main hand"]=true,["One-hand"]=true,["Two-hand"]=true,Ranged=true}
local armorSlot={Head=true,Shoulders=true,Back=true,Chest=true,Wrists=true,Hands=true,
  Waist=true,Legs=true,Feet=true,["Off hand"]=true}
local weapons={[0]="Axe","Axe","Bow","Gun","Mace","Mace","Polearm","Sword","Sword",
  [10]="Staff",[13]="Fist Weapon",[15]="Dagger",[16]="Thrown",[18]="Crossbow",[19]="Wand"}
local weaponType={}
for _,name in pairs(weapons) do weaponType[name]=true end
local function allSelected(value,group)
  if type(value)~="table" then return group[value] end
  for k in pairs(value) do if not group[k] then return false end end
  return next(value)~=nil
end
local function metric(s)
  if not N.WikiData.compendium() then return end
  if s.class==2 or allSelected(s.slot,weaponSlot) or allSelected(s.subtype,weaponType) then return "dps" end
  if s.class==4 or allSelected(s.slot,armorSlot) then return "armor" end
  for i=1,#rules do
    local stat=s["stat"..suffix(i)]
    if not stat then break end
    if stat=="speed" or stat=="dps" then return "dps" end
  end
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
local venues
local function dropKind(w)
  if w.kind~="Drop" then return w.kind end
  if w.holder=="object" or w.holder=="item" then return "Chest" end
  if not venues then
    venues={}
    for _,d in ipairs(N.WikiDungeon.instances().list) do
      local zone={kind=d.kind=="raid" and "Raid" or "Dungeon"}
      for _,boss in ipairs(N.WikiDungeon.bossRows(d.key)) do
        -- Encounter IDs are not creature IDs. Match names inside this instance.
        if boss.name then zone[boss.name]=true end
      end
      venues[d.key]=zone
    end
  end
  local zone=venues[w.zone]
  if not zone then return "World drop" end
  return zone.kind..(zone[w.name] and " boss" or " trash")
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
    for _,way in ipairs(r.sources) do
      local kind=method(way)
      if (not zone or matches(zone,(way.zoneName or ""):lower()))
          and (matches(chosen,kind) or matches(chosen,dropKind(way))) then return kind or way.how,way end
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
local effects={[0]="Use","Equip","On hit"}
local function effectText(id,selected,tip)
  local I=KoboldDB and KoboldDB.part("Items")
  if not (I and I.effects) then return "-" end
  local label
  for _,fx in ipairs(I.effects(id) or {}) do
    if matches(selected,fx.trigger) then
      local t=effects[fx.trigger] or "Other"
      local name=N.Wiki.spellName(fx.spell)
      tip[#tip+1]=t.." - "..(name or ("Spell "..tostring(fx.spell)))
      label=label or t
    end
  end
  return label or "-"
end

local colours={}
local function present(r,s,refresh,values)
  local id=r.item
  local kind,way=source(r,s.source,s.zone)
  local cells={r.slot or WI.CLASS[r.class] or "Other",r.reqLevel and r.reqLevel>0 and r.reqLevel or "-",r.itemLevel or "-",
    WI.QUALITY[r.quality] or "?",kind or "-"}
  local tip={r.name.."  #"..id,WI.kindOf(r.class,r.subclass) or ""}
  if r.sources then
    local rate,old=chance(id,way)
    cells[5]="-"
    if s.stat then
      cells[5]=shown(s.stat,values[1])
      if s.stat2 then
        local both=cells[5].."/"..shown(s.stat2,values[2])
        cells[5]=#both<=8 and both or cells[5]
      end
      for i,n in ipairs(values) do
        local stat=s["stat"..suffix(i)]
        tip[#tip+1]=ruleName[stat].." "..shown(stat,n)
      end
    elseif D and D.rolls[id] then
      cells[5]="Roll"
    elseif D and D.fixed[id] then
      for _,pair in ipairs(stats) do
        local n=D.fixed[id][pair[1]]
        if n then
          if cells[5]=="-" then cells[5]=string.format("%+d ",n)..pair[2]:sub(1,3) end
          tip[#tip+1]=pair[2].." "..n
        end
      end
    end
    cells[6]=effectText(id,s.effect,tip)
    cells[7]=way and way.name or kind or "-"
    cells[8]=rate and (old and rate.."*" or rate) or "-"
    local key=metric(s)
    if key then
      local facts=N.WikiData.cp("itemNumbers",id)
      cells[9]=facts and facts[key] and shown(key,facts[key]) or "-"
      if key=="dps" and D and D.speed then
        local seconds=speed(id)
        cells[10]=seconds and shown("speed",seconds) or "-"
        if seconds then tip[#tip+1]="Weapon speed "..cells[10].." s" end
      end
    end
    tip[#tip+1]=(kind or "Source").." - "..cells[7]
    if way and way.zoneName then tip[#tip+1]=way.zoneName end
    if old then tip[#tip+1]="* Original game rate, unconfirmed in Forever" end
    if s.suffix then tip[#tip+1]=D.suffixes[s.suffix] end
  else
    tip[#tip+1]=r.acquisition and r.acquisition:match("^%a+")==kind and r.acquisition or cells[5]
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
      local roll=s.preview==id and s.roll or s.suffix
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
  return {label=r.name,colour=colours[q],icon=icon or {item=id},cells=cells,
    action=pick or open,tip=tip,selected=r.sources and s.preview==id,
    preview=pick and open,item=r.sources and id}
end
-- Store cheap proxies for the shell's numeric list, keyed only for the life of
-- a catalogue. Construct presentation data on demand for the bounded row pool.
local proxy={__index=function(p,key)
  local row=rawget(p,"drawn")
  if not row then row=present(p.record,p.state,p.refresh,rawget(p,"values")) p.drawn=row end
  return row[key]
end}
local cache=setmetatable({},{__mode="k"})
local function records(raw,gear)
  if cache[raw] then return cache[raw] end
  local rows,byId={},{}
  local fallback=not N.WikiData.compendium() and N.SearchView and N.SearchView.junkName
  for _,a in ipairs(raw) do
    local r=a
    if gear then
      local it=a.it
      r={name=it.name,item=it.id,class=it.class,subclass=it.subclass,quality=it.quality,
        reqLevel=it.required_level,itemLevel=it.item_level,slot=it.slot==28 and "Relic" or a.slot,icon=it.icon,sources=a.sources,subtype=a.type}
    end
    local name=r.name
    if name and not r.temporary and not r.notInGame and not r.junk and
        not (fallback and fallback(name)) and not name:find("^%[TEMP%]") then
      rows[#rows+1]={record=r,fold=name:lower()}
      if gear then byId[r.item]=r end
    end
  end
  if gear then
    -- The legacy scan omits crafted-only pieces. Join native recipes without
    -- modifying the job's shared sources or treating a pattern as its product.
    local crafts=KoboldDB.part("Crafts")
    if crafts and crafts.recipeIds then
      for _,spell in ipairs(crafts.recipeIds()) do
        local recipe=crafts.recipe(spell)
        local id=recipe and recipe.item
        local h=id and WI.head(id)
        if h and WI.isGear(h.class) and not N.Wiki.hidden("item",id) then
          local r=byId[id]
          if not r then
            local sub=h.class==2 and weapons or WI.SUBCLASS[h.class]
            r={item=id,name=h.name,quality=h.quality,class=h.class,subclass=h.subclass,
              reqLevel=h.reqLevel,itemLevel=h.itemLevel,slot=h.slot==23 and "Off hand" or h.slot==25 and "Ranged" or WI.SLOT[h.slot],sources={},subtype=sub and sub[h.subclass]}
            if h.class==4 and h.subclass==6 then r.subtype="Shield" end
            rows[#rows+1]={record=r,fold=h.name:lower()}
            byId[id]=r
          elseif not r.crafted then
            local copy={}
            for i,v in ipairs(r.sources) do copy[i]=v end
            r.sources=copy
          end
          r.crafted=true
          local name=N.WikiProfData.name(recipe.skill_line) or "Crafted"
          r.sources[#r.sources+1]={id=spell,kind="Crafted",holder="recipe",name=name}
        end
      end
    end
    -- Sort names within each item level. Comparing all records at once
    -- repeats the same level lookups thousands of times on first open.
    local buckets,levels={},{}
    rows.slotCounts={}
    rows.rolls=0
    for _,p in ipairs(rows) do
      local r=p.record
      local level=r.itemLevel or -1
      local bucket=buckets[level]
      if not bucket then
        bucket={}
        buckets[level]=bucket
        levels[#levels+1]=level
      end
      bucket[#bucket+1]=p
      if r.slot then rows.slotCounts[r.slot]=(rows.slotCounts[r.slot] or 0)+1 end
      if D and D.rolls[r.item] then rows.rolls=rows.rolls+1 end
    end
    local function byName(a,b)
      if a.fold~=b.fold then return a.fold<b.fold end
      return a.record.item<b.record.item
    end
    table.sort(levels)
    local index=0
    for i=#levels,1,-1 do
      local bucket=buckets[levels[i]]
      table.sort(bucket,byName)
      for _,p in ipairs(bucket) do index=index+1 rows[index]=p end
    end
  end
  cache[raw]=rows
  return rows
end

local function results(rows,s,refresh,levels)
  local out={}
  local query=(s.query or ""):lower():match("^%s*(.-)%s*$")
  local id=tonumber(query)
  local I=KoboldDB and KoboldDB.part("Items")
  local counts={}
  local needle=s.words and s.words:lower() or ""
  local words={}
  local values
  local function matchStats(item)
    local ok,_,v=amount(item,s)
    values=v
    return ok
  end
  local function effect(item)
    if not s.effect and needle=="" then return true end
    if I and I.effects then
      for _,fx in ipairs(I.effects(item) or {}) do
        if matches(s.effect,fx.trigger) then
          if needle=="" then return true end
          local id=fx.spell
          if id then
            if not words[id] then
              local facts=N.Wiki.spellFacts(id) or {}
              words[id]=((facts.name or N.Wiki.spellName(id) or "").." "..(facts.text or "")):lower()
            end
            if words[id]:find(needle,1,true) then return true end
          end
        end
      end
    end
  end
  for _,p in ipairs(rows) do
    local r=p.record
    if (query=="" or r.item==id or p.fold:find(query,1,true))
      and (not s.class or s.class==r.class)
      and matches(s.subtype,r.subtype) and matches(s.quality,r.quality)
      and (levels or not s.lo or (r.reqLevel or 0)>=s.lo)
      and (levels or not s.hi or (r.reqLevel or 0)<=s.hi)
      and matchStats(r.item) and effect(r.item)
      and (not s.ilo or (r.itemLevel or 0)>=s.ilo)
      and (not s.ihi or (r.itemLevel or 0)<=s.ihi)
      and (not s.bind or (I.item(r.item) or {}).bonding==s.bind)
      and (not (s.source or s.zone) or source(r,s.source,s.zone)) then
      if rows.slotCounts and r.slot then counts[r.slot]=(counts[r.slot] or 0)+1 end
      if matches(s.slot,r.slot) then
        if levels then
          local lv=math.min(60,math.max(1,r.reqLevel or 0))
          levels[lv]=(levels[lv] or 0)+1
        else
          out[#out+1]=setmetatable({record=r,state=s,key=r.item,refresh=refresh,values=values},proxy)
        end
      end
    end
  end
  if levels then return end
  local key=s.sort or (s.stat and "amount")
  if key then
    local keys,ordered={},{}
    local function value(r)
      if key=="class" then return r.slot or WI.CLASS[r.class] or "" end
      if key=="speed" then return speed(r.item) or -1 end
      if key=="armor" or key=="dps" then
        local facts=N.WikiData.cp("itemNumbers",r.item)
        return facts and facts[key] or -1
      end
      if key=="chance" or key=="source" then
        local kind,way=source(r,s.source,s.zone)
        if key=="source" then return way and way.name or kind or "" end
        local _,_,rate=chance(r.item,way)
        return rate or -1
      end
      return r[key] or -1
    end
    for _,p in ipairs(out) do
      if key=="amount" then keys[p],ordered[p]=p.values[1],p.values
      else keys[p]=value(p.record) end
    end
    table.sort(out,function(a,b)
      local x,y=keys[a],keys[b]
      if x==y and s.stat2 and key=="amount" then
        for i=2,#ordered[a] do
          x,y=ordered[a][i],ordered[b][i]
          if x~=y then break end
        end
      end
      if x==y then
        local a,b=a.record,b.record
        if (a.itemLevel or 0)~=(b.itemLevel or 0) then return (a.itemLevel or 0)>(b.itemLevel or 0) end
        if a.name~=b.name then return a.name<b.name end
        return a.item<b.item
      end
      if (key=="chance" or key=="armor" or key=="dps" or key=="speed") and (x==-1 or y==-1) then return y==-1 end
      if s.desc or not s.sort then return x>y end
      return x<y
    end)
  end
  return out,counts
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
  {"type","subtype",{"Cloth","Leather","Mail","Plate","Shield","Axe","Mace","Sword","Dagger","Fist Weapon","Staff","Polearm","Bow","Gun","Crossbow","Wand","Thrown"}},
  {"rarity","quality",WI.QUALITY,true},
  {"get","source",{"Quest","Dungeon boss","Dungeon trash","Raid boss","Raid trash","Vendor","World drop","Chest","Crafted","Drop"}},
  {"effect","effect",{[0]="Use","Equip","Chance on hit"},true},
  {"binds","bind",{"Pickup","Equip"},true},
  {"suffix","suffix",D and D.suffixes or {},true}
}
local aliases={Shoulders="shoulder",Wrists="wrist"}
local function token(label) return aliases[label] or label:lower():gsub(" ","-") end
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
  for i=1,#rules do
    local suffix=suffix(i)
    if not s["stat"..suffix] then break end
    for _,pair in ipairs(rules) do
      if s["stat"..suffix]==pair[1] then
        words[#words+1]=pair[3]..(s["op"..suffix] or ">=")..(s["minimum"..suffix] or 1)
      end
    end
  end
  if s.zone then words[#words+1]='in:"'..choiceText(s.zone):gsub(', ','","')..'"' end
  if s.words and s.words~="" then words[#words+1]='effect:"'..s.words..'"' end
  if s.query and s.query~="" then words[#words+1]='"'..s.query..'"' end
  return table.concat(words," ")
end
local function parseQuery(text)
  local q={}
  local _,quotes=text:gsub('"','')
  if quotes%2~=0 then return nil,"Close the quotation mark" end
  local safe=text:lower():gsub('"[^"]*"',function(x) return (x:gsub(" ","\1")) end)
  local function read(word)
    local name=word:match('^"([^"]+)"$')
    if name then q.query=name return true end
    local key,op,value=word:match("^([%w%-]+)([:<>=]+)(.+)$")
    if not key then return end
    if key=="lvl" or key=="ilvl" then
      local a,b
      if op==":" then
        a,b=value:match("^(%d*)%-(%d*)$")
        a,b=tonumber(a),tonumber(b)
      elseif value:match("^%d+$") then
        if op==">=" or op=="=" then a=tonumber(value) end
        if op=="<=" or op=="=" then b=tonumber(value) end
      end
      if not (a or b) or (a and b and a>b) then return end
      if key=="lvl" then q.lo,q.hi=a,b else q.ilo,q.ihi=a,b end
      return true
    end
    if op==":" then
      if key=="effect" and value:match('^"[^"]+"$') then q.words=value:sub(2,-2) return true end
      if value:find(",,") or value:match("^,") or value:match(",$") then return end
      for _,group in ipairs(lists) do
        if key==group[1] or key=="in" then
          local selected={}
          for name in value:gmatch("[^,]+") do
            local choice
            if key=="in" then choice=name:match('^"([^"]+)"$')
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
          if many and (key=="binds" or key=="suffix") then return end
          q[key=="in" and "zone" or group[2]]=many and selected or first
          return true
        end
      end
    elseif (value:match("^%d+$") or (key=="dps" or key=="speed") and value:match("^%d+%.%d+$")) and (op=="=" or op==">=" or op=="<=" or op==">" or op=="<") then
      for _,pair in ipairs(rules) do
        if key==pair[3] then
          local index,duplicate=nextRule(q,pair[1])
          if duplicate then return end
          local suffix=suffix(index)
          q["stat"..suffix],q["op"..suffix],q["minimum"..suffix]=pair[1],op,tonumber(value)
          return true
        end
      end
    end
  end
  for part in safe:gmatch("%S+") do
    local word=part:gsub("\1"," ")
    if not read(word) then return nil,"Check "..word end
  end
  return q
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
    if s.sort=="amount" and not s.stat then s.sort=nil end
    if (s.sort=="dps" or s.sort=="armor") and metric(s)~=s.sort then s.sort=nil end
    if s.sort=="speed" and metric(s)~="dps" then s.sort=nil end
    s.scroll=0
    ctx.refresh()
  end
  m.rowHeight=19
  if gear then
    m.editQuery=function()
      s.draft,s.problem,s.menu=writeQuery(s),nil,nil
      ctx.refresh()
    end
    m.applyQuery=function(text)
      local q,problem=parseQuery(text or s.draft or "")
      if not q then s.problem=problem ctx.refresh() return false end
      local expanded=s.expanded
      for k in pairs(s) do s[k]=nil end
      for k,v in pairs(q) do s[k]=v end
      s.expanded=expanded
      changed()
      return true
    end
  end
  m.setFilter=function(k,v)
    s[k]=v
    s.preview,s.menu,s.roll=nil,nil,nil
    if k=="subtype" then s.class=nil end
    if not v and k:match("^stat%d*$") then removeRule(s,tonumber(k:sub(5)) or 1) end
    changed()
  end
  m.toggle=function(key,value)
    local group={}
    local current=s[key]
    if type(current)=="table" then
      for v in pairs(current) do group[v]=true end
    elseif current~=nil then group[current]=true end
    group[value]=not group[value] or nil
    local first=next(group)
    m.setFilter(key,first and next(group,first) and group or first)
  end
  m.filter={placeholder="Item name or ID",value=s.query or "",change=function(q) m.setFilter("query",q) end}
  m.tabs={{label="All items",active=not gear,action=gear and {kind="items"} or nil},
    {label="Gear finder",active=gear,action=not gear and {kind="gear"} or nil}}
  local lines={}
  local function menu(key,label,active)
    m.tabs[#m.tabs+1]={label=label,active=active or s.menu==key,action=function()
      if s.menu==key then s.menu=nil else s.menu=key end
      ctx.refresh()
    end}
    if s.menu==key then
      m.detail={title=label,lines=lines}
      return true
    end
  end
  local function option(key,value,label)
    lines[#lines+1]={label=label,icon=key=="slot" and slots[value] or nil,value=s[key]==value and "Selected" or nil,action=function()
      s[key],s.menu=value,nil
      s.preview,s.roll=nil,nil
      if key=="class" then s.subtype=nil end
      if key:match("^stat%d*$") then
        local k=key:sub(5)
        s["minimum"..k],s["op"..k]=nil,nil
        if not value then removeRule(s,tonumber(k) or 1) end
      end
      changed()
    end}
  end
  if menu("class","Type",s.class) then
    option("class",nil,"All types")
    for id=0,15 do if WI.CLASS[id] and (not gear or WI.isGear(id)) then option("class",id,WI.CLASS[id]) end end
  end
  if menu("quality","Quality",s.quality) then
    option("quality",nil,"All qualities")
    for id=0,7 do option("quality",id,WI.QUALITY[id]) end
  end
  if menu("source","Source",s.source) then
    option("source",nil,"All sources")
    for _,name in ipairs({"Drop","Vendor","Quest","Crafted"}) do option("source",name,name) end
    if gear then
      for _,name in ipairs({"Dungeon boss","Dungeon trash","Raid boss","Raid trash","Chest","World drop"}) do
        option("source",name,name)
      end
    end
    if not gear then for _,name in ipairs({"Fish","Skin","Pocket","Open"}) do option("source",name,name) end end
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
  if gear then
    m.iconBar={}
    for _,slot in ipairs(order) do
      m.iconBar[#m.iconBar+1]={icon=slots[slot],tip=slot,active=s.slot~=nil and matches(s.slot,slot),action=function()
        if s.slot==slot then m.setFilter("slot",nil) else m.setFilter("slot",slot) end
      end}
    end
    if menu("slot","Slot",s.slot) then
      option("slot",nil,"All slots")
      for _,slot in ipairs(order) do option("slot",slot,slot) end
    end
    if menu("suffix","Suffix",s.suffix) then
      option("suffix",nil,"Any suffix")
      for id,name in ipairs(D and D.suffixes or {}) do option("suffix",id,name) end
      if not D then lines[2]={label="Suffix data unavailable"} end
    end
    local function statMenu(key,title,minimum)
      if not menu(key,title,s[key]) then return end
      option(key,nil,"Any stat")
      if s[key] then
        lines[#lines+1]={label="Minimum",value=s[minimum] or 1}
        for _,delta in ipairs({-5,-1,1,5}) do
          lines[#lines+1]={label=string.format("Minimum %+d",delta),action=function()
            s[minimum]=math.max(1,(s[minimum] or 1)+delta) changed()
          end}
        end
      end
      if D then for _,pair in ipairs(rules) do
        local _,used=nextRule(s,pair[1])
        if not used or s[key]==pair[1] then option(key,pair[1],pair[2]) end
      end
      else lines[2]={label="Stats unavailable"} end
    end
    statMenu("stat","Stat","minimum")
    if s.stat then statMenu("stat2","Stat 2","minimum2") end
    if s.stat2 and menu("moreRules","Stats +",s.stat3) then
      local index=nextRule(s)
      for i=3,index-1 do
        local k=suffix(i)
        local name=ruleName[s["stat"..k]]
        local op=s["op"..k] or ">="
        local n=s["minimum"..k] or 1
        lines[#lines+1]={label=name.." "..op..n,value="Remove",action=function() m.setFilter("stat"..k,nil) end}
        lines[#lines+1]={label="Comparison",value=op,action=function()
          s["op"..k]=({[">="]=">",[">"]="=",["="]="<=",["<="]="<",["<"]=">="})[op]
          changed()
        end}
        for _,delta in ipairs({-5,-1,1,5}) do
          lines[#lines+1]={label=string.format("%s %+d",name,delta),action=function()
            s["minimum"..k]=math.max(0,n+delta) changed()
          end}
        end
      end
      lines[#lines+1]={label="Add a stat"}
      for _,pair in ipairs(rules) do
        local _,used=nextRule(s,pair[1])
        if not used then option("stat"..index,pair[1],pair[2]) end
      end
    end
    if menu("effect","Effect",s.effect) then
      option("effect",nil,"Any effect")
      option("effect",0,"Use")
      option("effect",1,"Equip")
      option("effect",2,"Chance on hit")
    end
  end
  m.tabs[#m.tabs+1]={label="Reset",action=function()
    for k in pairs(s) do s[k]=nil end
    changed()
  end}
  local function column(key,label,width)
    local c={label=label,width=width}
    if key then
      c.action=function()
        local high=key=="chance" or key=="armor" or key=="dps" or key=="speed"
        s.desc=(s.sort==key and not s.desc) or (s.sort~=key and high)
        s.sort=key
        changed()
      end
      if s.sort==key then c.label=label..(s.desc and " -" or " +")
      elseif gear and not s.sort and key==(s.stat and "amount" or "itemLevel") then c.label=label.." -" end
    end
    return c
  end
  if gear then
    m.columns={column("name","Item",3.95),column("class","Slot",1.25),
      column("reqLevel","Req.",.84),column("itemLevel","iLvl",.84),column("quality","Quality",1.32),
      column(s.stat and "amount" or nil,"Stat",1.16),column(nil,"Effect",1.03),column("source","How to get",2.45),column("chance","Chance",1.2)}
    local key=metric(s)
    if key then m.columns[10]=column(key,ruleName[key],1.25) end
    if key=="dps" and D and D.speed then m.columns[11]=column("speed","Speed",1.25) end
  else
    m.columns={column("name","Item",3.6),column("class","Type",1.65),
      column("reqLevel","Req.",.85),column("itemLevel","iLvl",.85),
      column("quality","Quality",1.45),column(nil,"Source",1.35)}
  end
end

local Skin=N.Skin
local dark,picked,gold={.073,.067,.065},{.24,.19,.12},Skin.C.wkGold
local function place(f,p,x,y,w,h)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
  f:SetSize(w,h)
  f:Show()
end
local function input(p,page,key,value,hint,x,y,w,change,decimal)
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
      if user==false or rawget(box,"mute") then return end
      local text=box:GetText()
      if rawget(box,"decimal") then
        if not text:match("^%d*%.?%d*$") then
          box.mute=true box:SetText(box.previous or "") box.mute=nil
          return
        end
        box.previous=text
      end
      box.change(text)
    end)
    for _,event in ipairs({"OnArrowPressed","OnEscapePressed","OnEnterPressed"}) do
      local _,callback=Skin.call(page.edit,"GetScript",event)
      if callback then e:SetScript(event,callback) end
    end
    if key~="query" and key~="words" and key~="draft" then
      Skin.call(e,"SetNumeric",true)
      Skin.call(e,"SetMaxLetters",key:find("minimum") and 4 or 2)
    end
  end
  e.change=change
  if key:find("minimum") then
    e.decimal=decimal
    Skin.call(e,"SetNumeric",not decimal)
  end
  place(e,p,x,y,w,24)
  local text=tostring(value or "")
  -- A redraw during "2." or "2.0" must not move the cursor back to "2".
  if decimal and e.HasFocus and e:HasFocus() and tonumber(e:GetText())==value then text=e:GetText() end
  e.previous=text
  if e:GetText()~=text then e.mute=true e:SetText(text) e.mute=nil end
  if text=="" then place(e.placeholder,e,5,0,w-5,24) else e.placeholder:Hide() end
end

local function preview(ctx,m,wide)
  local s=ctx.state
  if s.menu then return end
  if not wide and not s.preview then
    m.detail,m.detailWidth=nil,nil
    if m.rows[1] then m.rows[1].selected=nil end
    return
  end
  local row=m.rows[1]
  if s.preview then
    for _,p in ipairs(m.rows) do if p.record.item==s.preview then row=p break end end
  end
  if not row then return end
  local r=row.record
  row.selected=true
  local lines={{label="Open item",value=WI.QUALITY[r.quality],action=row.preview}}
  local rolls=D and D.rolls[r.item]
  local rolled=rolls and rolls[s.roll or s.suffix]
  if not wide then lines[2]={label="Close preview",action=function() m.setFilter("preview",nil) end} end
  lines[#lines+1]={label=r.slot or "Equipment",value=r.subtype}
  lines[#lines+1]={label="Item level",value=r.itemLevel}
  if r.reqLevel and r.reqLevel>0 then lines[#lines+1]={label="Requires level",value=r.reqLevel} end
  if rolled then lines[#lines+1]={label=D.suffixes[s.roll or s.suffix],value="Selected"} end
  local numbers=N.WikiData.cp("itemNumbers",r.item)
  if numbers and numbers.armor then lines[#lines+1]={label="Armor",value=numbers.armor} end
  if numbers and numbers.dps then lines[#lines+1]={label="DPS",value=shown("dps",numbers.dps)} end
  local seconds=speed(r.item)
  if seconds then lines[#lines+1]={label="Speed",value=shown("speed",seconds).." s"} end
  local fixed=D and D.fixed[r.item]
  for _,pair in ipairs(stats) do
    local v=fixed and fixed[pair[1]]
    if rolled and rolled[pair[1]] then v=(v or 0)+rolled[pair[1]] end
    if v then lines[#lines+1]={label=pair[2],value=v} end
  end
  local fx={}
  effectText(r.item,nil,fx)
  for _,text in ipairs(fx) do lines[#lines+1]={label=text,tip={text}} end
  if Items.against then Items.against(lines,r.item,rolled) end
  if rolls then
    local list={}
    for key,values in pairs(rolls) do
      local ok,v=amount(r.item,s,key)
      list[#list+1]={key=key,ok=ok and 1 or 0,v=v or 0}
    end
    table.sort(list,function(a,b)
      if a.ok~=b.ok then return a.ok>b.ok end
      if a.v~=b.v then return a.v>b.v end
      return a.key<b.key
    end)
    lines[#lines+1]={label="Variable stats",value=#list.." suffixes"}
    for _,option in ipairs(list) do
      local key=option.key
      local info={}
      for _,pair in ipairs(stats) do
        local v=rolls[key][pair[1]]
        if v then info[#info+1]=pair[2].." +"..v end
      end
      lines[#lines+1]={label=D.suffixes[key],tip=info,
        value=rolled==rolls[key] and "Selected" or option.ok==0 and "Outside filter" or info[1],
        action=function()
          if s.roll==key then s.roll=nil else s.roll=key end
          s.preview=r.item
          ctx.refresh()
        end}
    end
  end
  lines[#lines+1]={label="How to get",value=#r.sources}
  for _,way in ipairs(r.sources) do
    local kind=way.holder
    local action
    if kind=="object" or kind=="zone" then
      local id=way.zone and N.WikiPlaceData.idOf(way.zone)
      if id then action={kind="place",id=id} end
    elseif kind and way.id then action={kind=kind,id=way.id} end
    lines[#lines+1]={label=way.name or way.kind,value=way.zoneName or way.kind,action=action}
  end
  m.detail={title=r.name,icon=row.icon,lines=lines}
  m.detailWidth=wide and .23 or .29
end

local icons={Cloth="INV_Chest_Cloth_21",Leather="INV_Chest_Leather_09",Mail="INV_Chest_Chain_05",Plate="INV_Chest_Plate01",
  Shield="INV_Shield_04",Axe="INV_Axe_09",Sword="INV_Sword_04",Mace="INV_Mace_01",Dagger="INV_Weapon_ShortBlade_05",
  ["Fist Weapon"]="INV_Gauntlets_04",Polearm="INV_Spear_07",Staff="INV_Staff_13",Bow="INV_Weapon_Bow_08",
  Gun="INV_Weapon_Rifle_01",Crossbow="INV_Weapon_Crossbow_04",Wand="INV_Wand_07",Thrown="INV_ThrowingKnife_04",
  Quest="INV_Misc_Note_01",Vendor="INV_Misc_Coin_01",Crafted="Trade_BlackSmithing",Chest="INV_Box_01",
  ["Dungeon boss"]="INV_Misc_Bone_HumanSkull_01",["Raid boss"]="INV_Misc_Head_Dragon_01",["World drop"]="INV_Misc_Map_01"}
-- One click or drag picks the nearest endpoint. Only preview counts while
-- dragging. Rebuild and re-sort the result list once, on release.
local function levelRange(p,x,y,w,m,ctx)
  local bar=rawget(p,"levelRange")
  if not bar then
    bar=CreateFrame("Button",nil,p)
    p.levelRange=bar
    bar.track=Skin.rect(bar,picked)
    bar.fill=Skin.rect(bar,gold,"ARTWORK")
    bar.a=Skin.rect(bar,gold,"OVERLAY")
    bar.b=Skin.rect(bar,gold,"OVERLAY")
    bar.low=Skin.text(bar,"line")
    bar.high=Skin.text(bar,"line")
    bar.heading=Skin.text(bar,"line")
    for _,label in ipairs({bar.low,bar.high,bar.heading}) do
      Skin.ink(label,gold)
      Skin.call(label,"SetJustifyH","CENTER")
    end
    bar:SetScript("OnHide",function() bar:SetScript("OnUpdate",nil) bar.drag=nil end)
  end
  local s=ctx.state
  local function clamp(n) return math.max(1,math.min(60,n)) end
  local lo,hi=clamp(s.lo or 1),clamp(s.hi or 60)
  local span=w-60
  place(bar,p,x,y,w,38)
  place(bar.heading,bar,0,0,w,17)
  place(bar.low,bar,0,17,23,20)
  place(bar.high,bar,w-23,17,23,20)
  place(bar.track,bar,30,25,span,4)
  local function draw(count)
    local a,b=(lo-1)*span/59,(hi-1)*span/59
    place(bar.a,bar,26+a,20,8,14)
    place(bar.b,bar,26+b,20,8,14)
    place(bar.fill,bar,30+a,25,math.max(1,b-a),4)
    bar.low:SetText(tostring(lo))
    bar.high:SetText(tostring(hi))
    bar.heading:SetText(count and ("Level   "..count.." pieces") or "Level")
  end
  local function position()
    local cursor=rawget(_G,"GetCursorPosition")
    if not cursor then return end
    local _,left=Skin.call(bar,"GetLeft")
    local _,scale=Skin.call(bar,"GetEffectiveScale")
    if left and scale and scale>0 then return clamp(1+math.floor((cursor()/scale-left-30)*59/span+.5)) end
  end
  local function move()
    local v=position()
    if not v or v==bar.last then return end
    bar.last=v
    if bar.drag=="low" then lo=math.min(v,hi) else hi=math.max(v,lo) end
    local levels=bar.levels
    draw(levels[hi]-(levels[lo-1] or 0))
  end
  local function stop()
    if not bar.drag then return end
    move()
    bar:SetScript("OnUpdate",nil)
    bar.drag,bar.last,bar.levels=nil,nil,nil
    s.lo,s.hi=lo>1 and lo or nil,hi<60 and hi or nil
    s.menu,s.preview,s.roll,s.scroll=nil,nil,nil,0
    ctx.refresh()
  end
  bar:SetScript("OnMouseDown",function(_,key)
    if key~="LeftButton" then return end
    local v=position()
    if not v then return end
    bar.levels=m.levelCounts()
    bar.drag=(math.abs(v-lo)<math.abs(v-hi) or v<lo) and "low" or "high"
    bar.last=nil
    move()
    bar:SetScript("OnUpdate",function()
      local down=rawget(_G,"IsMouseButtonDown")
      if down and not down("LeftButton") then stop() else move() end
    end)
  end)
  bar:SetScript("OnMouseUp",stop)
  draw()
end
local function toolbar(p,w,page,m,ctx,gear)
  if rawget(p,"levelRange") then p.levelRange:Hide() end
  p.pool=rawget(p,"pool") or {}
  local s,n=ctx.state,0
  local function button(label,x,y,width,h,action,active,icon,tip,ink)
    n=n+1
    local b=p.pool[n]
    if not b then
      b=CreateFrame("Button",nil,p)
      p.pool[n]=b
      b.bg=Skin.rect(b,dark)
      b.bg:SetAllPoints(b)
      Skin.rect(b,gold,"HIGHLIGHT",0,.12):SetAllPoints(b)
      b.line=Skin.rect(b,gold,"OVERLAY")
      b.pic=b:CreateTexture(nil,"ARTWORK")
      b.caption=Skin.text(b,"line")
      Skin.call(b.caption,"SetJustifyH","CENTER")
      b:SetScript("OnClick",function() Skin.tipHide() if rawget(b,"action") then page.activate(b.action) end end)
      b:SetScript("OnEnter",function() if rawget(b,"tip") then Skin.tipShow(b,{b.tip}) end end)
      b:SetScript("OnLeave",function() Skin.tipHide() end)
    end
    b.action,b.tip=action,tip
    place(b,p,x,y,width,h)
    Skin.fill(b.bg,active and picked or dark)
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
  local wide=w>=1110
  local tabs={}
  for _,t in ipairs(m.tabs) do tabs[t.label]=t end
  local function tab(name,x,y,width,label)
    local t=tabs[name]
    if t then button(label or name,x,y,width,24,t.action,t.active,nil,label and name) end
  end
  local x=0
  if gear then
    preview(ctx,m,wide)
    local compact=m.detail and not wide
    m.columns[1].width=compact and 3.95 or 4.45
    m.columns[2].width=compact and 1.59 or 1.25
    m.columns[5].width=compact and 1.65 or 1.32
    button(nil,0,2,34,32,nil,false,"Interface\\Icons\\INV_Chest_Plate04")
    button("Gear finder    /    Armor & Weapons",34,2,208,32,nil,false,nil,nil,gold)
    x=250
  end
  tab("All items",x,6,96)
  tab("Gear finder",x+98,6,106)
  local y=36
  local extra=0
  if gear then
    button((m.total or 0).." pieces      "..(m.rolls or 0).." variable stats      "..(D and #D.suffixes or 0).." suffixes",x+210,6,w-x-210,24,nil,false,nil,nil,gold)
    local stride=w/#m.iconBar
    for i,v in ipairs(m.iconBar) do
      local count=m.slotCounts and m.slotCounts[v.tip] or 0
      button(wide and v.tip or nil,(i-1)*stride,y,stride-2,wide and 61 or 32,v.action,v.active,v.icon,v.tip.." ("..(count or 0)..")",count==0 and {.46,.43,.4} or nil)
      if wide then
        local b=p.pool[n]
        b.countText=rawget(b,"countText") or Skin.text(b,"line")
        b.caption:SetHeight(16)
        place(b.countText,b,0,44,stride-2,15)
        Skin.call(b.countText,"SetJustifyH","CENTER")
        Skin.ink(b.countText,{.68,.61,.5})
        b.countText:SetText(tostring(count or 0))
      end
    end
    y=y+(wide and 65 or 36)
    local expanded=s.expanded
    if expanded==nil then expanded=wide end
    if expanded then
      local function group(col,title,key,values)
        local step=w/8
        local left=(col-1)*step
        button(title,left,y,step-3,19,nil,false,nil,nil,gold)
        for i,v in ipairs(values) do
          local value,label=v,v
          if type(v)=="table" then value,label=v[1],v[2] end
          local art=icons[label]
          button(label,left,y+i*19,step-3,18,function() m.toggle(key,value) end,
            s[key]~=nil and matches(s[key],value),art and "Interface\\Icons\\"..art,label,
            key=="quality" and {Skin.qualityColour(value)} or nil)
        end
      end
      group(1,"Armor","subtype",{"Cloth","Leather","Mail","Plate","Shield"})
      group(2,"Weapon","subtype",{"Axe","Mace","Sword","Dagger","Fist Weapon","Staff","Polearm"})
      group(3,"","subtype",{"Bow","Gun","Crossbow","Wand","Thrown"})
      group(4,"Quality","quality",{{0,"Poor"},{1,"Common"},{2,"Uncommon"},{3,"Rare"},{4,"Epic"},{5,"Legendary"},{6,"Artifact"}})
      group(5,"How to get","source",{"Quest","Dungeon boss","Dungeon trash","Raid boss","Raid trash"})
      group(6,"","source",{"Vendor","World drop","Chest","Crafted"})
      if m.levelCounts and not s.draft then levelRange(p,w*4/8,y+115,w*2/8-4,m,ctx) end
      group(7,"Effects","effect",{{1,"Equip"},{0,"Use"},{2,"Chance on hit"}})
      input(p,page,"words",s.words,"Effect words",w*6/8,y+80,w/8-4,function(t) m.setFilter("words",t) end)
      local left,step=w*7/8,w/8-4
      local more=tabs["Stats +"]
      button(more and ("Stats ("..(nextRule(s)-1)..")  +") or "Stats - match all",left,y,step,19,
        more and more.action,s.menu=="moreRules",nil,more and "Add or edit more stats. Match all.",gold)
      for i,key in ipairs({"stat","stat2"}) do
        local title=i==1 and "Stat" or "Stat 2"
        if tabs[title] then
          local label="Choose a stat"
          local field=i==1 and "minimum" or "minimum2"
          label=ruleName[s[key]] or label
          local split=step<150
          local top=y+20+(i-1)*(split and 52 or 28)
          tab(title,left,top,step-(s[key] and not split and 72 or 0),label)
          if s[key] then
            local op=i==1 and "op" or "op2"
            local nextOp={[">="]=">",[">"]="=",["="]="<=",["<="]="<",["<"]=">="}
            if split then top=top+24 end
            button(s[op] or ">=",left+step-71,top,34,24,function()
              m.setFilter(op,nextOp[s[op] or ">="])
            end,true,nil,"Change comparison")
            input(p,page,field,s[field],"1",left+step-35,top,35,function(t) m.setFilter(field,tonumber(t)) end,
              s[key]=="speed" or s[key]=="dps")
          elseif rawget(p,field) then p[field]:Hide() end
        elseif rawget(p,"minimum2") then p.minimum2:Hide() end
      end
      tab("Suffix",left,y+(step<150 and 127 or 83),step,s.suffix and D.suffixes[s.suffix] or "Any suffix")
      y=y+156
    else
      for _,field in ipairs({"words","minimum","minimum2"}) do if rawget(p,field) then p[field]:Hide() end end
    end
    button(expanded and "- Filters" or "+ Filters",0,y,82,24,function() s.expanded=not expanded s.menu=nil ctx.refresh() end,true)
    tab("Reset",86,y,64)
    button("Edit query",154,y,78,24,m.editQuery,s.draft~=nil)
    local cursor,limit=236,s.draft and w or w-360
    local wrapped=false
    local function chip(key,label)
      if not label then return end
      local wanted=math.max(52,14+#label*6)
      if cursor+wanted>limit and not wrapped then
        cursor,limit,wrapped=0,w,true
      end
      if cursor>=limit then return end
      local width=math.min(limit-cursor,wanted)
      if width>=41 then
        button(label,cursor,wrapped and y+27 or y,width-2,24,key and function() m.setFilter(key,nil) end,
          key~=nil,nil,key and "Remove "..label or m.subtitle,gold)
      end
      cursor=cursor+width
    end
    chip(nil,#m.rows.." pieces")
    chip("slot",choiceText(s.slot))
    chip("subtype",choiceText(s.subtype))
    chip("quality",choiceText(s.quality,WI.QUALITY))
    chip("source",choiceText(s.source))
    chip("zone",choiceText(s.zone))
    if s.bind then chip("bind",s.bind==1 and "Bind on pickup" or "Bind on equip") end
    if s.ilo then chip("ilo","iLvl >="..s.ilo) end
    if s.ihi then chip("ihi","iLvl <="..s.ihi) end
    chip("effect",choiceText(s.effect,effects))
    if s.words and s.words~="" then chip("words",s.words) end
    chip("suffix",D and D.suffixes[s.suffix])
    local function statChip(key,op,value)
      for _,pair in ipairs(rules) do
        if pair[1]==s[key] then
          local name=not wide and s.stat2 and pair[3] and #pair[3]<=4 and pair[3]:upper() or pair[2]
          chip(key,name..(op or ">=")..(value or 1))
          return
        end
      end
    end
    statChip("stat",s.op,s.minimum)
    for i=2,nextRule(s)-1 do
      local k=suffix(i)
      statChip("stat"..k,s["op"..k],s["minimum"..k])
    end
    extra=wrapped and 27 or 0
    if s.draft then
      y=y+27+extra
      local width=w-153
      input(p,page,"draft",s.draft,"slot:head type:cloth int>=10 sta>=8",0,y,width,function(t) s.draft=t end)
      local function cancel() s.draft,s.problem=nil,nil ctx.refresh() end
      local function apply() m.applyQuery(p.draft:GetText()) end
      p.draft:SetScript("OnEnterPressed",apply)
      p.draft:SetScript("OnEscapePressed",cancel)
      button("Apply",width+5,y,70,24,apply,true)
      button("Cancel",width+78,y,72,24,cancel)
      if s.problem then
        y=y+26
        button(s.problem,0,y,w,24,nil,false,nil,s.problem,gold)
      end
      for _,k in ipairs({"query","lo","hi"}) do if rawget(p,k) then p[k]:Hide() end end
      for i=n+1,#p.pool do p.pool[i]:Hide() end
      return y+28
    elseif rawget(p,"draft") then p.draft:Hide() end
    x=w-355
  else
    x=0
  end
  local width=gear and 208 or w-602
  input(p,page,"query",s.query,"Item name or ID",x,y,width,m.filter.change)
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
  local raw=gear and job.catalog.items or section.rows
  if not raw or #raw==0 then m.empty=section.empty or m.empty return m end
  local s=ctx.state
  local catalogue=records(raw,gear)
  if gear then
    m.levelCounts=function()
      local levels={}
      results(catalogue,s,nil,levels)
      for i=1,60 do levels[i]=(levels[i] or 0)+(levels[i-1] or 0) end
      return levels
    end
  end
  m.rows,m.slotCounts=results(catalogue,s,ctx.refresh)
  m.total,m.rolls=#catalogue,catalogue.rolls
  m.empty="No matching items. Try Reset."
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
  if s.bind then add(s.bind==1 and "Bind on pickup" or "Bind on equip") end
  m.subtitle=table.concat(summary,"  /  ")
  return m
end
N.Redesign.register("Items",Items.build)
