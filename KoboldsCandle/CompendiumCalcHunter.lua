-- Hunter rules from kobold-db/out/rows: talent tree 1091 values, spell_text,
-- spell_effect class masks intersected with spell_detail family masks.
-- Use the Forever trait point arrays, which differ from classic rank spells.
local NS=KoboldsCandleNS
local function set(...)
  local out={}
  for _,id in ipairs({...}) do out[id]=true end
  return out
end
local ranged=set(75,1510,1978,2643,3034,3043,3044,5116,19434,20736,1293525,1310785) -- 19498
local efficient=set(1495,1510,1978,2643,2973,2974,3034,3043,3044,5116,19434,20736,1242634,1293525,1310785) -- 19416
local resourceful=set(1495,1499,2973,2974,13795,13809,13813,1242634) -- 440529
local trap=set(1499,13795,13809,13813)
local weapon=set(75,2643,19434,1310785)
local damage=set(75,1495,1510,1978,2643,2973,2974,3044,13795,13813,19434,1242634,1293525,1310785)
local killing=set(2643,3044,19434,1293525,1310785) -- 415407, damaging shots only
-- Description-linked spells are not trigger_spell rows. Immolation: 13797,
-- 14298-14301. Volley: 1279721,1279719,1279715. Frost: 3355,14308,14309,13810.
local burns={[13795]=21,[14302]=43,[14303]=68,[14304]=102,[14305]=138}
local volleys={[1510]=70,[14294]=91,[14295]=112}
local freezes={[1499]=10,[14310]=15,[14311]=20,[13809]=30}
local function round(x) return math.floor(x+.5) end
local function signed(x) return x>0 and "+"..x or tostring(x) end
local function display(r,kind,base,total,suffix)
  suffix=suffix or ""
  r.kind,r.base,r.total=kind,base..suffix,total..suffix
  r.delta,r.numeric=signed(total-base),true
end
-- 71542 SpellEffect: 13812/14314/14315 trigger 1334727/1334724/1334709.
-- Periodic rows 1376851/1376845/1376807 have 2 s intervals, SpellMisc
-- duration index 18 gives 20 s. Never add the older hit record's DoT too.
local blasts={[13813]={115,15,34,40,.8,15},[14316]={163,24,44,50,1,24},[14317]={229,28,54,60,1.2,33}}
local function adjust(r,input,m,rank,base)
  local id=rank.id
  local effect=rank.effects and rank.effects[1]
  local raw=effect and effect.base_points
  local factor=(1+(m.amountPct or 0)/100)*(1+(m.damagePct or 0)/100)
  if base==1130 and rank.effects[2] and rank.effects[2].aura==127 then
    local rap=rank.effects[2].base_points
    r.kind,r.base,r.total="Ranged AP","+"..rap,"+"..rap
    r.summary="+"..rap.." ranged attack power against the marked target. Reveals stealth and invisibility."
  elseif base==3034 and raw and effect.period_ms and effect.period_ms>0 and r.duration then
    local n=math.floor(r.duration*1000/effect.period_ms)
    display(r,"Mana drain",n*raw,n*raw)
    r.summary=raw.." mana per tick for "..n.." ticks, limited by available mana."
  elseif blasts[id] then
    local b=blasts[id]
    local bonus=math.max(0,math.min(input.level or b[3],b[4])-b[3])*b[5]
    local low,high=round(b[1]-b[2]+bonus),round(b[1]+b[2]+bonus)
    local ticks=10-(m.missedTicks or 0)
    local burn,scaled=b[6]*ticks,round(b[6]*factor)*ticks
    local first,last=round(low*factor),round(high*factor)
    r.kind,r.numeric="Fire damage",true
    r.base,r.total=(low+burn).."–"..(high+burn),(first+scaled).."–"..(last+scaled)
    r.delta,r.coeff=nil,nil
    r.summary=first.."–"..last.." initial Fire damage + "..scaled.." over "..(ticks*2).." s per enemy."
    r.notes[#r.notes+1]="Each enemy takes "..round(b[6]*factor).." every 2 s while inside the trap."
  elseif freezes[id] then
    -- The 60 second placed-trap lifetime is separate from the triggered effect.
    local duration=freezes[id]*(1+(m.hunterFreeze or 0)/100)
    display(r,id==13809 and "Ice slick" or "Freeze",freezes[id],duration," s")
    r.summary=id==13809 and "Ice slick duration after triggering. Slows movement by 60%." or "Maximum freeze after triggering. Damage breaks the freeze."
  elseif burns[id] or volleys[id] then
    local volley=volleys[id]
    local amount=volley or burns[id]
    local ticks=volley and 6 or 5
    local tick=round(amount*factor)
    display(r,"Damage",amount*ticks,tick*ticks)
    r.summary=tick..(volley and " Arcane per second for 6 s per target." or " Fire every 3 s for 15 s after triggering.")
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
    local rap=(input.ap or 0)*(1+(m.powerPct or 0)/100)
    display(r,"Damage",raw,round((raw+rap*scale/100)*factor))
    -- The direct effect alone lacks the tooltip's RAP term.
    for i,text in ipairs(r.notes) do
      if text:find("^Damage ") then r.notes[i]="Damage "..r.total.." including ranged attack power" end
    end
    r.coeff=scale.."% RAP"
    r.summary="Dive-bomb hit using ranged attack power. Follow-up hawk attacks excluded."
  end
  -- Tree 1091, with child durations from 19410, 19229 and 1310536.
  -- Keep conditional outcomes separate from the normal hit or healing total.
  local proc
  if m.hunterStun then proc=m.hunterStun.."% chance to stun for 3 s."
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
      mods[field]=(mods[field] or 0)+value
    end}
  end
  local function note(title,icon,text) o[#o+1]={label=title,icon=icon,effect=text} end
  if efficient[base] then add(t,"efficiency","Efficiency",135865,5,"-3% mana per point","costPct",-3) end
  if resourceful[base] then add(t,"resourceful","Resourcefulness",132207,2,"-30% mana per point","costPct",-30) end
  if ranged[base] then add(t,"hawkEye","Hawk Eye",132327,3,"+2 yd per point","rangeYd",2) end
  if weapon[base] then
    add(t,"rangedWeapon","Ranged Weapon Specialization",135615,5,"+1% damage per point","amountPct",1)
    note("Ranged weapon",135615,"Use the equipped ranged damage range including ammo and attack power. Normalization may differ.")
  end
  if base==1510 or base==2643 or base==19434 then
    add(t,"barrage","Barrage",132330,3,"+5% damage per point","amountPct",5)
  end
  if base==2643 or base==19434 then note("Shared cooldown",132330,"Aimed Shot and Multi-Shot share their cooldown.") end
  if base==3044 then
    add(t,"arcane","Improved Arcane Shot",132218,5,"-0.3 s per point","cooldownSec",-.3)
  elseif base==1978 then
    add(t,"serpent","Improved Serpent Sting",132204,5,"+2% per point","amountPct",2)
    add(t,"stings","Improved Stings",132204,3,"+6 / 13 / 20% damage","amountPct",{6,13,20})
  elseif base==3034 then
    add(t,"stings","Improved Stings",132204,3,"-2 s cooldown per point","cooldownSec",-2)
  elseif base==3043 then
    add(t,"stings","Improved Stings",132204,3,"+15 s per point","durationSec",15)
  elseif base==3045 then
    add(t,"rapidKilling","Rapid Killing",132329,2,"-60 s per point","cooldownSec",-60)
  elseif base==136 then
    add(t,"mendPet","Improved Mend Pet",132179,2,"-10% mana per point","costPct",-10)
    t[#t].apply=function(mods,n)
      mods.costPct=(mods.costPct or 0)-10*n
      mods.hunterCleanse=({15,50})[n]
    end
  elseif base==5118 or base==13159 then
    add(t,"pathfinding","Pathfinding",132242,2,"+3% speed per point","hunterAspect",3)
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
    note("Shared cooldown",132158,"Shares Arcane Shot's cooldown. At most two hawks may be active.")
  end
  if trap[base] then
    add(t,"discipline","Survivalist's Discipline",132178,2,"-20% cooldown per point","cooldownPct",-20)
    if base==1499 or base==13809 then
      add(t,"clever","Clever Traps",136106,2,"+15% effect time per point","hunterFreeze",15)
    else
      add(t,"clever","Clever Traps",136106,2,"+15% damage per point","amountPct",15)
      if base==13813 then
        add(m,"missedTicks","Missed ticks",135826,10,"Subtract 2 s outside the fire per point","missedTicks",1)
        note("Explosive Trap",136106,"The trap waits up to 60 s. After triggering, the fire lasts 20 s.")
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
        mods.amountPct=(mods.amountPct or 0)+n
      end
    end
    -- 415370 effect 2. The no-pet condition overrides Focused Fire.
    m[#m+1]={id="lone",label="Lone Wolf",icon=132266,max=1,
      effect="No pet: +20% instead of Focused Fire",apply=function(mods,n)
        if n>0 then
          mods.hunterLone=true
          mods.amountPct=(mods.amountPct or 0)+20-(mods.hunterPet or 0)
        end
      end}
    if killing[base] then add(m,"kill","Rapid Killing",132329,2,"Next shot after qualifying kill: +10% per point","amountPct",10) end
  end
  if #t+#m+#o==0 and base~=1130 and base~=1299348 then return end
  return {talents=t,modifiers=m,other=o,inputs=base==1293525 and {"ap"} or {},
    adjust=function(result,inputs,mods,rank)
      adjust(result,inputs,mods,rank,base)
    end}
end
