-- Class 7 ability previews. Values from Forever trait tree 1082 (talent.jsonl),
-- spell_text references and their spell_effect rows. Only model an amount when
-- the displayed unit and its spell are known. Lightning Bolt, Healing Wave and
-- Flame Shock have dedicated Studio simulations in CompendiumBonuses.
local NS=KoboldsCandleNS
local function set(...)
  local result={}
  for _,id in ipairs({...}) do result[id]=true end
  return result
end
local totem=set(2484,5675,5730,6363,6375,6495,8075,8143,8154,8166,8170,8177,
  8181,8184,8190,8227,8512,8835,10595,15107,17354,437009)
local natureCast=set(421,1064,2645,8004)
local heal=set(1064,8004,1239242)
local fire=set(6363,8190,408341)
local direct=set(421,8042,8056,408341)
local notes={
  [131]="Lets the target breathe underwater.",
  [546]="Walking on water ends when the target takes damage.",
  [556]="Returns you to your current hearth location.",
  [6196]="Outdoors only. Move your viewpoint to a distant location.",
  [6495]="Switch between your vision and the totem using its buff.",
  [8143]="Removes Fear, Charm and Sleep from nearby party members.",
  [8166]="Attempts to remove a poison every 5 seconds.",
  [8170]="Attempts to remove a disease every 5 seconds.",
  [8177]="Redirects a single harmful spell every 10 s. Excludes area spells.",
  [8227]="Main-hand fire damage per landed swing. Windfury Totem takes priority.",
  [8512]="Main-hand hits have a 20% chance to trigger one extra attack.",
  [437009]="Move active totems to your location.",
  [8042]="Interrupts casting and locks that school. Causes high threat.",
  [8056]="Slows movement by 50% in addition to Frost damage.",
  [1239242]="Chain Heal cast directly on this target heals for 50% more.",
}
for _,id in ipairs({66842,66843,66844}) do
  notes[id]="Deploy up to four preset totems. Costs depend on the chosen spells."
end

-- For totems and enchants the parent's base points are often health or a
-- duration, not the amount dealt. Follow each rank's own tooltip child.
local effects={
  [324]={"Nature damage per orb","sp"},[408341]={"Fire damage per target","sp"},
  [6363]={"Fire damage per bolt","sp"},[8190]={"Fire damage per pulse","sp"},
  [6375]={"Healing per pulse","heal"},[5675]={"Mana per pulse"},[17354]={"Mana per pulse"},
  [8154]={"Physical damage blocked"},[15107]={"Ranged damage blocked"},
  [8075]={"Strength"},[8835]={"Agility"},[10595]={"Nature resistance"},
  [8181]={"Frost resistance"},[8184]={"Fire resistance"},
  [8017]={"Melee attack power"},[8232]={"Attack power per proc"},
  [8024]={"Fire damage per hit","sp"},
  [8033]={"Frost damage per proc","sp",2},
}
local function round(v) return math.floor(v+.5) end
local function quantity(z,kind,a,b,extra,pct,integer)
  local function show(lo,hi) return lo==hi and tostring(lo) or lo.."–"..hi end
  local factor=1+(pct or 0)/100
  integer=integer or round
  local x,y=integer((a+extra)*factor),integer((b+extra)*factor)
  z.kind,z.base,z.total,z.numeric=kind,show(a,b),show(x,y),true
  if z.notes and z.notes[#z.notes] and z.notes[#z.notes]:find("^No supported amount") then table.remove(z.notes) end
  z.delta=(show(x-a,y-b):gsub("^(%d)","+%1"))
  if x==a and y==b then z.delta="0" end
  z.summary=kind.." · "..z.total
  z.coeff=""
end
local function linked(base,spec,z,input,m,r)
  local index=spec[3] or 1
  local id=(r.description or ""):match("%$(%d+)"..(base==8024 and "m" or "s")..index)
  local child=id and NS.CompendiumSpellData.get(tonumber(id))
  local e=child and child.effects[index]
  if not e or not e.base_points then return end
  local level=input.level or child.spell_level or 1
  local growth=math.max(0,math.min(level,child.max_level or level)-(child.spell_level or level))
  local amount=math.abs(e.base_points+growth*(e.points_per_level or 0))
  local spread=(e.variance or 0)*math.abs(e.base_points)/2
  local coeff=spec[2] and e.sp_coefficient or 0
  local power=spec[2] and input[spec[2]] or 0
  local pct=(m.childPct or 0)+(spec[2]=="sp" and m.amountPct or 0)
  if spec[2]=="sp" and m.damagePct then pct=(100+pct)*(1+m.damagePct/100)-100 end
  local low,high=round(amount-spread),round(amount+spread)
  local remainder=0
  if base==8024 then
    -- sim/shaman/weapon_imbues.go: each rank uses its own proc and attack.
    -- Keep the tooltip bounds when no weapon speed was supplied.
    if input.speed then
      local swing=amount*input.speed/100
      low,high=round(swing),round(swing)
      remainder=swing-low
    else low,high=round(amount/77-1),round(amount/25) end
    local bonusID=r.description:match("%(%$(%d+)m1")
    local bonus=bonusID and NS.CompendiumSpellData.get(tonumber(bonusID))
    if not bonus then return end
    coeff=bonus.effects[1].sp_coefficient or 0
  end
  local extra=power*coeff*(1+(m.powerPct or 0)/100)
  -- Keep fractional power through both talents. For Fire Nova, truncating
  -- the final bounds matches the level 60, 255 SP in-game reading (Rank 5).
  -- Other child effects retain their own nearest-integer previews.
  quantity(z,spec[1],low,high,extra+remainder,pct,base==408341 and math.floor or nil)
  if coeff~=0 then z.coeff=(round(coeff*1000)/10).."%" end
  if e.period_ms and e.period_ms>0 then z.summary=z.summary.." every "..(e.period_ms/1000).." s" end
end

local function adjust(base,z,input,m,r)
  local self=r.effects and r.effects[1]
  if base==8227 or base==8512 then
    -- SpellDescriptionVariables 860/861 default to 1. Their overrides
    -- require legacy 29192/29193 which are absent in trait tree 1082.
    -- sim/core/buffs/drivers.go prices Flametongue at proc points × speed / 100.
    local wind=base==8512
    local id=(r.description or ""):match(wind and "%$(%d+)m2" or "%$(%d+)m1")
    local child=id and NS.CompendiumSpellData.get(tonumber(id))
    local proc=child and child.effects[wind and 2 or 1]
    if not proc then return end
    if wind then
      quantity(z,"Bonus AP",proc.base_points,proc.base_points,0)
      z.summary=child.proc_chance.."% chance of one extra attack with +"..z.total.." AP."
    elseif input.speed then
      local hit=round(proc.base_points*input.speed/100)
      quantity(z,"Fire per hit",hit,hit,0)
      z.notes[#z.notes+1]=proc.base_points.." × "..input.speed.." s / 100 per main-hand hit."
    else
      quantity(z,"Fire per hit",round(proc.base_points/77-1),round(proc.base_points/25),0)
    end
  elseif effects[base] then
    linked(base,effects[base],z,input,m,r)
    if base==17354 and z.duration then z.duration=z.duration-1 end
    if base==8190 then z.summary=z.summary.." every 2 s" end
    if base==408341 then z.summary=z.summary.." · 10 yd radius" end
  elseif base==2484 then
    -- 3600, spell_effect_radius.radius_2
    quantity(z,"Slow radius (yd)",10,10,0,m.childPct)
    z.summary=z.summary.." · 50% slow"
  elseif base==2645 then
    quantity(z,"Movement speed (%)",40,40,0)
  elseif base==20608 then
    quantity(z,"Health and mana (%)",20,20,m.restored or 0)
  elseif base==36936 then
    quantity(z,"Mana refunded (%)",25,25,0)
  elseif base==2008 and self then
    quantity(z,"Health restored",self.base_points,self.base_points,0)
    if self.misc_value then z.summary=z.summary.." · "..self.misc_value.." mana" end
  elseif base==5730 and self then
    local level=input.level or r.spell_level or 1
    local growth=math.max(0,math.min(level,r.max_level or level)-(r.spell_level or level))
    local hp=round(self.base_points+growth*(self.points_per_level or 0))
    quantity(z,"Totem health",hp,hp,0,m.childPct)
  elseif base==370 or base==526 or base==2870 then
    local n=self and self.base_points or 1
    quantity(z,base==370 and "Magic effects purged" or base==526 and "Poisons cured" or "Diseases cured",n,n,0)
  elseif notes[base] and not direct[base] and base~=1239242 then
    z.summary=notes[base]
  end
end

NS.CompendiumRules[7]=function(base)
  if base==403 or base==8050 or base==331 then return end
  local t,m,o={},{},{}
  local rule={talents=t,modifiers=m,other=o,inputs={},adjust=function(z,i,mods,r) adjust(base,z,i,mods,r) end}
  local spec=effects[base]
  if spec and spec[2] then rule.inputs[1]=spec[2] end
  if base==8227 or base==8024 then rule.inputs[#rule.inputs+1]="speed" end
  -- Distinct percent modifiers multiply, including the two Fire Nova talents.
  -- Keep the engine's percentage units, with no intermediate rounding.
  local function stack(mod,key,value)
    local prior=mod[key] or 0
    if key=="costPct" or key=="childPct" or key=="amountPct" then
      mod[key]=prior+value+prior*value/100
    else
      mod[key]=prior+value
    end
  end
  local function talent(id,label,icon,effect,key,values,apply)
    t[#t+1]={id=id,label=label,icon=icon,max=#values,effect=effect,apply=function(mod,n)
      stack(mod,key,values[n] or 0)
      if apply then apply(mod,n) end
    end}
  end
  local function toggle(id,label,icon,effect,apply)
    m[#m+1]={id=id,label=label,icon=icon,max=1,effect=effect,apply=function(mod,n)
      if n>0 then apply(mod) end
    end}
  end
  local function note(name,icon,text)
    o[#o+1]={label=name,icon=icon,effect=text}
  end
  if notes[base] then note("Effect",136048,notes[base]) end
  if base==8042 or base==8056 or base==421 then
    talent("convection","Convection",136116,"-2% mana per point","costPct",{-2,-4,-6,-8,-10})
    if base~=8056 then talent("concussion","Concussion",136026,"+1% damage per point","amountPct",{1,2,3,4,5}) end
    if base~=421 then
      talent("reverberation","Reverberation",135850,"-0.2 s cooldown per point","cooldownSec",{-.2,-.4,-.6,-.8,-1})
    end
  end
  if base==8042 or base==8056 or base==324 then
    talent("focus","Shamanistic Focus",136027,"-45% mana","costPct",{-45})
  end
  if base==421 or base==408341 then
    talent("reach","Elemental Reach",136099,"+3 yd range per point","rangeYd",{3,6})
  end
  if base==421 then
    talent("alacrity","Elemental Alacrity",135990,"Up to -0.5 s cast","castSec",{-.17,-.33,-.5})
    toggle("mastery","Lightning Mastery",136111,"Removes cooldown",function(a) a.cooldownPct=-100 end)
    note("Lightning Overload",136050,"Up to 30% chance of another bolt for half damage. Excluded from totals.")
    talent("thunder","Call of Thunder",136014,"-50% mana, +5% crit","costPct",{-50})
  end
  if base==421 or base==1064 then
    toggle("coherence","Coherence",136048,"One extra jump, less falloff",function(a)
      a.chainFactor=base==421 and .8 or .65
      a.extraTargets=1
    end)
    note("Chain jumps",136048,base==421 and "Each jump normally retains 70% damage." or "Each jump normally retains 50% healing.")
  end
  if base==421 or base==8042 then
    toggle("storm","Stormstrike",132314,"+20% Nature damage",function(a) stack(a,"amountPct",20) end)
  end
  if direct[base] then toggle("clear","Clearcasting",136170,"Next damage spell is free",function(a) a.free=true end) end
  if heal[base] then
    -- Trait 16178's cast-time mask includes Chain Heal and Healing Wave only.
    local caption=base==1064 and "+2% heal, -0.1 s per point" or "+2% healing per point"
    talent("purification","Purification",135865,caption,"amountPct",{2,4,6,8,10},
      function(a,n) if base==1064 then stack(a,"castSec",-n/10) end end)
    talent("tidal","Tidal Focus",135859,"-2% mana per point","costPct",{-2,-4,-6,-8,-10})
    note("Tidal Mastery",136107,"Up to 5% more chance to critically heal. Preview shows normal healing.")
    if base==1064 then
      toggle("riptide","Riptide",252995,"+50% on Riptide target",function(a) stack(a,"amountPct",50) end)
    end
  end
  if base==2645 then
    talent("wolf","Improved Ghost Wolf",136095,"-1 or -3 s cast, indoors","castSec",{-1,-3})
  elseif base==324 then
    talent("shield","Improved Lightning Shield",136051,"+5% per orb per point","childPct",{5,10,15})
    note("Charges",136051,"Three orbs. Preview shows one discharge.")
  elseif base==20608 then
    talent("reincarnation","Improved Reincarnation",136080,"-10 min, +10% restored per point","cooldownSec",{-600,-1200},
      function(a,n) a.restored=10*n end)
  end
  if natureCast[base] then
    toggle("swift","Nature's Swiftness",136076,"Instant Nature spell",function(a) a.instant=true end)
  end
  if totem[base] then
    talent("totemic","Totemic Focus",136057,"-5% mana per point","costPct",{-5,-10,-15,-20,-25})
  end
  if fire[base] then
    talent("flame","Call of Flame",135817,"+5% damage per point","childPct",{5,10,15})
    if base==408341 then
      talent("trial","Trial by Fire",135824,"+10%, -2 s cooldown per point","childPct",{10,20},
        function(a,n) a.cooldownSec=(a.cooldownSec or 0)-2*n end)
    elseif base==8190 then talent("trial","Trial by Fire",135824,"+10 s duration per point","durationSec",{10,20}) end
  end
  if base==5675 or base==6375 then
    talent("restorative","Restorative Totems",136053,"Up to +25% mana or +50% healing","childPct",
      base==5675 and {5,10,15,20,25} or {10,20,30,40,50})
  elseif base==8154 or base==15107 then
    talent("guardian","Guardian Totems",136098,"+10% protection per point","childPct",{10,20})
  elseif base==8177 then
    talent("guardian","Guardian Totems",136098,"-1 s cooldown per point","cooldownSec",{-1,-2})
  elseif base==5730 then
    talent("grasp","Earth's Grasp",136097,"+25% health per point","childPct",{25,50})
  elseif base==2484 then
    talent("grasp","Earth's Grasp",136097,"+10% slow radius per point","childPct",{10,20})
    note("Earthbound",136100,"Adds an initial root to Earthbind Totem.")
  elseif base==8232 or base==8017 or base==8033 then
    local wind=base==8232
    talent("weapons","Elemental Weapons",135814,wind and "Up to +40% proc AP" or base==8017 and "Up to +20% attack power" or "Up to +15% damage",
      "childPct",wind and {13,27,40} or base==8017 and {7,13,20} or {5,10,15})
    if wind then note("Windfury",135725,"20% chance of two extra attacks. Preview shows bonus attack power.") end
  elseif base==8024 then
    talent("weapons","Elemental Weapons",135814,"Up to +15% damage","childPct",{5,10,15})
    note("Weapon speed",135814,"Enter main-hand swing time in seconds. Slower weapons hit harder.")
  end
  return rule
end
