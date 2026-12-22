-- Rogue spell previews. The trait values come from kobold-db/out/rows/talent.jsonl
-- (trait tree 1111), checked against spell_text and spell_effect. These are
-- normal hits before armor. Never substitute SP for a missing physical AP ratio.
local NS=KoboldsCandleNS
local finish={[408]=true,[1943]=true,[2098]=true,[5171]=true,[8647]=true,[1325756]=true}
local function round(n) return math.floor(n+.5) end
local function value(rank,i)
  for _,e in ipairs(rank.effects or {}) do if e.index==i then return e.base_points end end
end
local function rule(list,id,name,icon,label,key,values)
  list[#list+1]={id=id,label=name,icon=icon,max=#values,effect=label,
    apply=function(m,n) m[key]=(m[key] or 0)+(values[n] or 0) end}
end
local function info(list,name,icon,text)
  list[#list+1]={label=name,icon=icon,effect=text}
end
local function note(r,text)
  r.notes=r.notes or {}
  r.notes[#r.notes+1]=text
end

-- SpellEffect 71542: both hands (399960/1, 1241585/8, 1241586/90)
-- use 100% weapon damage, increased from 90% in the bundled export.
local function mutilate(r,i,m,rank)
  local lo,hi=0,0
  local count=0
  for _,e in ipairs(rank.effects or {}) do
    if e.effect==64 and e.trigger_spell then
      local child=NS.CompendiumSpellData.get(e.trigger_spell)
      local bonus=child and value(child,0)
      if not bonus then return end
      local low,high=i.weaponMin,i.weaponMax
      if e.index==2 then low,high=i.offMin,i.offMax end
      if not low or not high or low+high<=0 then
        r.summary="Enter both weapon ranges to estimate Mutilate."
        return
      end
      if low==0 then low=high elseif high==0 then high=low end
      lo=lo+math.min(low,high)+bonus
      hi=hi+math.max(low,high)+bonus
      count=count+1
    end
  end
  if count~=2 then return end
  local function range(a,b)
    a,b=round(a),round(b)
    return a==b and tostring(a) or a.."–"..b
  end
  -- SpellEffect 71542, effect 3 of all three Mutilate ranks.
  local factor=(1+(m.amountPct or 0)/100)*(1+(m.poisoned or 0)*.5)*(1+(m.damagePct or 0)/100)
  r.numeric,r.kind,r.base,r.total=true,"Damage",range(lo,hi),range(lo*factor,hi*factor)
  r.delta=nil
  r.summary="Both weapons · "..r.total.." damage · 2 combo points"
  note(r,"Use per-hand damage after off-hand penalties. Poison and talent bonuses assumed multiplicative.")
end

-- Spell.csv 1325756..8 with SpellDescriptionVariables 1021. Input damage
-- is damage already dealt. Do not apply armor or attacker bonuses again.
local mark={[1316709]={63,102},[1325756]={98,158},[1325757]={138,217},[1325758]={156,245}}
local function deathMark(r,i,m,rank,cp)
  local a=mark[rank.id]
  if not a then return end
  local coup=1+(m.coup or 0)/100
  local rate=12*cp*coup
  local cap=(a[1]+cp*(a[2]+.04*(i.ap or 0)))*(1+(i.crit or 0)/100)*1.5
  local stored=((i.hitDamage or 0)+2*(i.bleedDamage or 0))*rate/100
  r.kind,r.base,r.total="Cap",tostring(round(cap)),tostring(round(cap*coup))
  r.numeric,r.delta=true,nil
  r.summary=rate.."% stored · "..round(math.min(stored,cap*coup)).." damage · "..r.total.." cap"
  note(r,"Hit damage excludes Garrote and Rupture. Enter those separately as bleed damage.")
  note(r,"Storage doubles for those bleeds. Coup de Grace increases storage and cap.")
end

-- Effect 0 in SpellEffect.csv 71542 differs from the previous pack.
-- SpellDescriptionVariables 1014 applies both talent multipliers to
-- Eviscerate's combo term. The engine scales the flat component too.
local current={
  [703]={28},[8631]={40},[8632]={55},[8633]={70},[11289]={87},[11290]={109},
  [1943]={6,1.39},[8639]={8,2.10},[8640]={13,2.80},[11273]={19,3.49},[11274]={26,4.89},[11275]={41,5.58},
  [2098]={3,6},[6760]={8,12},[6761]={14,21},[6762]={22,34},[8623]={33,50},
  [8624]={49,79},[11299]={75,122},[11300]={107,168},[31016]={120,189}
}
local function physical(r,i,m,rank)
  local values=current[rank.id]
  if not values then return end
  local copy,e={},{}
  for k,v in pairs(rank) do copy[k]=v end
  for k,v in pairs(rank.effects[1]) do e[k]=v end
  e.base_points,e.points_per_combo=values[1],values[2] or 0
  copy.effects={e}
  for j=2,#rank.effects do copy.effects[j]=rank.effects[j] end
  if m.coup then
    local mods={}
    for k,v in pairs(m) do mods[k]=v end
    mods.amountPct=(100+(m.amountPct or 0))*(1+m.coup/100)-100
    m=mods
  end
  local out=NS.CompendiumEngine.estimate(copy,i,m)
  for k,v in pairs(out) do r[k]=v end
  r.summary=r.summary.." before attack power"
  note(r,"71542 base values. Attack power scaling unknown.")
end

NS.CompendiumRules[4]=function(base,id,race,raw)
  if base==399956 then base=1241582 elseif base==1316709 then base=1325756 end
  local t,b,o,inputs={},{},{},{}
  if finish[base] then
    inputs={"combo"}
    rule(t,"ruthless","Ruthlessness",132122,"+20% chance of 1 point","refundChance",{20,40,60})
    rule(t,"relent","Relentless Strikes",132340,"+4% per combo point","energyChance",{4,8,12,16,20})
  end
  if base==2098 or base==1752 then
    rule(t,"aggression","Aggression",132275,"+5% damage","amountPct",{5,10,15})
  end
  if base==2098 or base==1325756 then
    rule(t,"coup","Coup de Grace",132292,"+7 / 13 / 20% damage","coup",{7,13,20})
  end
  if base==2098 then
    rule(t,"flawless","Flawless Execution",135345,"-15 Energy","costFlat",{-15})
  elseif base==1752 then
    rule(t,"efficient","Efficient Strikes",136189,"-3 / 5 Energy","costFlat",{-3,-5})
  elseif base==1943 then
    rule(t,"serrated","Serrated Blades",135315,"+10% bleed damage","amountPct",{10,20,30})
    rule(t,"splatter","Blood Splatter",132302,"+6 seconds","durationSec",{6})
  elseif base==5171 then
    rule(t,"slice","Improved Slice and Dice",132306,"+15% duration","durationPct",{15,30,45})
  elseif base==8647 then
    rule(t,"expose","Improved Expose Armor",132354,"-5 Energy, refund at 5","costFlat",{-5,-10})
  elseif base==1776 then
    rule(t,"gouge","Improved Gouge",132155,"+0.5 sec duration","durationSec",{.5,1,1.5})
  elseif base==2983 or base==5277 then
    rule(t,"endurance","Endurance",136205,"-30% cooldown","cooldownPct",{-30,-60})
  elseif base==1784 then
    rule(t,"camo","Camouflage",132320,"-2s cooldown, +5% speed","cooldownSec",{-2,-4,-6})
    info(o,"Master of Deception",136129,"Harder to detect in Stealth.")
  elseif base==1329283 then
    -- The generic single-weapon range represents the off hand here.
    rule(t,"flash","Flash of Steel",458731,"+3 Energy, -0.4s cooldown","cooldownSec",{-.4,-.8,-1.2,-1.6,-2})
    info(o,"Boot Knife",135342,"20% per point to gain 2 combo points.")
  elseif base==1328825 then
    rule(t,"composure","Composure",132296,"+5 Energy saved","saving",{5,10})
  elseif base==1766 then
    info(o,"Improved Kick",132219,"50% silence chance per point.")
  elseif base==1325756 then
    inputs={"combo","ap","crit","hitDamage","bleedDamage"}
    info(o,"Death Mark",132094,"Enter Garrote and Rupture separately from other damage. Stored at twice the rate.")
  end
  if base==1856 or base==2094 then
    rule(t,"elusive","Elusiveness",135994,"-45 sec cooldown","cooldownSec",{-45,-90})
  end
  if base==6770 or base==2094 then
    rule(t,"dirtyTricks","Dirty Tricks",132310,"-25% Energy cost","costPct",{-25,-50})
  end
  if base==1833 or base==703 then
    rule(t,"dirtyDeeds","Dirty Deeds",136220,"-10 Energy","costFlat",{-10,-20})
  end
  if base==703 then rule(t,"splatter","Blood Splatter",132302,"+9 seconds","durationSec",{9}) end
  if base==703 or base==53 or base==8676 or base==1241582 then
    rule(t,"opportunity","Opportunity",132366,"+4% damage","amountPct",{4,8,12,16,20})
  end
  if base==8676 or base==703 or base==1833 then
    info(o,"Initiative",136159,"33 / 67 / 100% chance of one additional combo point.")
  end
  if base==1241582 then
    inputs={"weaponMin","weaponMax","offMin","offMax"}
    rule(b,"poison","Poisoned target",132293,"Apply the poison bonus","poisoned",{1})
  end
  if base==703 or base==1943 or base==2098 then
    info(o,"Attack power",132292,"Attack power scaling is absent from the export. Baseline only.")
  end
  return {talents=t,modifiers=b,other=o,inputs=inputs,adjust=function(r,i,m,rank)
    local cp=math.min(5,math.max(1,math.floor(i.combo or 1)))
    if current[rank.id] then physical(r,i,m,rank) end
    if m.refundChance then note(r,m.refundChance.."% chance to refund one combo point.") end
    if m.energyChance then note(r,m.energyChance*cp.."% chance to regain 25 Energy.") end
    if base==8647 and value(rank,0) then
      local n=math.abs((rank.effects[1].points_per_combo or 0)*cp)
      r.kind,r.base,r.total="Armor",tostring(n),tostring(n)
      r.summary="Reduces Armor by "..n.." at "..cp.." combo points."
      if cp==5 and m.costFlat then note(r,"Refund "..(-m.costFlat/5).." combo points at five.") end
    elseif base==1241582 then mutilate(r,i,m,rank)
    elseif base==8676 and i.weaponMin and i.weaponMax and i.weaponMin+i.weaponMax>0 then
      -- Ambush tooltip uses 250% of the flat effect too (28 -> 70 at rank 1).
      local pct=value(rank,1)/100
      local bonus=value(rank,0)
      local function range(f)
        local a,b=math.min(i.weaponMin,i.weaponMax),math.max(i.weaponMin,i.weaponMax)
        if a==0 then a=b end
        return round((a+bonus)*pct*f).."–"..round((b+bonus)*pct*f)
      end
      r.base,r.total,r.delta=range(1),range((1+(m.amountPct or 0)/100)*(1+(m.damagePct or 0)/100)),nil
      -- The generic flat amount is multiplied by 250% for Ambush.
      for j,text in ipairs(r.notes) do
        if text:find("^Damage ") then r.notes[j]="Damage "..r.total
        elseif text:find("%% weapon damage") then
          r.notes[j]=value(rank,1).."% weapon damage +"..round(bonus*pct)
        end
      end
      r.summary="Ambush · "..r.total.." damage from stealth"
    elseif base==5171 then
      r.summary="+"..value(rank,1).."% melee speed for "..r.duration.." sec"
      r.kind,r.base,r.total="Duration",(6+3*cp).." s",r.duration.." s"
    elseif base==1328825 then
      r.kind,r.base,r.total="Energy","10",tostring(10+(m.saving or 0))
      r.summary="At full Energy out of combat, save "..r.total.." Energy on the next ability."
    elseif base==1329283 then
      -- The engine applies the weapon percentage and active racial effects.
      r.summary="Off-hand hit · restores "..round((value(rank,1) or 0)-7.5*(m.cooldownSec or 0)).." Energy · cannot miss"
    elseif base==1784 then
      local penalty=value(rank,2) or 0
      r.kind,r.base,r.total="Speed",penalty.."%",(penalty-2.5*(m.cooldownSec or 0)).."%"
      r.summary="Stealth · "..r.total.." movement speed"
    elseif base==2094 then
      r.summary="Disorient up to "..(r.duration or 10).." s · damage breaks Blind"
    elseif base==1776 or base==1766 then
      r.summary=r.total.." damage · "..(base==1776 and "incapacitate " or "school lockout ")..(r.duration or "—").." s"
    elseif base==1856 then
      r.summary="Break movement impairments and enter improved Stealth"
      local linked=NS.CompendiumSpellData.get(rank.id==1856 and 11327 or 11329)
      if linked and linked.duration_ms then
        r.duration=linked.duration_ms/1000
        r.kind,r.base,r.total="Stealth",r.duration.." s",r.duration.." s"
        r.summary=r.summary.." for "..r.total
      end
    elseif base==1966 then
      r.summary="Reduce threat without dealing damage"
    elseif base==921 then
      r.summary="Pick the target's pocket"
    elseif base==1842 then
      r.summary="Disarm a trap from a safe distance"
    elseif base==1860 then
      r.summary="Reduce falling damage"
    elseif base==2836 then
      r.summary="Increase the chance to detect traps"
    elseif base==1325756 then
      deathMark(r,i,m,rank,cp)
    end
  end}
end
