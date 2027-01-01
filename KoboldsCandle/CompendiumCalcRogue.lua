-- Rogue spell previews. The trait values come from the current SQLite talent
-- table (trait tree 1111), checked against spell_text and spell_effect. These are
-- normal hits before armor. Never substitute SP for a missing physical AP ratio.
local NS=KoboldsCandleNS
local finish={[408]=true,[1943]=true,[2098]=true,[5171]=true,[8647]=true,[1325756]=true}
-- Kidney Shot lasts at most six seconds. Only apply it to direct attacks,
-- never to the full duration of a bleed or to damage already stored.
local strike={[53]=true,[8676]=true,[1752]=true,[2098]=true,[1241582]=true,[1329283]=true,[1776]=true,[1766]=true,
  [14251]=true,[14278]=true,[16511]=true}
local coldStrike={[53]=true,[8676]=true,[1752]=true,[2098]=true,[1241582]=true}
local daggerEffect={[14278]=3,[16511]=4}
local function round(n) return math.floor(n+.5) end
local function value(rank,i)
  for _,e in ipairs(rank.effects or {}) do if e.index==i then return e.base_points end end
end
local function rule(list,id,name,icon,label,key,values,second,extra)
  list[#list+1]={id=id,label=name,icon=icon,max=#values,effect=label,
    apply=function(m,n)
      m[key]=(m[key] or 0)+(values[n] or 0)
      if second then m[second]=(m[second] or 0)+(extra[n] or 0) end
    end}
end
local function info(list,name,icon,text)
  list[#list+1]={label=name,icon=icon,effect=text}
end
local function note(r,text)
  r.notes=r.notes or {}
  r.notes[#r.notes+1]=text
end

-- Ghostly Strike and Hemorrhage encode their alternate dagger percentage
-- as a separate dummy effect. Replace only the weapon effect for this hit.
-- The original rank and the base comparison remain unchanged.
local function talentStrike(r,i,m,rank)
  local normal=value(rank,rank.id==16511 and 3 or 0)
  if m.dagger then
    local alternate={}
    for k,v in pairs(rank) do alternate[k]=v end
    alternate.effects={}
    for j,e in ipairs(rank.effects) do
      if e.effect==31 then
        local swing={}
        for k,v in pairs(e) do swing[k]=v end
        swing.base_points=m.dagger
        alternate.effects[j]=swing
      else alternate.effects[j]=e end
    end
    local hit=NS.CompendiumEngine.estimate(alternate,i,m)
    r.total,r.notes,r.delta=hit.total,hit.notes,nil
  end
  local pct=m.dagger or normal
  for j,text in ipairs(r.notes) do
    if text:find("%% weapon damage") then r.notes[j]=pct.."% weapon damage"
    elseif text=="Generates 1 combo" then r.notes[j]="Awards 1 combo point" end
  end
  if r.numeric then r.summary=r.total.." damage"
  else
    r.kind,r.base,r.total="Weapon",normal.."%",pct.."%"
    r.summary=r.total.." weapon damage"
  end
  if rank.id==14251 then
    r.summary=r.summary.." after a parry · disarm for "..r.duration.." s"
  elseif rank.id==14278 then
    r.summary=r.summary.." · +"..value(rank,1).."% dodge for "..r.duration.." s"
    local buff=NS.CompendiumSpellData.get(1329326)
    if buff then
      for j,text in ipairs(r.notes) do
        if text:find("^Trigger") then
          table.remove(r.notes,j)
          break
        end
      end
      table.insert(r.notes,1,"Next Ambush or Garrote without Stealth · "..(buff.duration_ms/1000).." s")
    end
  else
    r.summary=r.summary.." · +"..value(rank,2).."% Garrote and Rupture damage for "..r.duration.." s"
  end
end

local function activeTalent(r,rank)
  local id=rank.id
  if id==14177 then
    r.kind,r.total="Crit chance","+"..value(rank,0).."%"
    r.summary=r.total.." critical chance on your next eligible attack"
    r.notes={"Sinister Strike, Backstab, Ambush, Eviscerate or Mutilate"}
  elseif id==13877 then
    r.kind="Melee speed"
    r.summary=r.total.." melee speed · attacks hit one extra nearby foe"
  elseif id==13750 then
    r.kind,r.total="Energy regen","+"..value(rank,0).."%"
    r.summary=r.total.." Energy regeneration for "..r.duration.." s"
  elseif id==14183 then
    r.kind,r.total="Combo points","+"..value(rank,0)
    r.summary=r.total.." combo points · add or spend within "..r.duration.." s"
    r.notes={"Otherwise the extra points expire."}
  elseif id==14185 then
    r.kind,r.total="Other cooldowns","Reset"
    r.summary="Reset the cooldowns of your other Rogue abilities"
    r.notes={"Preparation keeps its own cooldown."}
  end
  r.base=r.total
end

-- Flat Energy discounts target individual spell families, not all Energy
-- users. Shank cannot consume Poised and Death Mark only matches Boot Knife.
local function discount(rank,buff)
  if not (rank and buff and rank.family==buff.family and rank.family_mask) then return end
  for _,e in ipairs(buff.effects) do
    if e.aura==107 and e.misc_value==14 then
      for n,mask in ipairs(e.class_mask or {}) do
        local flags=rank.family_mask[n] or 0
        while flags>0 and mask>0 do
          if flags%2==1 and mask%2==1 then return e.base_points end
          flags,mask=math.floor(flags/2),math.floor(mask/2)
        end
      end
    end
  end
end

-- The two triggered attacks supply the flat bonus and weapon multiplier.
-- Enter each hand's effective swing to avoid reapplying off-hand modifiers.
local function mutilate(r,i,m,rank)
  local lo,hi=0,0
  local count=0
  for _,e in ipairs(rank.effects or {}) do
    if e.effect==64 and e.trigger_spell then
      local child=NS.CompendiumSpellData.get(e.trigger_spell)
      local bonus=child and value(child,0)
      local pct=child and value(child,1)
      if not bonus or not pct then return end
      local low,high=i.weaponMin,i.weaponMax
      if e.index==2 then low,high=i.offMin,i.offMax end
      if not low or not high or low+high<=0 then
        r.summary="Enter both weapon ranges to estimate Mutilate."
        return
      end
      if low==0 then low=high elseif high==0 then high=low end
      lo=lo+(math.min(low,high)+bonus)*pct/100
      hi=hi+(math.max(low,high)+bonus)*pct/100
      count=count+1
    end
  end
  if count~=2 then return end
  local function range(a,b)
    a,b=round(a),round(b)
    return a==b and tostring(a) or a.."–"..b
  end
  local poison=m.poisoned and value(rank,3) or 0
  local factor=(1+(m.amountPct or 0)/100)*(1+poison/100)*(1+(m.damagePct or 0)/100)
  r.numeric,r.kind,r.base,r.total=true,"Damage",range(lo,hi),range(lo*factor,hi*factor)
  r.delta=nil
  r.summary="Both weapons · "..r.total.." damage · "..value(rank,0).." combo points"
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
  local function cap(ap)
    return (a[1]+cp*(a[2]+.04*ap))*(1+(i.crit or 0)/100)*1.5
  end
  local ap=i.ap or 0
  local boosted=cap(ap*(1+(m.powerPct or 0)/100))*coup
  local stored=((i.hitDamage or 0)+2*(i.bleedDamage or 0))*rate/100
  r.kind,r.base,r.total="Cap",tostring(round(cap(ap))),tostring(round(boosted))
  r.numeric,r.delta=true,nil
  r.summary=rate.."% stored · "..round(math.min(stored,boosted)).." damage · "..r.total.." cap"
  note(r,"Hit damage excludes Garrote and Rupture. Enter those separately as bleed damage.")
  note(r,"Storage doubles for those bleeds. Coup de Grace increases storage and cap.")
end

-- SpellDescriptionVariables 1014 multiplies Aggression and Coup de Grace.
-- A target's Hemorrhage is a separate modifier on the two bleeds.
local function physical(r,i,m,rank)
  local bonus=m.coup or m.hemorrhage
  if bonus then
    local mods={}
    for k,v in pairs(m) do mods[k]=v end
    mods.amountPct=(100+(m.amountPct or 0))*(1+bonus/100)-100
    for k,v in pairs(NS.CompendiumEngine.estimate(rank,i,mods)) do r[k]=v end
  end
  if m.hemorrhage then note(r,"Assumes Hemorrhage stays active for every tick.") end
  r.summary=r.summary.." before attack power"
  note(r,"Attack power scaling unknown.")
end

NS.CompendiumRules[4]=function(base,id,race,raw)
  if base==399956 then base=1241582 elseif base==1316709 then base=1325756 end
  raw=raw or NS.CompendiumSpellData.get(id)
  local t,b,o,inputs={},{},{},{}
  local poised=NS.CompendiumSpellData.get(1328826)
  local boot=(finish[base] or base==1329283) and NS.CompendiumSpellData.get(1329285)
  if finish[base] then
    inputs={"combo"}
    rule(t,"ruthless","Ruthlessness",132122,"+20% chance of 1 point","refundChance",{20,40,60})
    rule(t,"relent","Relentless Strikes",132340,"+4% per combo point","energyChance",{4,8,12,16,20})
    local n=discount(raw,boot)
    if n then rule(b,"bootActive","Boot Knife",boot.icon,n.." Energy after Shank procs","costFlat",{n}) end
  end
  if base==2098 or base==1752 then
    rule(t,"aggression","Aggression",132275,"+10% damage","amountPct",{10,20,30})
  end
  if base==2098 or base==1325756 then
    rule(t,"coup","Coup de Grace",132292,"+7 / 13 / 20% damage","coup",{7,13,20})
  end
  if base==2098 then
    rule(t,"flawless","Flawless Execution",135345,"-15 Energy","costFlat",{-15})
  elseif base==408 then
    rule(t,"kidney","Improved Kidney Shot",132298,"+5% damage while stunned","kidney",{5,10})
  elseif base==1752 or base==16511 then
    rule(t,"efficient","Efficient Strikes",136189,"-3 / 5 Energy","costFlat",{-3,-5})
  elseif base==1943 then
    rule(t,"serrated","Serrated Blades",135315,"+10% bleed damage","amountPct",{10,20,30})
    rule(t,"splatter","Blood Splatter",132302,"+6 seconds","durationSec",{6})
  elseif base==5171 then
    rule(t,"slice","Improved Slice and Dice",132306,"+15% duration","durationPct",{15,30,45})
  elseif base==8647 then
    rule(t,"expose","Improved Expose Armor",132354,"-5 Energy, refund at 5","costFlat",{-5,-10},"refundExpose",{1,2})
  elseif base==1776 then
    rule(t,"gouge","Improved Gouge",132155,"+0.5 sec duration","durationSec",{.5,1,1.5})
  elseif base==2983 or base==5277 then
    rule(t,"endurance","Endurance",136205,"-30% cooldown","cooldownPct",{-30,-60})
    if base==2983 then rule(t,"sprint","Improved Sprint",132307,"50% chance to break slows and roots","sprint",{50,100}) end
  elseif base==1784 then
    rule(t,"camo","Camouflage",132320,"-2s cooldown, +5% speed","cooldownSec",{-2,-4,-6},"speed",{5,10,15})
    rule(t,"deception","Master of Deception",136129,"Stealth as if 1 level higher","deception",{1,2,3})
  elseif base==1329283 then
    rule(t,"flash","Flash of Steel",458731,"+3 Energy, -0.4s cooldown","cooldownSec",{-.4,-.8,-1.2,-1.6,-2},"flashEnergy",{3,6,9,12,15})
    rule(t,"bootKnife","Boot Knife",135342,"20% chance per point","bootChance",{20,40,60,80,100})
    rule(t,"venom","Venom",135341,"Boosts poisons after Shank","venom",{1})
  elseif base==1766 then
    -- Triggered silence 18425 lasts 2 s, separate from the school lockout.
    rule(t,"silence","Improved Kick",132219,"50% chance of 2 s silence","silence",{50,100})
  elseif base==6770 then
    -- Both ranks add one target. The speed effect (1329282) lasts 3 s.
    rule(t,"getaway","Quick Getaway",458797,"+1 target, +15 / 30% speed","getaway",{15,30})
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
  if base==703 or base==1943 then
    local hemo=NS.CompendiumSpellData.get(16511)
    local bonus=value(hemo,2)
    rule(b,"hemorrhage","Hemorrhage",hemo.icon,"+"..bonus.."% while maintained","hemorrhage",{bonus})
  end
  if base==703 or base==53 or base==8676 or base==1241582 then
    rule(t,"opportunity","Opportunity",132366,"+4% damage","amountPct",{4,8,12,16,20})
  end
  if base==8676 or base==703 or base==1833 then
    rule(t,"initiative","Initiative",136159,"33 / 67 / 100% for +1 point","initiative",{33,67,100})
  end
  if base==1241582 then
    inputs={"weaponMin","weaponMax","offMin","offMax"}
    rule(b,"poison","Poisoned target",132293,"+"..value(raw,3).."% damage","poisoned",{1})
  end
  if base==1241582 or base==1329283 then
    info(o,"Dual Wield Specialization",132147,"Enter off-hand damage after penalties and any +50% or +100% talent bonus.")
  end
  if daggerEffect[base] then
    local pct=value(raw,daggerEffect[base])
    rule(b,"dagger","Main-hand dagger",135641,pct.."% weapon damage","dagger",{pct})
  end
  if strike[base] then
    rule(b,"kidneyActive","Improved Kidney Shot",132298,"Target stunned · +5 / 10% damage","damagePct",{5,10})
  end
  -- The client identifies critical bonuses and proc chances, not the final
  -- critical hit multiplier. Keep them separate from normal-hit damage.
  if base==1752 or base==1776 or base==53 or base==1241582 or daggerEffect[base] then
    rule(t,"lethality","Lethality",132109,"+10% to critical damage bonus","lethality",{10,20})
  end
  if (coldStrike[base] and base~=2098) or daggerEffect[base] or base==1776 then
    rule(t,"sealFate","Seal Fate",136130,"33 / 66 / 100% for +1 on crit","sealFate",{33,66,100})
  end
  if (coldStrike[base] and base~=2098) or base==14278 then
    rule(b,"remorseless","Remorseless Attacks",132151,"+20 / 40% crit after a non-trivial kill","remorseless",{20,40})
  end
  if coldStrike[base] then
    local cold=NS.CompendiumSpellData.get(14177)
    rule(b,"coldBlood","Cold Blood",cold.icon,"+"..value(cold,0).."% critical chance","coldBlood",{value(cold,0)})
  end
  if base==8676 or base==703 then
    rule(b,"ghostly","Ghostly Strike",136136,"No Stealth required for the next cast","ghostly",{1})
  end
  local reduction=discount(raw,poised)
  if base==1328825 or reduction then
    rule(t,"composure","Composure",132296,"+5 Energy saved by Poised","saving",{5,10})
  end
  if reduction then
    b[#b+1]={id="poised",label="Poised",icon=poised.icon,max=1,effect=reduction.." Energy on your next ability",
      apply=function(m) m.costFlat=(m.costFlat or 0)+reduction-(m.saving or 0) end}
  end
  if base==703 or base==1943 or base==2098 then
    info(o,"Attack power",132292,"Attack power scaling is absent from the export. Baseline only.")
  end
  return {talents=t,modifiers=b,other=o,inputs=inputs,adjust=function(r,i,m,rank)
    local cp=math.min(5,math.max(1,math.floor(i.combo or 1)))
    if base==703 or base==1943 or base==2098 then physical(r,i,m,rank) end
    if m.refundChance then note(r,m.refundChance.."% chance to refund one combo point.") end
    if m.energyChance then note(r,m.energyChance*cp.."% chance to regain 25 Energy.") end
    if daggerEffect[base] or base==14251 then
      talentStrike(r,i,m,rank)
    elseif base==14177 or base==13877 or base==13750 or base==14183 or base==14185 then
      activeTalent(r,rank)
    elseif base==8647 and value(rank,0) then
      local n=math.abs((rank.effects[1].points_per_combo or 0)*cp)
      r.kind,r.base,r.total="Armor",tostring(n),tostring(n)
      r.summary="Reduces Armor by "..n.." at "..cp.." combo points."
      if cp==5 and m.refundExpose then note(r,"Refund "..m.refundExpose.." combo points at five.") end
    elseif base==408 then
      r.summary="Stun for "..r.total
      if m.kidney then r.summary=r.summary.." · +"..m.kidney.."% damage from your attacks and poisons" end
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
      r.summary="Ambush · "..r.total.." damage"..(m.ghostly and "" or " from stealth")
    elseif base==5171 then
      r.summary="+"..value(rank,1).."% melee speed for "..r.duration.." sec"
      r.kind,r.base,r.total="Duration",(6+3*cp).." s",r.duration.." s"
    elseif base==1328825 then
      local saving=math.abs(value(poised,0))
      r.kind,r.base,r.total="Energy",tostring(saving),tostring(saving+(m.saving or 0))
      r.summary="At full Energy out of combat, save "..r.total.." Energy on the next ability."
    elseif base==1329283 then
      -- The engine applies the weapon percentage and active racial effects.
      local gain=(value(rank,1) or 0)+(m.flashEnergy or 0)
      r.summary="Off-hand hit · restores "..gain.." Energy · cannot miss"
      for j,text in ipairs(r.notes) do
        if text:find("^Generates %d+ energy") then r.notes[j]="Generates "..gain.." energy" end
      end
      if m.bootChance and boot then
        note(r,m.bootChance.."% chance of "..value(boot,0).." combo points and "..math.abs(value(boot,2)).." Energy off the next finisher.")
      end
      if m.venom then
        local v=NS.CompendiumSpellData.get(1310703)
        if v then
          r.summary=r.summary.." · Venom "..(v.duration_ms/1000).." s"
          note(r,"+"..value(v,0).."% poison damage and +"..value(v,2).."% application chance.")
        end
      end
    elseif base==1784 then
      local penalty=value(rank,2) or 0
      r.kind,r.base,r.total="Speed",penalty.."%",(penalty+(m.speed or 0)).."%"
      r.summary="Stealth · "..r.total.." movement speed"
      for j,text in ipairs(r.notes) do
        if text:find("^Speed ") then r.notes[j]="Speed "..r.total end
      end
      if m.deception then
        r.summary=r.summary.." · as if "..m.deception..(m.deception==1 and " level" or " levels").." higher"
      end
    elseif base==2983 and m.sprint then
      r.summary=r.summary.." · "..m.sprint.."% chance to break slows and roots"
    elseif base==6770 then
      r.summary="Sap for up to "..r.total..(m.getaway and " · 2 targets · +"..m.getaway.."% speed for 3 s" or " · 1 target")
    elseif base==1725 then
      r.summary="Distract for "..r.total.." · Stealth detection "..(value(rank,1)/5).." level"
    elseif base==2094 then
      r.summary="Disorient up to "..(r.duration or 10).." s · damage breaks Blind"
    elseif base==1776 or base==1766 then
      r.summary=r.total.." damage · "..(base==1776 and "incapacitate " or "school lockout ")..(r.duration or "—").." s"
      if m.silence then r.summary=r.summary.." · "..m.silence.."% chance of 2 s silence" end
    elseif base==1856 then
      r.summary="Break movement impairments and enter improved Stealth"
      local linked=NS.CompendiumSpellData.get(rank.id==1856 and 11327 or 11329)
      if linked and linked.duration_ms then
        r.duration=linked.duration_ms/1000
        r.kind,r.base,r.total="Stealth",r.duration.." s",r.duration.." s"
        r.summary=r.summary.." for "..r.total
      end
    elseif base==1966 then
      r.summary="Threat "..r.total.." · no damage"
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
    if m.initiative then r.summary=r.summary.." · "..m.initiative.."% chance of +1 combo point" end
    if m.lethality then table.insert(r.notes,1,"Lethality +"..m.lethality.."% to the critical damage bonus.") end
    if m.sealFate then table.insert(r.notes,1,"Seal Fate · "..m.sealFate.."% chance of +1 point on a crit.") end
    if m.remorseless then table.insert(r.notes,1,"Remorseless Attacks +"..m.remorseless.."% crit for the next attack within 20 s.") end
    if m.ghostly then table.insert(r.notes,1,"Ghostly Strike allows this cast without Stealth.") end
    if m.coldBlood then table.insert(r.notes,1,"Cold Blood +"..m.coldBlood.."% crit · normal damage shown") end
  end}
end
