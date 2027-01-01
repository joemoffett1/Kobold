-- The picker, result columns and typed queries share one stat vocabulary.
local N=KoboldsCandleNS
local D=N.CompendiumItemsData
local G={groups={},rules={},stats={},byId={},byToken={},name={}}
N.CompendiumGearStats=G

local function group(label,options)
  local family={label=label,options=options}
  G.groups[#G.groups+1]=family
  for _,pair in ipairs(options) do
    local id,name,token,short=unpack(pair)
    pair.short=short or name
    pair.group=#G.groups
    pair.search=(name.." "..token.." "..pair.short.." "..label):lower():gsub("%-"," ")
    G.name[id],G.byId[id],G.byToken[token]=name,pair,pair
    G.rules[#G.rules+1]=pair
    -- Other item surfaces use these for additive bonuses, never total armor,
    -- speed or DPS. Bonus armor is already included in the total armor figure.
    if type(id)=="number" then G.stats[#G.stats+1]=pair end
  end
end
group("Attributes",{
  {7,"Stamina","sta","Sta"},{5,"Intellect","int","Int"},{4,"Strength","str","Str"},
  {3,"Agility","agi","Agi"},{6,"Spirit","spi","Spi"},{0,"Mana","mana"},{1,"Health","health"},
})
group("Spell",{
  {45,"Spell power","sp","SP"},{41,"Healing","healing"},{42,"Spell damage","spell-dmg","Spell dmg"},
  {47,"Spell penetration","spell-pen","Spell pen"},{119,"Fire penetration","fire-pen","Fire pen"},
  {121,"Frost penetration","frost-pen","Frost pen"},{43,"Mana per 5 sec","mp5","MP5"},
})
group("School damage",{
  {85,"Fire damage","fire-dmg","Fire dmg"},{87,"Frost damage","frost-dmg","Frost dmg"},
  {88,"Shadow damage","shadow-dmg","Shadow dmg"},{89,"Arcane damage","arcane-dmg","Arcane dmg"},
  {86,"Nature damage","nature-dmg","Nature dmg"},{84,"Holy damage","holy-dmg","Holy dmg"},
})
group("Melee and ranged",{
  {38,"Attack power","ap","AP"},{39,"Ranged attack power","rap","RAP"},
  {32,"Crit","crit"},{31,"Hit","hit"},{36,"Haste","haste"},{37,"Expertise","expertise"},
  {83,"Weapon damage","weapon-dmg","Weapon dmg"},
})
group("Defense",{
  {12,"Defense","defense"},{13,"Dodge","dodge"},{14,"Parry","parry"},{15,"Block","block"},
  {48,"Block value","block-value"},{46,"Health per 5 sec","hp5","HP5"},{50,"Bonus armor","bonus-armor"},
})
group("Resistance",{
  {51,"Fire resistance","fire-res","Fire res"},{52,"Frost resistance","frost-res","Frost res"},
  {54,"Shadow resistance","shadow-res","Shadow res"},{56,"Arcane resistance","arcane-res","Arcane res"},
  {55,"Nature resistance","nature-res","Nature res"},{53,"Holy resistance","holy-res","Holy res"},
  {124,"All resistances","all-res","All res"},
})
group("Attack power vs.",{
  {131,"AP vs beasts","ap-vs-beasts"},{125,"AP vs humanoids","ap-vs-humanoids"},
  {128,"AP vs undead","ap-vs-undead"},{127,"AP vs demons","ap-vs-demons"},
  {126,"AP vs elementals","ap-vs-elementals"},{129,"AP vs dragonkin","ap-vs-dragonkin"},
  {132,"AP vs mechanicals","ap-vs-mechanicals"},{130,"AP vs giants","ap-vs-giants"},
})
group("Spell damage vs.",{
  {136,"Spell damage vs undead","spell-vs-undead","SP vs undead"},
  {134,"Spell damage vs elementals","spell-vs-elementals","SP vs elementals"},
  {133,"Spell damage vs humanoids","spell-vs-humanoids","SP vs humanoids"},
  {135,"Spell damage vs demons","spell-vs-demons","SP vs demons"},
  {137,"Spell damage vs dragonkin","spell-vs-dragonkin","SP vs dragonkin"},
  {139,"Spell damage vs beasts","spell-vs-beasts","SP vs beasts"},
})
group("Weapon skill",{
  {96,"Daggers","daggers"},{103,"Swords","swords"},{93,"Axes","axes"},{100,"Maces","maces"},
  {98,"Fist weapons","fist-weapons"},{92,"2H swords","2h-swords"},{90,"2H axes","2h-axes"},
  {91,"2H maces","2h-maces"},{101,"Polearms","polearms"},{94,"Bows","bows"},
})
-- ITEM_MOD_*_SHORT, client GlobalStrings 58926/58928/58930/58936.
group("Professions",{
  {112,"Herbalism","herbalism"},{113,"Mining","mining"},{114,"Skinning","skinning"},{117,"Fishing","fishing"},
})
group("Item values",{
  {"armor","Armor","armor"},{"dps","DPS","dps"},D and D.speed and {"speed","Speed","speed"} or nil,
})

local percent={hitPct=31,critPct=32,hastePct=36,dodgePct=13,parryPct=14,blockPct=15}
G.percent=percent
group("Contribution",{
  {"hitPct","Hit chance %","hit-pct","Hit %"},{"critPct","Critical strike %","crit-pct","Crit %"},
  {"hastePct","Haste %","haste-pct"},{"dodgePct","Dodge %","dodge-pct"},
  {"parryPct","Parry %","parry-pct"},{"blockPct","Block %","block-pct"},
})
for _,code in pairs(percent) do
  local pair=G.byId[code]
  pair[2]=pair[2].." rating"
  pair.short=pair[2]
  pair.search=pair.search.." rating"
  G.byToken[pair[3].."-rating"]=pair
  G.name[code]=pair[2]
end
G.panel={{4,3,7,5,6},{"hitPct","critPct","hastePct",42,41},{12,"dodgePct","parryPct","blockPct","armor"},
  {89,85,87,86,88},{56,51,52,55,54}}

local function amount(fixed,roll,key)
  return (fixed and fixed[key] or 0)+(roll and roll[key] or 0)
end
function G.value(id,stat,roll)
  if not D then return end
  if stat=="speed" then return D.speed[id] end
  if stat=="armor" or stat=="dps" then
    local numbers=N.WikiData.cp("itemNumbers",id)
    return numbers and numbers[stat]
  end
  local fixed=D.fixed[id]
  local code=percent[stat]
  local v=amount(fixed,roll,code or stat)
  if code then
    local scale=D.perPoint and D.perPoint[code]
    if not scale then return end
    v=math.floor(v/scale*100+.5)/100
  elseif stat==41 or stat==42 then v=v+amount(fixed,roll,45)
  elseif type(stat)=="number" and stat>=51 and stat<=56 then v=v+amount(fixed,roll,124) end
  if v~=0 then return v end
end
local aliases={stam=7,stamina=7,strength=4,intellect=5,spirit=6,agility=3,spellpower=45,
  ["spell-power"]=45,["spell-damage"]=42,["attack-power"]=38,["ranged-attack-power"]=39,
  ["critical-strike"]=32,["mana-regen"]=43,["health-regen"]=46}
for name,id in pairs(aliases) do
  local pair=G.byId[id]
  G.byToken[name]=pair
  pair.search=pair.search.." "..name:gsub("%-"," ")
end
-- Exact query tokens win even when a family earlier in the menu contains
-- the same letters. Enter after 'sp' must choose Spell power, not Spirit.
function G.search(needle)
  local exact=G.byToken[needle:gsub("%s+","-")]
  local list={exact}
  for _,pair in ipairs(G.rules) do
    if pair~=exact then
      local keep=true
      for part in needle:gmatch("%S+") do
        if not pair.search:find(part,1,true) then keep=false break end
      end
      if keep then list[#list+1]=pair end
    end
  end
  return list
end
-- Count an item once per attainable stat even when several suffixes
-- provide it. Build along with the source catalogue, never on a menu click.
function G.collect(counts,seen,id)
  if not D then return end
  local function add(code)
    if seen[code]~=id then
      counts[code]=(counts[code] or 0)+1
      seen[code]=id
    end
  end
  local function collect(amounts)
    if not amounts then return end
    for code,n in pairs(amounts) do
      if n~=0 then
        add(code)
        if code==45 then add(41) add(42) end
        if code==124 then for stat=51,56 do add(stat) end end
        if D.perPoint and D.perPoint[code] then
          for key,raw in pairs(percent) do if raw==code then add(key) end end
        end
      end
    end
  end
  collect(D.fixed[id])
  if D.rolls[id] then for _,roll in pairs(D.rolls[id]) do collect(roll) end end
end
function G.coverage(rows)
  if not rows.coverage then
    local seen={}
    rows.coverage={}
    for _,p in ipairs(rows) do G.collect(rows.coverage,seen,p.record.item) end
  end
  for _,pair in ipairs(G.stats) do
    if not rows.coverage[pair[1]] then rows.coverage[pair[1]]=0 end
  end
  return rows.coverage
end

G.operators={{">=","At least"},{">","More than"},{"=","Exactly"},{"<=","At most"},{"<","Less than"}}
local tests={
  [">="]=function(v,n) return v>=n end, [">"]=function(v,n) return v>n end,
  ["="]=function(v,n) return v==n end, ["<="]=function(v,n) return v<=n end,
  ["<"]=function(v,n) return v<n end,
}
-- Lua's default tostring can turn 0.00001 into 1e-05. The query editor
-- deliberately accepts ordinary decimals only, so always write them back.
function G.number(n)
  if n==math.floor(n) then return tostring(n) end
  return (string.format("%.7f",n):gsub("0+$",""))
end
function G.read(id,op,text)
  if not G.byId[id] or not tests[op] then return end
  text=tostring(text or ""):match("^%s*(.-)%s*$")
  local decimal=percent[id] or id=="speed" or id=="dps"
  if text:match("^%d+$") or type(id)=="number" and text:match("^%-%d+$") or
      decimal and text:match("^%d*%.%d+$") then
    local n=tonumber(text)
    if n and math.abs(n)<=999999 and #text<=9 and tonumber(G.number(n))==n then return n end
  end
end
local function suffix(i) return i==1 and "" or tostring(i) end
G.suffix=suffix
function G.find(s,id)
  local i=1
  while s["stat"..suffix(i)] do
    if s["stat"..suffix(i)]==id then return i,true end
    i=i+1
  end
  return i,false
end
function G.remove(s,i)
  repeat
    local a,b=suffix(i),suffix(i+1)
    s["stat"..a],s["op"..a],s["minimum"..a]=s["stat"..b],s["op"..b],s["minimum"..b]
    i=i+1
  until not s["stat"..a]
end
function G.set(s,id,op,n)
  local k=suffix(G.find(s,id))
  s["stat"..k],s["op"..k],s["minimum"..k]=id,op,n
end
function G.active(s)
  local list={}
  for i=1,G.find(s)-1 do
    local k=suffix(i)
    local id,op,value=s["stat"..k],s["op"..k] or ">=",s["minimum"..k] or 1
    list[i]={id=id,op=op,value=value,test=tests[op],pair=G.byId[id],field="stat"..k}
  end
  return list
end
function G.better(a,b)
  for i=1,#a do
    if a[i]~=b[i] then return a[i]>b[i] end
  end
  return false
end
-- Evaluate the whole question on each attainable suffix. A missing value
-- must never satisfy '<', '<=' or '= 0'. Tied rolls prefer a stable suffix.
function G.match(id,active,wanted,allowed)
  if #active==0 and not wanted and not allowed then return true end
  if not D then return false end
  local rolls=D.rolls[id]
  if wanted and not (rolls and rolls[wanted]) then return false end
  if allowed and (not rolls or wanted and not allowed[wanted]) then return false end
  if #active==0 then
    if wanted or not allowed then return true,nil,wanted end
    local first
    for key in pairs(rolls) do
      if allowed[key] and (not first or key<first) then first=key end
    end
    return first~=nil,nil,first
  end
  local best,chosen
  local function test(roll,key)
    local values
    for i,rule in ipairs(active) do
      local stat=rule.id
      local v=G.value(id,stat,roll)
      if not v or v==0 or not rule.test(v,rule.value) then return end
      values=values or {}
      values[i]=v
    end
    if not best or G.better(values,best) or (key<chosen and not G.better(best,values)) then
      best,chosen=values,key
    end
  end
  if wanted then test(rolls[wanted],wanted)
  elseif rolls then
    for k,roll in pairs(rolls) do if not allowed or allowed[k] then test(roll,k) end end
  else test() end
  return best~=nil,best,chosen
end
