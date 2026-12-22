-- Forever Mage. Talent ranks use kobold-db/out/rows/talent.jsonl, trait tree
-- 1112, including non-linear values. Targets follow spell_effect.class_mask
-- intersected with spell_detail.family_mask. Conditional auras use the spell
-- IDs noted below. Counts are supplied by the user, never inferred procs.
local NS=KoboldsCandleNS
local floor=math.floor
local function set(...)
  local t={}
  for _,id in ipairs({...}) do t[id]=true end
  return t
end
local fire=set(133,2120,2136,2948,12505,13018,401502)
local frost=set(10,116,120,122,400640,401502)
local arcane=set(5143,1449,1239696,1326080)
local geometry=set(118,475,604,1008,1459,2139,5143,23028,28270,1239696,1326080)
local channeling=set(10,116,120,122,168,6143,7302,11426,13031,400640,401502)
local gems={[759]=5405,[3552]=10052,[10053]=10057,[10054]=10058}
local function add(m,k,value) m[k]=(m[k] or 0)+value end
local function effect(rank,i)
  for _,e in ipairs(rank.effects or {}) do
    if e.index==i then return e end
  end
end
local function value(rank,i)
  local e=effect(rank,i)
  return e and e.base_points or 0
end
local function stat(z,kind,base,total,summary)
  local diff=total-base
  z.base,z.total,z.kind,z.numeric=tostring(base),tostring(total),kind,true
  z.delta=diff>0 and "+"..diff or tostring(diff)
  z.summary=summary
end
local function adjust(base,z,input,m,r)
  -- Frigid Power (1326891) lasts a minute even after the barrier breaks.
  -- Both it and Ice Barrier (11426, 13031+) have aura 108 damage modifiers.
  -- The local Forever sim applies these independently (sim/mage/ice_barrier.go,
  -- sim/core/spell_mod.go applyDirectDamageDonePercent). Keep full precision
  -- until the engine rounds the final hit. Never count Frigid Power twice.
  if m.barrier or m.frigid then
    local opts={}
    for k,v in pairs(m) do opts[k]=v end
    local factor=1.15*(m.barrier and 1.05 or 1)
    opts.damagePct=((m.damagePct or 0)+100)*factor-100
    m=opts
    if base~=10 then
      for k,v in pairs(NS.CompendiumEngine.estimate(r,input,m)) do z[k]=v end
    end
  end
  -- Blizzard links each rank's damage via "${$1279976m1*$d*...}" in
  -- spell_text. Build a temporary periodic trigger, leaving the DB intact.
  if base==10 then
    local trigger=tonumber((r.description or ""):match("%$(%d+)m1"))
    if trigger and NS.CompendiumSpellData.get(trigger) then
      local copy={}
      for k,v in pairs(r) do copy[k]=v end
      copy.effects={{effect=6,aura=23,trigger_spell=trigger,period_ms=1000,index=0}}
      for k,v in pairs(NS.CompendiumEngine.estimate(copy,input,m)) do z[k]=v end
    end
  elseif base==2120 then
    -- Each rank names a different four-tick ground spell in its description.
    local child=tonumber((r.description or ""):match("%$(%d+)m1%*4"))
    local burn=NS.CompendiumSpellData.get(child)
    if burn and burn.name==r.name and r.duration_ms==8000 then
      local copy={}
      for k,v in pairs(r) do copy[k]=v end
      copy.effects={effect(r,0),{effect=6,aura=23,trigger_spell=child,period_ms=2000,index=2}}
      for k,v in pairs(NS.CompendiumEngine.estimate(copy,input,m)) do z[k]=v end
      z.summary=z.summary.." per enemy · hit + 4 ticks"
    else
      z.summary=z.summary.." · initial hit only"
    end
  elseif base==1326080 then
    local boost=(input.maxMana or 0)*value(r,1)/100
    if boost>0 then
      local opts={}
      for k,v in pairs(m) do opts[k]=v end
      add(opts,"amountFlat",boost)
      for k,v in pairs(NS.CompendiumEngine.estimate(r,input,opts)) do z[k]=v end
    end
  elseif base==587 or base==5504 then
    local e=effect(r,0)
    if e and e.effect==24 then
      local level=input.level or r.base_level
      local cap=(r.max_level or 0)>0 and math.min(level,r.max_level) or level
      local n=floor(e.base_points+math.max(0,cap-r.base_level)*e.points_per_level)
      stat(z,"Quantity",n,n,"Conjures "..n.." "..(base==587 and "food" or "water").." · Item "..e.item)
    end
  elseif base==475 then
    stat(z,"Dispel",1,1,"Removes one Curse or Bane from a friendly target.")
  elseif base==604 or base==1008 then
    local damage,healing=value(r,0),value(r,1)
    stat(z,"Spell damage",damage,damage,"Incoming spell damage "..damage.." · Healing "..healing)
  elseif (r.name or ""):match("^Teleport:") or (r.name or ""):match("^Portal:") then
    z.kind,z.base,z.total="Destination",r.name:match(": (.+)$"),r.name:match(": (.+)$")
    z.summary=r.description or r.name
  elseif base==2139 and m.silence then
    z.summary="School lockout "..(z.duration or 10).." s · Silence "..m.silence.." s"
  elseif base==1953 then
    z.summary="Blink up to 20 yd forward and break stuns and immobilization."
  elseif base==1463 then
    local e=effect(r,0)
    if e and e.amplitude then
      local ratio=e.amplitude*(100-(m.shield or 0))/100
      stat(z,"Absorb",e.base_points,e.base_points,e.base_points.." physical damage · "..ratio.." mana per damage absorbed")
    end
  elseif base==6117 or base==168 or base==7302 then
    local initial=value(r,0)
    local factor=1+(m.armor or 0)/100
    local amount=floor(initial*factor+.5)
    local mage=base==6117
    local text=mage and ("+"..amount.." resist all · "..value(r,1).."% mana regeneration while casting")
      or ("+"..amount.." armor"..(base==7302 and " · +"..floor(value(r,2)*factor+.5).." Frost resistance" or ""))
    stat(z,mage and "Resistance" or "Armor",initial,amount,text)
  elseif base==6143 or base==13031 or base==11426 then
    -- Explicit SPFR expression in both spell_text descriptions. The
    -- generic absorb coefficient on their aura is zero.
    -- The Forever reference (sim/mage/ice_barrier.go) starts at the
    -- caster's level-capped whole absorb, not just the learned-rank value.
    local level=input.level or r.base_level
    if (r.max_level or 0)>0 then level=math.min(level,r.max_level) end
    local growth=math.max(0,level-r.base_level)*(effect(r,0).points_per_level or 0)
    local initial=floor(value(r,0)+growth)
    local amount=floor((initial+.1*(input.sp or 0))*(1+(m.warding or 0)/100)+.5)
    stat(z,"Absorb",initial,amount,"Absorbs "..amount..(base==6143 and " Frost damage" or " damage"))
    z.coeff="10%"
  elseif base==12051 then
    z.summary="Channel "..(z.duration or 8).." s · +"..value(r,0).."% mana regeneration"
  elseif gems[base] then
    local trigger=NS.CompendiumSpellData.get(gems[base])
    local e=trigger and effect(trigger,0)
    if e and e.effect==30 then
      local spread=floor(e.base_points*e.variance*.5+.5)
      local amount=(e.base_points-spread).."–"..(e.base_points+spread)
      z.base,z.total,z.kind,z.numeric=amount,amount,"Mana",true
      z.summary="Restores "..amount.." mana when the gem is used."
    end
  end
end

NS.CompendiumRules[8]=function(base,id,race,raw)
  local talents,modifiers,other,inputs={},{},{},{}
  local function rule(list,key,label,icon,max,description,k,v)
    local apply=type(k)=="function" and k or function(m,n)
      add(m,k,type(v)=="table" and v[n] or v*n)
    end
    list[#list+1]={id=key,label=label,icon=icon,max=max,effect=description,apply=apply}
  end
  local function note(label,icon,description)
    other[#other+1]={label=label,icon=icon,effect=description}
  end
  local damage=fire[base] or frost[base] or arcane[base]
  if base==116 then
    rule(talents,"frostbolt","Improved Frostbolt",135846,5,"-0.1 s per point","castSec",-.1)
  elseif base==133 or base==401502 or base==1326080 then
    rule(talents,"accelerant","Accelerant",135812,5,"-0.1 s per point","castSec",-.1)
  elseif base==2136 then
    rule(talents,"blast","Improved Fire Blast",135819,2,"-1 s · +8/15 yd",function(m,n)
      add(m,"cooldownSec",-n)
      add(m,"rangeYd",n==1 and 8 or 15)
    end)
  elseif base==122 then
    rule(talents,"nova","Improved Frost Nova",135840,2,"-2 s cooldown per point","cooldownSec",-2)
  elseif base==120 then
    rule(talents,"cone","Improved Cone of Cold",135852,3,"+12/23/35% damage","amountPct",{12,23,35})
    -- 11180 and its triggered aura 12579
    rule(modifiers,"winter","Winter's Chill",135836,5,"+20% damage and 7% spell power per stack",function(m,n,i)
      add(m,"amountFlat",n*.07*(i.sp or 0))
      add(m,"amountPct",n*20)
    end)
  elseif base==400640 then
    rule(modifiers,"frozen","Frozen target",135844,1,"Includes Fingers of Frost",function(m,n,i,r)
      -- Frozen multiplier applies to the whole hit.
      m.damagePct=((m.damagePct or 0)+100)*(1+value(r,1)/100)-100
    end)
  elseif base==12505 then
    rule(modifiers,"heating","Heating Up",135809,3,"-25% cast time per stack","castPct",-25) -- 400625
  elseif base==5143 then
    rule(modifiers,"barrage","Missile Barrage",236221,1,"Half the channel time and no mana cost",function(m)
      add(m,"durationPct",-50)
      add(m,"tickPct",-50)
      m.free=true
    end) -- 400589
  elseif base==10 then
    inputs={"sp"}
    note("Improved Blizzard",135857,"Chills enemies, reducing speed by 15%, 25% or 40%.")
  elseif base==1239696 then
    inputs={"intellect"}
    rule(modifiers,"blastStacks","Arcane Blast stacks",135735,4,"+100% mana and 12% Intellect as spell power",function(m,n,i,r)
      add(m,"costPct",100*n)
      add(m,"amountFlat",.12*n*(i.intellect or 0)*(effect(r,0).sp_coefficient or 0))
    end) -- 400573
    note("Intellect",135735,"Enter spell power before the stack bonus.")
  elseif base==2139 then
    rule(talents,"silence","Improved Counterspell",135856,2,"+2 s silence per point","silence",2)
  elseif base==6143 or base==13031 or base==11426 then
    inputs={"sp"}
    rule(talents,"ward","Frost Warding",135850,2,"+10% absorb per point","warding",10)
    if base==6143 then note("Frost Warding",135850,"Each point also grants a 10% chance to negate a Frost spell.") end
  elseif base==168 or base==7302 then
    rule(talents,"ward","Frost Warding",135850,2,"+15% armor and resistance","armor",15)
  elseif base==6117 then
    rule(talents,"shield","Arcane Shielding",136153,2,"+25% resistance per point","armor",25)
  elseif base==1463 then
    rule(talents,"shield","Arcane Shielding",136153,2,"-17/33% mana drained","shield",{17,33})
  elseif base==543 then
    note("Improved Fire Ward",135806,"10% chance per point to reflect a Fire spell.")
  end
  if base==1326080 then
    inputs={"maxMana"}
    note("Arcane Wrath",236222,"Adds a percentage of your maximum mana as spell damage.")
  end
  if geometry[base] then
    rule(talents,"geometry","Arcane Geometry",6035311,2,"+3 yd per point","rangeYd",3)
  end
  if channeling[base] then
    rule(talents,"channel","Frost Channeling",135860,3,"-5% mana per point","costPct",-5)
  end
  if base==116 or base==400640 or base==10 then
    rule(talents,"reach","Arctic Reach",136141,2,"+10% range per point","rangePct",10)
  elseif base==120 or base==122 then
    note("Arctic Reach",136141,"Increases radius by 10% per point, up to 20%.")
  end
  if fire[base] then
    if base~=13018 then
      rule(talents,"throw","Flame Throwing",135815,2,"+3 yd per point","rangeYd",3)
    end
    if base~=401502 then
      rule(talents,"firePower","Fire Power",135817,3,"+1% per Fire effect","firePower",1)
      rule(modifiers,"fireEffects","Active Fire effects",135817,4,"Fire Power counts up to four effects",function(m,n)
        add(m,"amountPct",(m.firePower or 0)*n)
      end)
    end
    rule(modifiers,"vulnerability","Fire Vulnerability",135827,5,"Improved Scorch · +3% per stack","amountPct",3) -- 22959
    note("Ignite",135818,"Critical hits can add a separate burn. Normal hits exclude it.")
  end
  if frost[base] then
    rule(modifiers,"barrier","Ice Barrier",135988,1,"Includes Frigid Power · 1.15 × 1.05","barrier",1)
    rule(modifiers,"frigid","Frigid Power",132097,1,"+15% after shield breaks. Included in Ice Barrier.","frigid",1)
    note("Shatter",135849,"Frozen targets grant up to 50% extra critical chance.")
  end
  if damage then
    rule(talents,"instability","Arcane Instability",136222,3,"+1% damage per point","amountPct",1)
    rule(modifiers,"power","Arcane Power",136048,1,"+30% damage and mana",function(m)
      add(m,"amountPct",30)
      add(m,"costPct",30)
    end)
    rule(modifiers,"clear","Clearcasting",136170,1,"No mana cost",function(m) m.free=true end)
    note("Precision",135989,"+2% hit per point. Damage assumes a successful normal hit.")
  end
  if (raw.cast_ms or 0)>0 and raw.cast_ms<10000 and base~=10 and base~=5143 and base~=12051 then
    rule(modifiers,"presence","Presence of Mind",136031,1,"Makes the next cast instant",function(m) m.instant=true end)
  end
  return {talents=talents,modifiers=modifiers,other=other,inputs=inputs,
    adjust=function(z,i,m,r)
      adjust(base,z,i,m,r)
      if m.barrier then
        z.notes[#z.notes+1]="Frigid Power × 1.15, shield × 1.05. Stacking and rounding are estimates."
      elseif m.frigid then
        z.notes[#z.notes+1]="Frigid Power lasts for 60 seconds from the cast even if the shield breaks."
      end
    end}
end
