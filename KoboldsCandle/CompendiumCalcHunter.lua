-- Hunter rules from kobold-db/out/kobold.sqlite: talent tree 1091 values, spell_text,
-- spell_effect class masks intersected with spell_detail family masks.
-- Use the Forever trait point arrays, which differ from classic rank spells.
local NS=KoboldsCandleNS
local function set(...)
  local out={}
  for _,id in ipairs({...}) do out[id]=true end
  return out
end
local ranged=set(75,1510,1978,2643,3034,3043,3044,5116,19434,19503,20736,1293525,1310785) -- 19498
local efficient=set(1495,1510,1978,2643,2973,2974,3034,3043,3044,5116,19434,19503,20736,1242634,1293525,1310785,1317257) -- 19416
local resourceful=set(1495,1499,2973,2974,13795,13809,13813,1242634,1317257) -- 440529
local trap=set(1499,13795,13809,13813)
local weapon=set(75,2643,19434,19503,1310785)
local rangedCast=set(2643,19434,1310785)
local damage=set(75,1495,1510,1978,2643,2973,2974,3044,13795,13813,19434,19503,1242634,1293525,1310785,1317257)
local killing=set(2643,3044,19434,19503,1293525,1310785) -- 415407, damaging shots only
local sniper=set(75,2643,3044,5116,19434,19503) -- 1310687 effect 2, class mask 399873
local melee=set(1495,2973,2974,1242634,1317257) -- 19159 and 1310627
local mortal=set(75,1510,1978,2643,3044,19434,19503,1310785) -- 19485
local scales=set(3044,1978,13813,1510,1293525)
local marks={1130,14323,14324,14325}
local hawks={13165,14318,14319,14320,14321,14322,25296}
local trueshot={1299346,1299348,19506,20905,20906}
local function linked(rank)
  -- The first spell reference in these four trap descriptions and Volley
  -- names the triggered effect. Read the export instead of copying numbers.
  local id=tonumber((rank.description or ""):match("%$(%d+)[sod]"))
  local child=id and NS.CompendiumSpellData.get(id)
  if child and child.name==rank.name then return child end
end
local function round(x) return math.floor(x+.5) end
local function signed(x) return x>0 and "+"..x or tostring(x) end
local function display(r,kind,base,total,suffix)
  suffix=suffix or ""
  r.kind,r.base,r.total=kind,base..suffix,total..suffix
  r.delta,r.numeric=signed(total-base),true
end
local function amplify(m,key,pct)
  m[key]=((m[key] or 0)+100)*(1+pct/100)-100
end
local function attackPower(input,m)
  -- Hawk and Trueshot raise the hunter's AP. The Mark is a target debuff
  -- and does not gain the hunter's personal attack-power multiplier.
  local source=(input.ap or 0)+(m.hunterBuff or 0)+(input.intellect or 0)*(m.hunterInt or 0)/100
  return source*(1+(m.powerPct or 0)/100)+(m.hunterMark or 0)
end
-- Local Forever combat-log study EV-0068 (including the post-hotfix rank
-- 8 Arcane Shot reading). Aimed Shot's possible flat bonus and Immolation
-- Trap's AP share were not isolated, so neither is applied as a fact here.
local function shot(r,rank,base,rap,factor)
  local e=rank.effects[1]
  local sting=base==1978
  local ticks=sting and math.floor(rank.duration_ms/e.period_ms) or 1
  local share=sting and .05 or .105
  local hit=round((e.base_points+rap*share)*factor)
  display(r,"Damage",e.base_points*ticks,hit*ticks)
  r.coeff=sting and "5% RAP/tick" or "10.5% RAP"
  r.summary=sting and hit.." Nature damage × "..ticks.." ticks = "..r.total or r.total.." Arcane damage"
  for i,text in ipairs(r.notes) do
    if text:find("^Damage ") then r.notes[i]="Damage "..hit..(sting and " × "..ticks.." ticks" or "") end
  end
end
local function explosive(r,rank,input,m,rap,factor)
  local impact=linked(rank)
  local hit=impact and impact.effects[1]
  local trigger=impact and impact.effects[2] and impact.effects[2].trigger_spell
  local fire=trigger and NS.CompendiumSpellData.get(trigger)
  local dot=fire and fire.effects[1]
  if not (hit and dot and fire.duration_ms and (dot.period_ms or 0)>0) then return end
  local growth=math.max(0,math.min(input.level or impact.base_level,impact.max_level)-impact.base_level)
  local amount=hit.base_points+growth*(hit.points_per_level or 0)
  local spread=round(hit.base_points*(hit.variance or 0)/2)
  local low,high=round(amount)-spread,round(amount)+spread
  local ticks=math.max(0,math.floor(fire.duration_ms/dot.period_ms)-(m.missedTicks or 0))
  local burn,scaled=dot.base_points*ticks,round(dot.base_points*factor)*ticks
  -- Only the impact scales with RAP. The second spell is the ground fire.
  local first,last=round((amount-spread+.10*rap)*factor),round((amount+spread+.10*rap)*factor)
  r.kind,r.numeric="Fire damage",true
  r.base,r.total=(low+burn).."–"..(high+burn),(first+scaled).."–"..(last+scaled)
  r.delta,r.coeff=nil,"10% RAP on impact"
  r.summary=first.."–"..last.." initial Fire damage"
  if ticks>0 then
    r.summary=r.summary.." + "..scaled.." over "..(ticks*dot.period_ms/1000).." s per enemy."
    r.notes[#r.notes+1]=round(dot.base_points*factor).." damage every "..dot.period_ms/1000 .." s while inside."
  else r.summary=r.summary..". No ground fire ticks." end
end
local function intimidate(r,rank,input)
  -- The command lasts 15 seconds. Its one successful attack triggers
  -- 24394, which has its own stun duration and level-based threat.
  local trigger=rank.effects[1].trigger_spell
  local child=trigger and NS.CompendiumSpellData.get(trigger)
  if not child then return end
  local hit=NS.CompendiumEngine.estimate(child,input,{})
  local crit=rank.effects[2].base_points
  if not (hit.duration and crit) then return end
  r.kind,r.base,r.total="Stun",hit.total,hit.total
  r.summary="Next pet hit within "..r.duration.." s gains +"..crit.."% crit and stuns for "..hit.total.."."
  for i,line in ipairs(r.notes) do
    if line=="1 charges" then r.notes[i]="1 charge" end
  end
  for _,line in ipairs(hit.notes) do
    if line:find("^Threat ") then r.notes[#r.notes+1]=line.." at the preview level." end
  end
end
local function adjust(r,input,m,rank,base)
  local id=rank.id
  local effect=rank.effects and rank.effects[1]
  local raw=effect and effect.base_points
  local factor=(1+(m.amountPct or 0)/100)*(1+(m.damagePct or 0)/100)
  if base==1978 then factor=factor*(1+(m.hunterSting or m.hunterLegacySting or 0)/100) end
  local rap=scales[base] and attackPower(input,m)
  if rangedCast[base] then
    -- EV-0069 reports a half-second Multi-Shot windup even though the
    -- client row says zero. The simulator uses ranged speed for Multi-,
    -- Aimed and Sniper Shot. Apply the racial speed once before rounding.
    local cast=base==2643 and .5 or (rank.cast_ms or 0)/1000
    local speed=(1+(m.hunterHaste or 0)/100)*(1+(m.hastePct or 0)/100)
    r.cast=round(cast*100/speed)/100
    if base==2643 then r.notes[#r.notes+1]="Cast time estimated from observed shots before quiver haste." end
  elseif base==3044 or base==1978 or base==1293525 or base==19503 then
    -- These instant attacks have no cast-time entry in the export.
    r.cast=r.cast or 0
  end
  if base==19577 then
    intimidate(r,rank,input)
  elseif base==19574 then
    -- This buff affects the active pet. Never apply it to the hunter or
    -- the separate guardians created by Summon Hawk.
    local bonus=rank.effects[2].base_points
    r.kind,r.base="Pet damage","+"..bonus.."%"
    r.total="+"..round(((100+bonus)*factor-100)*100)/100 .."%"
    r.summary=r.total.." pet damage for "..r.duration.." s with selected bonuses."
    for i,line in ipairs(r.notes) do
      if line:find("^Damage ") then r.notes[i]="Bestial Wrath alone gives "..r.base.." pet damage." end
    end
  elseif base==19263 then
    local parry=rank.effects[1].base_points
    local dodge=rank.effects[2].base_points
    r.kind="Dodge/parry"
    r.summary="+"..dodge.."% dodge and +"..parry.."% parry for "..r.duration.." s."
    r.notes[#r.notes+1]="Parry +"..parry.."%"
  elseif base==19503 then
    local hit=r.numeric and r.total.." damage and " or ""
    r.summary=hit.."disorient for up to "..r.duration.." s. Damage breaks the effect."
  elseif base==1317257 then
    local hit=r.numeric and r.total.." damage. " or ""
    r.summary=hit.."+"..rank.effects[3].base_points.."% speed for "..r.duration.." s."
  elseif base==1130 and rank.effects[2] and rank.effects[2].aura==127 then
    local rap=rank.effects[2].base_points
    r.kind,r.base,r.total="Ranged AP","+"..rap,"+"..rap
    r.summary="+"..rap.." ranged attack power against the marked target. Reveals stealth and invisibility."
  elseif base==3034 and raw and effect.period_ms and effect.period_ms>0 and r.duration then
    local n=math.floor(r.duration*1000/effect.period_ms)
    display(r,"Mana drain",n*raw,n*raw)
    r.summary=raw.." mana per tick for "..n.." ticks, limited by available mana."
  elseif base==3044 or base==1978 then
    shot(r,rank,base,rap,factor)
  elseif base==13813 then
    explosive(r,rank,input,m,rap,factor)
  elseif base==1499 or base==13809 then
    -- The 60 second placed-trap lifetime is separate from the triggered effect.
    local child=linked(rank)
    if not (child and child.duration_ms) then return end
    local seconds=child.duration_ms/1000
    display(r,id==13809 and "Ice slick" or "Freeze",seconds,seconds*(1+(m.hunterFreeze or 0)/100)," s")
    r.summary=id==13809 and r.total.." ice slick. Slows movement by 60%." or "Up to "..r.total.." frozen. Damage breaks the freeze."
  elseif base==13795 or base==1510 then
    local child=linked(rank)
    if not (child and child.effects[1]) then return end
    local volley=base==1510
    local amount=child.effects[1].base_points
    local duration=volley and rank.duration_ms or child.duration_ms
    local interval=volley and rank.effects[3].period_ms or child.effects[1].period_ms
    local ticks=math.floor(duration/interval)
    -- Volley's dummy cast coefficient scales the separate wave with RAP.
    local share=volley and effect.sp_coefficient or 0
    local tick=round((amount+share*(rap or 0))*factor)
    display(r,"Damage",amount*ticks,tick*ticks)
    if volley then
      -- Cast haste shortens the channel without adding waves. Rapid Fire
      -- and Quick Shots affect ranged windups rather than this channel.
      local speed=1+(m.hastePct or 0)/100
      duration,interval=round(duration/(10*speed))*10,round(interval/(10*speed))*10
      r.duration,r.coeff=duration/1000,share*100 .."% RAP/wave"
    end
    r.summary=tick..(volley and " Arcane" or " Fire").." every "..interval/1000 .." s for "..duration/1000 .." s"..(volley and " per target." or " after triggering.")
  elseif id==5118 or id==13159 or id==13163 then
    if not raw then return end
    local label=id==13163 and "Dodge" or "Speed"
    display(r,label,raw,raw+(m.hunterAspect or 0),"%")
    r.summary=label.." bonus while active. Only one aspect can be active."
    for i,text in ipairs(r.notes) do
      if text:find("^"..label.." ") then r.notes[i]=label.." +"..r.total end
    end
  elseif base==1293525 and raw then
    local scale=rank.effects[4] and rank.effects[4].base_points
    if not scale then return end
    display(r,"Damage",raw,round((raw+rap*scale/100)*factor))
    -- The direct effect alone lacks the tooltip's RAP term.
    for i,text in ipairs(r.notes) do
      if text:find("^Damage ") then r.notes[i]="Damage "..r.total.." including ranged attack power" end
    end
    r.coeff=scale.."% RAP"
    r.summary="Dive-bomb hit using ranged attack power. Follow-up hawk attacks excluded."
  end
  if rap and r.coeff then
    r.notes[#r.notes+1]=r.coeff.." · "..round(rap).." ranged attack power."
    if base~=1293525 then r.notes[#r.notes+1]="Ranged scaling is estimated. Verify with the same rank and equipment." end
  end
  -- Tree 1091, with child durations from 19410, 19229 and 1310536.
  -- Keep conditional outcomes separate from the normal hit or healing total.
  local proc
  if m.hunterDeadly then
    local ranged=base==13165
    local child=NS.CompendiumSpellData.get(ranged and 6150 or 1299448)
    if child and child.duration_ms then
      proc=m.hunterDeadly.."% chance on "..(ranged and "Auto Shot" or "melee swings")..
        " for +"..child.effects[1].base_points.."% attack speed for "..child.duration_ms/1000 .." s."
    end
  elseif m.hunterExpose then proc=m.hunterExpose.."% chance to enable Mongoose Bite for 10 s against the marked target."
  elseif m.hunterAspect and base==13163 then proc="Pet gains "..(raw+m.hunterAspect)/2 .."% dodge."
  elseif m.hunterStun then proc=m.hunterStun.."% chance to stun for 3 s."
  elseif m.hunterRoot then proc=m.hunterRoot.."% chance to immobilize for 5 s."
  elseif m.hunterCleanse then proc=m.hunterCleanse.."% chance to cleanse per heal."
  elseif m.hunterTrap then proc="Immobilizes for "..m.hunterTrap.." s on trigger."
  elseif m.hunterBleed and r.numeric then
    local bleed=r.total:gsub("%d+",function(v) return tostring(round(tonumber(v)*.4)) end)
    proc="Bleed "..bleed.." over 21 s before mitigation."
    r.notes[#r.notes+1]="Lacerating Strikes uses 40% of actual damage dealt. Tick rounding may differ."
  end
  if proc then
    r.summary=r.summary:gsub("%.$","")..". "..proc
    r.notes[#r.notes+1]=proc
  end
end

NS.CompendiumRules[3]=function(base)
  local t,m,o={},{},{}
  local function add(list,key,label,icon,max,text,field,step)
    list[#list+1]={id=key,label=label,icon=icon,max=max,effect=text,apply=function(mods,n)
      local value=type(step)=="table" and (step[n] or 0) or n*step
      -- Independent spell and damage-done multipliers. Stack before rounding.
      if field=="amountPct" or field=="costPct" or field=="hunterHaste" then amplify(mods,field,value)
      else mods[field]=(mods[field] or 0)+value end
    end}
  end
  local function note(title,icon,text) o[#o+1]={label=title,icon=icon,effect=text} end
  if efficient[base] then add(t,"efficiency","Efficiency",135865,5,"-3% mana per point","costPct",-3) end
  if resourceful[base] then add(t,"resourceful","Resourcefulness",132207,2,"-30% mana per point","costPct",-30) end
  if ranged[base] then add(t,"hawkEye","Hawk Eye",132327,3,"+2 yd per point","rangeYd",2) end
  -- 19507 covers every school of ranged weapon attacks. The simulator
  -- treats the separate Volley wave, sting ticks and hawk dive as ranged.
  if weapon[base] or scales[base] and base~=13813 then
    add(t,"rangedWeapon","Ranged Weapon Specialization",135615,5,"+1% damage per point","amountPct",1)
  end
  if weapon[base] then
    note("Ranged weapon",135615,"Use the equipped ranged damage range including ammo and attack power. Normalization may differ.")
  end
  if base==1510 or base==2643 or base==19434 then
    add(t,"barrage","Barrage",132330,3,"+5% damage per point","amountPct",5)
  end
  if base==2643 or base==19434 or base==1317257 then
    note("Shared cooldown",132330,"Aimed Shot, Multi-Shot and Strider Kick share a cooldown.")
  end
  if melee[base] then
    note("Savage Strikes",132277,"+2% melee ability critical chance per point. Normal hit shown.")
    note("Predator's Edge",132147,"+6% melee ability critical damage per point. Normal hit shown.")
  elseif mortal[base] then
    note("Mortal Shots",132271,"+6% ranged critical damage bonus per point. Normal hit shown.")
  end
  if rangedCast[base] then
    add(m,"rapidFire","Rapid Fire",132208,1,"+40% ranged speed","hunterHaste",40)
    add(m,"quickShots","Quick Shots",132347,1,"+30% ranged speed","hunterHaste",30)
  end
  if sniper[base] then
    add(m,"sniper","Sniper Shot",1412205,1,"+10 yd on the next three shots","rangeYd",10)
  end
  if scales[base] then
    local function bonus(key,icon,ids,target)
      local amounts,name={}
      for i,id in ipairs(ids) do
        local rank=NS.CompendiumSpellData.get(id)
        local e=rank and rank.effects[target and 2 or 1]
        if not (e and e.aura==(target and 127 or 124) and e.base_points) then return end
        amounts[i],name=e.base_points,rank.name
      end
      add(m,key,name,icon,#ids,"+"..table.concat(amounts,"/").." ranged AP",target and "hunterMark" or "hunterBuff",amounts)
    end
    add(t,"careful","Careful Aim",132217,5,"+20% of Intellect as AP per point","hunterInt",20)
    bonus("mark",132212,marks,true)
    bonus("hawk",136076,hawks)
    bonus("trueshot",132329,trueshot)
    note("Ranged attack power",132217,"Enter ranged AP before selected bonuses. Leave any buffs already in that number at zero.")
  end
  if base==19577 then
    note("Pet attack",132111,"The next successful pet attack stuns the target and generates high threat.")
  elseif base==19574 then
    add(t,"unleashed","Unleashed Fury",132091,5,"+3% pet damage per point","amountPct",3)
    add(m,"pet","Focused Fire",135539,2,"Active pet gives +1% damage per point","amountPct",1)
    note("Pet only",132127,"The active pet enters a rage. The total includes the selected pet damage bonuses.")
  elseif base==19503 then
    note("Disorient",132153,"Stops your attack. Damage ends the disorient early.")
  elseif base==1317257 then
    note("Main hand",132198,"Use melee main-hand damage. The speed boost also applies if the enemy avoids the kick.")
  elseif base==3044 then
    add(t,"arcane","Improved Arcane Shot",132218,5,"-0.3 s per point","cooldownSec",-.3)
  elseif base==1978 then
    add(t,"stings","Improved Stings",132204,3,"+6 / 13 / 20% damage","hunterSting",{6,13,20})
    -- The legacy talent grid still links 19464. Tree 1091 replaces it.
    add(t,"serpent","Improved Serpent Sting",132204,5,"Legacy +2% per point if Improved Stings is off","hunterLegacySting",2)
  elseif base==3034 then
    add(t,"stings","Improved Stings",132204,3,"-2 s cooldown per point","cooldownSec",-2)
  elseif base==3043 then
    add(t,"stings","Improved Stings",132204,3,"+15 s per point","durationSec",15)
  elseif base==3045 then
    add(t,"rapidKilling","Rapid Killing",132205,2,"-60 s per point","cooldownSec",-60)
  elseif base==1130 then
    add(t,"expose","Expose Prey",132215,2,"+5% Mongoose Bite chance per point","hunterExpose",5)
  elseif base==136 then
    add(t,"mendPet","Improved Mend Pet",132179,2,"-10% mana per point","costPct",-10)
    t[#t].apply=function(mods,n)
      mods.costPct=(mods.costPct or 0)-10*n
      mods.hunterCleanse=({15,50})[n]
    end
  elseif base==5118 or base==13159 then
    add(t,"pathfinding","Pathfinding",132242,2,"+3% speed per point","hunterAspect",3)
  elseif base==13161 or base==13165 then
    add(t,"deadly","Deadly Aspects",136076,5,"+2% attack speed proc chance per point","hunterDeadly",2)
  elseif base==13163 then
    add(t,"monkey","Improved Aspect of the Monkey",132159,3,"+2% dodge per point","hunterAspect",2)
  elseif base==5116 then
    add(t,"concussive","Improved Concussive Shot",135860,5,"+4% stun chance per point","hunterStun",4)
  elseif base==2974 then
    add(t,"wing","Improved Wing Clip",132309,3,"7 / 13 / 20% root chance","hunterRoot",{7,13,20})
  elseif base==1495 then
    add(t,"lacerating","Lacerating Strikes",132155,1,"40% of actual damage as bleed","hunterBleed",1)
  elseif base==1242634 then
    note("Counterattack",132336,"Requires a parry. This attack cannot be blocked, dodged or parried.")
  elseif base==1293525 then
    add(t,"unleashed","Unleashed Fury",132091,5,"+3% hawk damage per point","amountPct",3)
    note("Ferocity",134297,"+2% hawk critical strike chance per point. Normal dive hit shown.")
    note("Shared cooldown",132158,"Shares Arcane Shot's cooldown. At most two hawks may be active.")
  end
  if trap[base] or base==19263 then
    add(t,"discipline","Survivalist's Discipline",132178,2,"-20% cooldown per point","cooldownPct",-20)
  end
  if trap[base] then
    if base==1499 or base==13809 then
      add(t,"clever","Clever Traps",136106,2,"+15% effect time per point","hunterFreeze",15)
    else
      add(t,"clever","Clever Traps",136106,2,"+15% damage per point","amountPct",15)
      if base==13813 then
        add(m,"missedTicks","Missed ticks",135826,10,"Subtract 2 s outside the fire per point","missedTicks",1)
        note("Explosive Trap",136106,"The trap waits up to 60 s. After triggering, the fire lasts 20 s.")
      else
        note("Immolation Trap",135813,"Only the recorded burn is included. Ranged attack power scaling is unconfirmed.")
      end
    end
    add(t,"entrapment","Entrapment",136100,5,"+1 s immobilize per point","hunterTrap",1)
  end
  if damage[base] then
    add(m,"tracking","Improved Tracking",134154,5,"Matching tracked type: +1% per point","amountPct",1)
    add(m,"pet","Focused Fire",135539,2,"Active pet: +1% per point","amountPct",1)
    m[#m].apply=function(mods,n)
      if not mods.hunterLone then
        mods.hunterPet=n
        amplify(mods,"amountPct",n)
      end
    end
    -- 415370 current client effects 1 and 2 agree. The no-pet condition
    -- overrides Focused Fire even when both settings remain selected.
    m[#m+1]={id="lone",label="Lone Wolf",icon=132266,max=1,
      effect="No pet gives +15%, replaces Focused Fire",apply=function(mods,n)
        if n>0 then
          mods.hunterLone=true
          local prior=(100+(mods.amountPct or 0))/(100+(mods.hunterPet or 0))
          mods.amountPct=prior*115-100
        end
      end}
    if killing[base] then add(m,"kill","Rapid Killing",132205,2,"Next shot after a kill gains 10% per point","amountPct",10) end
  end
  if #t+#m+#o==0 and base~=1130 and base~=1299348 then return end
  return {talents=t,modifiers=m,other=o,inputs=scales[base] and {"ap","intellect"} or {},
    adjust=function(result,inputs,mods,rank)
      adjust(result,inputs,mods,rank,base)
    end}
end
