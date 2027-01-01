-- The Studio cards use the same build 71542 rank records as the other spells.
-- Client APIs can already include player bonuses. Keep those off the simulator.
local NS=KoboldsCandleNS
local B={}
NS.CompendiumBonuses=B

local families={
  [403]={talents={"concussion","convection","alacrity","reach","thunder","maelrank"},
    modifiers={"storm","mastery","swift","clear","mael"},
    other={"overload","focus","fury","eye","crit","intellect","water"}},
  [8050]={talents={"flame","convection","reverberation","focus"},
    modifiers={"clear"},other={"focus","fury","crit","intellect","water"}},
  [331]={talents={"purification","wave","way","tidal"},
    modifiers={"swift"},other={"tide","armor","heal","crit","intellect","water"}},
}

-- Label, texture, values by investment, suffix, suggested points
local choices={
  swift={"Nature’s Swiftness",136076,{1},"Instant next Nature spell",0},
  concussion={"Concussion",136026,{1,2,3,4,5},"% damage",5},
  convection={"Convection",136116,{-2,-4,-6,-8,-10},"% mana",3},
  alacrity={"Elemental Alacrity",135990,{-.17,-.33,-.5}," sec cast",0},
  reach={"Elemental Reach",136099,{3,6}," yd range",0},
  thunder={"Call of Thunder",136014,{-50},"% mana, +5% crit",0},
  maelrank={"Maelstrom Weapon",237584,{3,6,9,12,15},"% per stack",0},
  flame={"Call of Flame",135817,{5,10,15},"% damage",0},
  reverberation={"Reverberation",135850,{-.2,-.4,-.6,-.8,-1}," sec cooldown",0},
  focus={"Shamanistic Focus",136027,{-45},"% mana",0},
  purification={"Purification",135865,{2,4,6,8,10},"% healing",3},
  wave={"Improved Healing Wave",136052,{-.1,-.2,-.3,-.4,-.5}," sec cast",5},
  way={"Healing Way",136044,{8,17,25},"% healing",0},
  tidal={"Tidal Focus",135859,{-2,-4,-6,-8,-10},"% mana",0},
  storm={"Stormstrike",132314,{20},"% on the same target within 12 sec",0},
  mastery={"Lightning Mastery",136111,{-.5}," sec cast for 15 sec",0},
  clear={"Clearcasting",136170,{-100},"% mana after Elemental Focus triggers",0},
  mael={"Maelstrom Weapon",237584,{1,2,3,4,5}," stacks",0},
  furyOrc={"Blood Fury",135726,{10},"% spell power for 15 sec",0},
  rageTroll={"Berserking",135727,{10},"% casting speed",0},
  beast={"Beast Slaying",134357,{5},"% damage against beasts",0},
  hunter={"Big Game Hunter",135614,{5},"% damage against beasts",0},
  wind={"Wind Blessed",463565,{2},"% casting speed",0},
  elemental={"Elemental Insight",4630367,{5},"% damage against elementals",0},
}
-- Keep a racial toggle in sync with the other spells on this class visit.
local racial={furyOrc=20572,rageTroll=20554,beast=20557,hunter=1259721,wind=1259710,elemental=1259707}
local info={
  crit={label="Thundering Strikes",icon=132325,effect="Up to 5 percentage points more chance to critically hit."},
  intellect={label="Mental Quickness",icon=136090,effect="Up to 30% of Intellect becomes bonus damage and healing. Include it in spell or healing power only once."},
  fury={label="Elemental Fury",icon=135830,effect="Up to twice the bonus portion of a critical hit. Normal hits stay the same."},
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
  local mana,seconds,yards=r.costs[1].cost,r.cast_ms/1000,r.range_max
  local initial,tick=r.effects[1],r.effects[2]
  local level=sim.level or r.base_level
  if (r.max_level or 0)>0 then level=math.min(level,r.max_level) end
  local growth=math.max(0,level-r.base_level)
  local function points(effect) return effect.base_points+growth*(effect.points_per_level or 0) end
  local base,ratio=points(initial),initial.sp_coefficient
  -- Each distinct percentage aura multiplies separately. Maelstrom is
  -- one stacked aura (408505), with damage per stack from trait 408498.
  local function scale(k) return 1+e(k)/100 end
  local power=sim.power*scale("furyOrc")
  local delta=power*ratio
  local factor=scale("concussion")*scale("purification")*scale("way")*scale("flame")
    *scale("storm")*scale("hunter")*scale("beast")*scale("elemental")*(1+e("mael")*e("maelrank")/100)
  local stacks=1-e("mael")/5
  local cost=scale("tidal")*scale("convection")*scale("focus")*scale("thunder")*scale("clear")*stacks
  local time=seconds+e("wave")+e("alacrity")+e("mastery")-.1*e("purification",true)
  time=time*stacks/scale("rageTroll")/scale("wind")
  local out={baseMana=mana,baseCast=seconds,baseYards=yards,
    mana=round(mana*cost),
    cast=e("swift")~=0 and 0 or math.max(0,fmt(time)),yards=yards+e("reach"),
    coeff=fmt(100*ratio).."%",gain=fmt(delta),duration=0,cooldown=0}
  local a,b,c,d,sep
  if tick then
    out.duration=r.duration_ms/1000+3*e("flame",true)
    out.cooldown=fmt(math.max(r.cooldown_ms,r.category_cooldown_ms)/1000+e("reverberation"))
    local ticks=out.duration*1000/tick.period_ms
    local burn=tick.sp_coefficient*power
    out.coeff=out.coeff.." + "..fmt(100*tick.sp_coefficient).."%×"..ticks
    out.gain=fmt(delta+ticks*burn)
    a,b,sep=round(base),round(points(tick)*r.duration_ms/tick.period_ms)," + "
    c,d=round((base+delta)*factor),round((points(tick)+burn)*ticks*factor)
  else
    local spread=round(initial.base_points*initial.variance/2)
    a,b,sep=round(base-spread),round(base+spread),"–"
    c,d=round((base-spread+delta)*factor),round((base+spread+delta)*factor)
  end
  out.base,out.total=a..sep..b,c..sep..d
  out.delta=signed(c-a)
  if tick then out.delta=signed(c+d-a-b)
  elseif d-b~=c-a then out.delta=out.delta..".."..signed(d-b) end
  return out
end

function B.build(id,state,race)
  local r=NS.CompendiumSpellData.get(id)
  local key=r and r.base_id
  local family=families[key]
  if not family then return end
  local powerField=key==331 and "calcInput_heal" or "previewPower"
  local sim={family=key,level=tonumber(state.level),power=clamp(state[powerField] or 100,9999),
    enabled=state.previewBonuses~=false,talents={},modifiers={},other={}}
  local keyName=key==331 and "heal" or "sp"
  sim.inputs={[keyName]=sim.power}
  function sim.setPower(n)
    sim.power=clamp(n,9999)
    sim.inputs[keyName]=sim.power
    state[powerField]=sim.power
  end
  function sim.setInput(k,n)
    if k==keyName then sim.setPower(n) end
  end
  function sim.setEnabled(on)
    sim.enabled=not not on
    state.previewBonuses=sim.enabled
  end
  local active={}
  local function add(list,k)
    local def=choices[k]
    local values=def[3]
    local field=racial[k] and ("preview_race_"..race.."_racial"..racial[k]) or "preview_"..k
    local t={id=k,label=def[1],icon=def[2],max=#values}
    local function update(n)
      t.points=clamp(n,#values)
      local v=values[math.max(1,t.points)]
      t.effect=signed(v)..def[4]
      if k=="swift" then t.effect=def[4]
      elseif k=="mael" then
        t.effect="Choose the talent rank under Talents. Activating a stack starts at rank 1 if untrained."
      elseif k=="purification" then t.effect="+"..v.."% heal, -"..(v/20).."s"
      elseif k=="flame" then t.effect=t.effect.." · +"..(v*.6).." sec" end
      if list==sim.talents and t.points==0 and #values>1 and k~="maelrank" and k~="purification" then
        t.effect=t.effect.." at 1 point"
      end
    end
    update(state[field] or def[5])
    function t.set(n)
      update(n)
      state[field]=t.points
      if k=="maelrank" and t.points==0 then active.mael.set(0)
      elseif k=="mael" and t.points>0 and active.maelrank.points==0 then active.maelrank.set(1) end
    end
    if k=="mael" then
      function t.describe()
        local n=t.points
        if n==0 then return "-20% mana and cast time per stack" end
        return "-"..(20*n).."% mana and cast, +"..(3*active.maelrank.points*n).."% damage"
      end
      if t.points>0 and active.maelrank.points==0 then active.maelrank.set(1) end
    end
    list[#list+1]=t
    active[k]=t
  end
  for _,k in ipairs(family.talents) do add(sim.talents,k) end
  if race==2 then add(sim.modifiers,"furyOrc")
  elseif race==8 then
    if key~=8050 then add(sim.modifiers,"rageTroll") end
    if key~=331 then add(sim.modifiers,"beast") end
  elseif race==3 and key~=331 then add(sim.modifiers,"hunter")
  elseif race==96 then
    if key~=8050 then add(sim.modifiers,"wind") end
    if key~=331 then add(sim.modifiers,"elemental") end
  end
  for _,k in ipairs(family.modifiers) do add(sim.modifiers,k) end
  for _,k in ipairs(family.other) do sim.other[#sim.other+1]=info[k] end
  function sim.reset()
    for _,t in pairs(active) do t.set(0) end
  end
  local function effect(k,points)
    local t=active[k]
    return sim.enabled and t and (points and t.points or choices[k][3][t.points]) or 0
  end
  function sim.estimate(rankId)
    local rank=NS.CompendiumSpellData.get(rankId)
    if rank and rank.base_id==key then return estimate(rank,sim,effect) end
  end
  return sim
end
