-- Normal hit previews, matching prototype/review/casts.js (build 71346).
-- Keep the underlying spell card live. Client APIs can already include
-- character bonuses so applying preview talents on top would double count.
local B={}
KoboldsCandleNS.CompendiumBonuses=B

-- kobold-db/out/rows/{spell,spell_cost,spell_detail,spell_effect}.jsonl
-- Rank ID -> first ID, mana, cast seconds, points, variance, coefficient,
-- optional points per 3s tick. Includes starter Healing Wave (331).
local ranks={
  [403]={403,15,1.5,16,.1428571,.429},
  [529]={403,30,2,30,.1428571,.571},
  [548]={403,45,2.5,52,.1632653,.714},
  [915]={403,60,2.5,73,.1348315,.714},
  [943]={403,85,2.5,109,.1343284,.714},
  [6041]={403,110,2.5,148,.1202186,.714},
  [10391]={403,135,2.5,194,.1161826,.714},
  [10392]={403,160,2.5,240,.1137124,.714},
  [15207]={403,190,2.5,295,.1141304,.714},
  [15208]={403,220,2.5,353,.1083521,.714},
  [8050]={8050,55,0,25,0,.214,7},
  [8052]={8050,95,0,51,0,.214,12},
  [8053]={8050,160,0,95,0,.214,24},
  [10447]={8050,250,0,164,0,.214,42},
  [10448]={8050,345,0,245,0,.214,64},
  [29228]={8050,410,0,292,0,.214,80},
  [331]={331,25,1.5,39,.2564103,.429},
  [332]={331,45,2,71,.1971831,.571},
  [547]={331,80,2.5,131,.1830986,.714},
  [913]={331,155,3,256,.1643836,.857},
  [939]={331,200,3,342,.1568628,.857},
  [959]={331,265,3,484,.148532,.857},
  [8005]={331,340,3,685,.1430364,.857},
  [10395]={331,440,3,972,.1373626,.857},
  [10396]={331,560,3,1344,.1325137,.857},
  [25357]={331,620,3,1615,.1325648,.857},
}
local families={
  [403]={yards=30,talents={"concussion","convection","alacrity","reach"},
    modifiers={"storm","mastery","swift","clear","mael"},
    other={"overload","thunder","focus","fury","eye","crit","intellect","water"}},
  [8050]={yards=20,talents={"flame","convection","reverberation","focus"},
    modifiers={"clear"},other={"focus","fury","crit","intellect","water"}},
  [331]={yards=40,talents={"purification","wave","way","tidal"},
    modifiers={"swift"},other={"tide","armor","heal","crit","intellect","water"}},
}

-- Label, texture, values by investment, suffix, suggested points
local choices={
  swift={"Nature’s Swiftness",136076,{1},"Instant next Nature spell",0},
  concussion={"Concussion",136026,{1,2,3,4,5},"% damage",5},
  convection={"Convection",136116,{-2,-4,-6,-8,-10},"% mana",3},
  alacrity={"Elemental Alacrity",135990,{-.17,-.33,-.5}," sec cast",0},
  reach={"Elemental Reach",136099,{3,6}," yd range",0},
  flame={"Call of Flame",135817,{5,10,15},"% damage",0},
  reverberation={"Reverberation",135850,{-.2,-.4,-.6,-.8,-1}," sec cooldown",0},
  focus={"Shamanistic Focus",136027,{-45},"% mana",0},
  purification={"Purification",135865,{2,4,6,8,10},"% healing",3},
  wave={"Improved Healing Wave",136052,{-.1,-.2,-.3,-.4,-.5}," sec cast",5},
  way={"Healing Way",136044,{8,17,25},"% healing",0},
  tidal={"Tidal Focus",135859,{-1,-2,-3,-4,-5},"% mana",0},
  storm={"Stormstrike",132314,{20},"% on the same target within 12 sec",0},
  mastery={"Lightning Mastery",136111,{-.5}," sec cast for 15 sec",0},
  clear={"Clearcasting",136170,{-100},"% mana after Elemental Focus triggers",0},
  mael={"Maelstrom Weapon",237584,{1,2,3,4,5}," stacks",0},
  furyOrc={"Blood Fury",135726,{10},"% spell power for 15 sec",0},
  rageTroll={"Berserking",135727,{10},"% casting speed",0},
  beast={"Beast Slaying",134357,{5},"% damage against beasts",0},
  hunter={"Big Game Hunter",135614,{5},"% damage against beasts",0},
}
local info={
  crit={label="Thundering Strikes",icon=132325,effect="Up to 5 percentage points more chance to critically hit."},
  intellect={label="Mental Quickness",icon=136090,effect="Up to 30% of Intellect becomes bonus damage and healing. Include it in the spell power field only once."},
  fury={label="Elemental Fury",icon=135830,effect="Up to twice the bonus portion of a critical hit. Normal hits stay the same."},
  thunder={label="Call of Thunder",icon=136014,effect="5 percentage points more critical chance. The listed mana reduction has no value in this build."},
  overload={label="Lightning Overload",icon=136050,effect="Up to a 30% chance of another bolt at half damage, for no extra mana."},
  focus={label="Elemental Focus",icon=136170,effect="A damaging elemental cast has a 10% chance to make your next damage spell free. Try Clearcasting under Modifiers."},
  eye={label="Eye of the Storm",icon=136032,effect="Up to 70% chance to avoid cast delays when you take damage."},
  tide={label="Tidal Mastery",icon=136107,effect="Up to 5 percentage points more chance of a critical heal."},
  armor={label="Ancestral Healing",icon=136109,effect="Critical heals can increase the target’s armor by up to 25%."},
  heal={label="Healing Focus",icon=136043,effect="Up to 70% chance to avoid healing delays when you take damage."},
  water={label="Water Shield",icon=132315,effect="While active, a spell critical can restore mana by consuming a globe."},
}
function B.suggested(key) return choices[key] and choices[key][5] or 0 end
local function round(n) return math.floor(n+.5) end
local function clamp(n,max)
  return math.max(0,math.min(max,round(tonumber(n) or 0)))
end
local function fmt(n) return round(n*100)/100 end
local function signed(n) return n>0 and ("+"..n) or tostring(n) end

local function estimate(r,sim,e)
  local mana,seconds,base,v,ratio,tick=r[2],r[3],r[4],r[5],r[6],r[7]
  local delta=sim.power*(1+e("furyOrc")/100)*ratio
  local factor=(1+(e("concussion")+e("purification")+e("way")+e("flame"))/100)
    *(1+e("storm")/100)*(1+(e("hunter")+e("beast"))/100)
  local stacks=1-e("mael")/5
  local free=e("clear")~=0
  local discount=e("tidal")+e("convection")+e("focus")
  local time=(seconds+e("wave")+e("alacrity")+e("mastery"))*stacks/(1+e("rageTroll")/100)
  local yards=families[r[1]].yards
  local out={baseMana=mana,baseCast=seconds,baseYards=yards,
    mana=free and 0 or round(mana*(1+discount/100)*stacks),
    cast=e("swift")~=0 and 0 or math.max(0,fmt(time)),yards=yards+e("reach"),
    coeff=fmt(100*ratio).."%",gain=fmt(delta),duration=0,cooldown=0}
  local a,b,c,d,sep
  if tick then
    out.duration=12+e("flame")*.6
    out.cooldown=fmt(6+e("reverberation"))
    local ticks=out.duration/3
    out.coeff=out.coeff.." + 10%×"..ticks
    out.gain=fmt(delta+ticks*.1*sim.power)
    a,b,sep=base,tick*4," + "
    c,d=round((base+delta)*factor),round((tick+.1*sim.power)*ticks*factor)
  else
    local spread=round(base*v/2)
    a,b,sep=base-spread,base+spread,"–"
    c,d=round((a+delta)*factor),round((b+delta)*factor)
  end
  out.base,out.total=a..sep..b,c..sep..d
  out.delta=signed(c-a)
  if tick then out.delta=signed(c+d-a-b)
  elseif d-b~=c-a then out.delta=out.delta..".."..signed(d-b) end
  return out
end

function B.build(id,state,race)
  local r=ranks[tonumber(id)]
  if not r then return end
  local key=r[1]
  local family=families[key]
  local powerField=key==331 and "calcInput_heal" or "previewPower"
  local sim={family=key,power=clamp(state[powerField] or 100,9999),
    enabled=state.previewBonuses~=false,talents={},modifiers={},other={}}
  function sim.setPower(n)
    sim.power=clamp(n,9999)
    state[powerField]=sim.power
  end
  function sim.setEnabled(on)
    sim.enabled=not not on
    state.previewBonuses=sim.enabled
  end
  local active={}
  local function add(list,k)
    local def=choices[k]
    local values=def[3]
    local field="preview_"..k
    local t={id=k,label=def[1],icon=def[2],max=#values}
    local function update(n)
      t.points=clamp(n,#values)
      local v=values[math.max(1,t.points)]
      t.effect=signed(v)..def[4]
      if k=="swift" then t.effect=def[4]
      elseif k=="mael" then t.effect="-20% mana and cast time per stack. Extra damage unknown."
      elseif k=="flame" then t.effect=t.effect.." · +"..(v*.6).." sec" end
      if list==sim.talents and t.points==0 then t.effect=t.effect.." at 1 point" end
    end
    update(state[field] or def[5])
    function t.set(n)
      update(n)
      state[field]=t.points
    end
    list[#list+1]=t
    active[k]=t
  end
  for _,k in ipairs(family.talents) do add(sim.talents,k) end
  if race==2 then add(sim.modifiers,"furyOrc")
  elseif race==8 then
    if key~=8050 then add(sim.modifiers,"rageTroll") end
    if key~=331 then add(sim.modifiers,"beast") end
  elseif race==3 and key~=331 then add(sim.modifiers,"hunter") end
  for _,k in ipairs(family.modifiers) do add(sim.modifiers,k) end
  for _,k in ipairs(family.other) do sim.other[#sim.other+1]=info[k] end
  function sim.reset()
    for _,t in pairs(active) do t.set(0) end
  end
  local function effect(k)
    local t=active[k]
    return sim.enabled and t and choices[k][3][t.points] or 0
  end
  function sim.estimate(rankId)
    local rank=ranks[tonumber(rankId)]
    if rank and rank[1]==key then return estimate(rank,sim,effect) end
  end
  return sim
end
