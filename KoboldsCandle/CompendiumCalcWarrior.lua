-- Forever Warrior. Talent ranks come from trait tree 1117 in the current DB.
-- Units and conditions come from spell_text, spell_effect and spell_detail, not
-- from live tooltips which may already include the player's talents.
local NS=KoboldsCandleNS
local function boost(field,values)
  return function(m,n)
    local value=type(values)=="table" and (values[n] or 0) or values*n
    m[field]=(m[field] or 0)+value
  end
end
local function talent(id,label,icon,max,effect,apply)
  return {id=id,label=label,icon=icon,max=max,effect=effect,apply=apply}
end
local improve={
  [72]=talent("bash","Improved Shield Bash",132357,2,"+50% silence chance",boost("silence",50)),
  [78]=talent("heroic","Improved Heroic Strike",132282,3,"-1 Rage per point",boost("costFlat",-1)),
  [100]=talent("charge","Improved Charge",132337,2,"+3 Rage per point",boost("rageGain",3)),
  [676]=talent("disarm","Improved Disarm",132343,3,"-7/13/20 s cooldown",boost("cooldownSec",{-7,-13,-20})),
  [772]=talent("rend","Improved Rend",132155,3,"+12/23/35% bleed",boost("amountPct",{12,23,35})),
  [871]=talent("wall","Improved Shield Wall",132362,2,"-330 s per point",boost("cooldownSec",-330)),
  [1715]=talent("hamstring","Improved Hamstring",132316,3,"+5% immobilize chance",boost("immobilize",5)),
  [1680]=talent("whirl","Improved Whirlwind",132369,2,"Closest foe, +15%, -1 s",function(m,n)
    boost("amountPct",15)(m,n) boost("cooldownSec",-1)(m,n)
  end),
  [2687]=talent("bloodrage","Improved Bloodrage",132277,2,"+25% Rage per point",boost("bloodPct",25)),
  [5308]=talent("execute","Improved Execute",135358,2,"-3/5 Rage",boost("costFlat",{-3,-5})),
  [6343]=talent("clap","Improved Thunder Clap",132326,3,"-2 Rage per point",boost("costFlat",-2)),
  [6572]=talent("revenge","Improved Revenge",132353,3,"+20% per point",boost("amountPct",20)),
  [7384]=talent("overpower","Improved Overpower",135275,2,"+25% crit per point",boost("critical",25)),
  [7405]=talent("sunder","Improved Sunder Armor",132363,3,"-1 Rage per point",boost("costFlat",-1)),
  [18499]=talent("berserk","Improved Berserker Rage",136009,2,"+5 Rage, 50% snare break",boost("berserk",1)),
  [20616]=talent("intercept","Improved Intercept",132307,2,"-5 s per point",boost("cooldownSec",-5)),
  [1240193]=talent("slam","Improved Slam",132340,2,"-0.25 s cast, -2.5 s CD",function(m,n)
    boost("castSec",-.25)(m,n) boost("cooldownSec",-2.5)(m,n)
  end),
  [1310185]=talent("tactical","Improved Tactical Mastery",136031,3,"Retain +5 Rage per point",boost("rageGain",5))
}
-- 29787 and 12321: spell_effect.class_mask intersected with Warrior
-- spell_detail.family_mask. Flat Rage costs are stored in tenths in the client.
local focused=talent("focused","Focused Rage",132345,3,"-1 Rage per point",boost("costFlat",-1))
local voice=talent("voice","Booming Voice",136075,5,"-5% Rage, +10% area",boost("costPct",-5))
-- Piercing Howl matches Booming Voice's cost mask, but not its area mask.
local howlVoice=talent("voice","Booming Voice",136075,5,"-5% Rage per point",boost("costPct",-5))
local offense={}
for _,id in ipairs({72,78,676,694,772,845,1160,1161,1680,1715,5246,5308,6343,6552,6572,7384,7405,12292,12323,12328,12809,20616,21551,23892,23923,1240193}) do offense[id]=true end
local shouts={[1160]=true,[1161]=true,[5246]=true,[6673]=true}
local physical={}
for _,id in ipairs({72,78,694,772,845,1680,1715,5308,6343,6552,6572,7384,20616,21551,23892,23923,402927,1240193,1310222}) do physical[id]=true end
local wish=talent("deathWish","Death Wish",136146,1,"+20% Physical damage while active",boost("amountPct",20))
-- Trait 12317. Select an active proc, without averaging its chance into a hit.
-- EV-0304 records a single aura, so the critical and normal versions never add.
local enrage=talent("enrage","Enrage",136224,5,"Active after damage, +2% per point",function(m,n)
  m.enrage=n
  boost("amountPct",2)(m,n)
end)
local enrageCrit=talent("enrageCrit","Critical hit taken",136224,1,"Use +5% per active Enrage point instead",function(m,n)
  if n>0 and m.enrage then boost("amountPct",5-2)(m,m.enrage) end
end)
local stacks=talent("sunderStacks","Existing stacks",132363,4,"Stacks already on this target",boost("stacks",1))
local spearTarget=talent("spearTarget","Bonus target",135124,1,"Giant, Dragonkin, mounted or Physical absorb",boost("spearTarget",1))
-- Item 278258, effect 1306686 index 2 intersects the melee range families
-- below. Index 3 instead expands Whirlwind's radius. Set 2103, effect 1301722
-- index 0 reduces Last Stand's cooldown by 60,000 ms.
local melee={}
for _,id in ipairs({72,78,676,694,772,845,1715,5308,6552,6572,7384,7405,12809,21551,23892,23923,402927,1240193,1310222}) do melee[id]=true end
local helm=talent("colossus","Greathelm of the Colossus",133069,1,"+1 yd melee range",boost("rangeYd",1))
local whirlHelm=talent("colossus","Greathelm of the Colossus",133069,1,"+1 yd radius",boost("whirlRadius",1))
local glory=talent("glory","Battleplate of Glory",7699248,1,"5 pieces, -60 s cooldown",boost("cooldownSec",-60))
local hints={
  [72]={"Shield Bash","Interrupts spellcasting. Silence chance is a separate talent.",132357},
  [100]={"Charge","Out of combat only. Stuns for 1 s.",132337},
  [355]={"Taunt","No effect on an enemy already attacking you."},
  [694]={"Mocking Blow","Forces the enemy to attack you for the effect duration."},
  [845]={"Cleave","Damage per enemy. Also strikes a nearby enemy."},
  [1161]={"Challenging Shout","Forces nearby enemies to attack you."},
  [1680]={"Whirlwind","Closest target only. Enter combined weapon damage for both hands."},
  [1719]={"Recklessness","Fear immunity and +20% damage taken."},
  [2457]={"Battle Stance","Balanced stance for combat."},
  [2565]={"Shield Block","The bonus ends after two blocks."},
  [5246]={"Intimidating Shout","The main target cowers. Nearby enemies flee."},
  [5308]={"Execute","Requires a target at or below 20% health.",135358},
  [6552]={"Pummel","Interrupts casting and locks the interrupted school."},
  [6572]={"Revenge","Requires a block, dodge or parry. Select Defensive Stance for its lower AP coefficient."},
  [7384]={"Overpower","After a dodge. Normal hit shown.",135275},
  [12292]={"Extra attacks","Each charge needs a melee attack and a second opponent nearby. No fixed amount of damage is assumed."},
  [12323]={"Daze","Booming Voice reduces the Rage cost. The radius stays at 10 yards."},
  [12328]={"Death Wish","While active, the damage bonus applies only to Physical attacks. You take more damage from all schools."},
  [12809]={"Concussion Blow","A single-target stun. The spell has no direct damage effect."},
  [12975]={"Temporary health","Enter your maximum health before Last Stand. The extra health is lost when the effect expires."},
  [18499]={"Berserker Rage","Immune to Fear and Incapacitate. Grants extra Rage when hit."},
  [20230]={"Retaliation","Up to 30 counterattacks. Attacks from behind excluded."},
  [21551]={"Mortal Strike","150% weapon damage plus the rank bonus. Reduces healing received by 50%."},
  [23923]={"Shield Slam","Also has a 50% chance to dispel one magic effect."},
  [402927]={"Victory Rush","Available for 20 s after killing a non-trivial enemy."},
  [1240193]={"Improved Slam","Also shortens the global cooldown and preserves melee swings.",132340},
  [1310222]={"Spearing Strike","Dismounts mounted targets. The bonus applies once per eligible target. The preview excludes critical strikes."},
  [1329555]={"Reckless Swings","Consumes base health. Extra Rage requires melee attacks before the effect expires."}
}
local extras={[5308]={"rage"},[6572]={"ap"},[23892]={"ap"},[402927]={"ap","maxHealth"},[23923]={"block"},
  [12975]={"maxHealth"},[1329555]={"baseHealth"},[2687]={"baseHealth"}}
local function effect(rank,index)
  for _,e in ipairs(rank.effects or {}) do if e.index==index then return e end end
end
local function result(o,kind,base,total,summary)
  total=math.floor(total+.5)
  o.base,o.total,o.kind,o.summary=tostring(base),tostring(total),kind,summary
  o.delta=total>base and "+"..(total-base) or tostring(total-base)
  o.numeric=true
  for i=#o.notes,1,-1 do
    if o.notes[i]:find("^No supported amount") then table.remove(o.notes,i) end
  end
end
local function healthCost(o,input,r)
  -- Power type -2 uses base health for cost_pct. Maximum health includes
  -- gear and Stamina and is a separate input for Last Stand.
  local c=r.costs and r.costs[1]
  if c and c.power_type==-2 and (c.cost_pct or 0)>0 and (input.baseHealth or 0)>0 then
    o.cost=math.floor(input.baseHealth*c.cost_pct/100+.5)
    o.baseCost=o.cost
  end
end
local function adjust(base,o,input,m,r)
  local e=effect(r,0)
  local second=effect(r,1)
  if not e then return end
  local a,b=e.base_points,second and second.base_points
  local mult=(1+(m.amountPct or 0)/100)*(1+(m.damagePct or 0)/100)
  if base==72 and m.silence then
    o.summary=o.summary..". "..m.silence.."% chance to silence for 3 s."
  elseif base==1715 and m.immobilize then
    o.summary=o.summary..". "..m.immobilize.."% chance to immobilize for 5 s."
  elseif base==7384 and m.critical then
    o.summary=o.summary..". +"..m.critical.."% critical chance."
  elseif base==1680 and (e.radius or e.radius_2) then
    local radius=(e.radius or e.radius_2)+(m.whirlRadius or 0)
    o.summary=o.summary.." within "..radius.." yd. Closest target shown."
  elseif base==6572 then
    -- dbc-game-71542/SpellDescriptionVariables.csv 1024 references stance
    -- 71 and Improved Revenge 12797. The latter is already in amountPct.
    local pct=m.defensive and 22.5 or 25
    local mods={}
    for k,v in pairs(m) do mods[k]=v end
    mods.amountFlat=(mods.amountFlat or 0)+(input.ap or 0)*(1+(m.powerPct or 0)/100)*pct/100
    for k,v in pairs(NS.CompendiumEngine.estimate(r,input,mods)) do o[k]=v end
    o.coeff=pct.."% AP"
    o.summary=o.summary.." after a block, dodge or parry."
  elseif base==21551 then
    -- The engine already applies the weapon multiplier at effect index 2.
    local weapon=effect(r,2)
    if weapon and weapon.effect==31 then o.coeff=weapon.base_points.."% weapon" end
  elseif base==1310222 then
    -- Spearing Strike adds $s2*$s3 percent of weapon damage once. Applying
    -- the factor before the engine rounds keeps fractional swings intact.
    local bonus,gain=effect(r,2),effect(r,3)
    if not (b and bonus and gain) then return end
    local scale=1+(m.spearTarget or 0)*bonus.base_points
    if scale~=1 then
      local mods={}
      for k,v in pairs(m) do mods[k]=v end
      mods.damagePct=(100+(m.damagePct or 0))*scale-100
      for k,v in pairs(NS.CompendiumEngine.estimate(r,input,mods)) do o[k]=v end
    end
    o.coeff=b*scale.."% weapon"
    if o.numeric then o.summary="Damage "..o.total.." and +"..gain.base_points/10 .." Rage."
    else o.summary="+"..gain.base_points/10 .." Rage. Enter weapon damage to estimate this hit." end
    if scale~=1 then o.notes[#o.notes+1]="Eligible target adds "..b*bonus.base_points.."% weapon damage." end
  elseif base==12292 and (r.proc_charges or 0)>0 then
    o.kind,o.base,o.total="Charges",tostring(r.proc_charges),tostring(r.proc_charges)
    o.summary="Your next "..o.total.." melee attacks also strike a nearby enemy."
  elseif base==12323 and o.duration then
    local radius=e.radius_2 or e.radius
    local where=radius and " within "..radius.." yd" or ""
    o.summary="Dazes enemies"..where..", reducing speed by "..math.abs(a).."% for "..o.duration.." s."
  elseif base==12328 then
    local taken=effect(r,2)
    if taken then
      o.summary="+"..a.."% Physical damage, Fear immunity and +"..taken.base_points.."% damage taken."
    end
  elseif base==12809 and o.duration then
    o.kind,o.summary="Stun","Stuns the target for "..o.duration.." s."
  elseif base==12975 then
    -- The button (12975) is a dummy effect. Its tooltip points to aura
    -- 12976 for both percentage and duration.
    local child=NS.CompendiumSpellData.get(12976)
    local aura=child and effect(child,0)
    if not (aura and child.duration_ms) then return end
    local pct=aura.base_points
    o.duration=child.duration_ms/1000
    local summary="Gain "..pct.."% of maximum health for "..o.duration.." s, then lose it."
    if (input.maxHealth or 0)>0 then
      local hp=math.floor(input.maxHealth*pct/100+.5)
      result(o,"Health",hp,hp,"Gain "..hp.." health for "..o.duration.." s, then lose it.")
    else
      o.kind,o.base,o.total,o.summary="Health","+"..pct.."%","+"..pct.."%",summary
      o.notes={}
    end
    o.coeff=pct.."% max health"
  elseif base==1329555 then
    healthCost(o,input,r)
    local child=e.trigger_spell and NS.CompendiumSpellData.get(e.trigger_spell)
    local gain=child and effect(child,0)
    local divisor=child and effect(child,1)
    if not (gain and divisor and divisor.base_points>0 and (r.proc_charges or 0)>0) then return end
    local each=gain.base_points/10/divisor.base_points
    local maximum=each*r.proc_charges
    result(o,"Max Rage",maximum,maximum,"+"..each.." Rage per melee attack, up to "..maximum.." from "..r.proc_charges.." attacks.")
  elseif base==5308 then
    -- Execute's $*10;F1 references effect 0's chain_amplitude in tenths of Rage.
    if not e.chain_amplitude or not o.cost then return end
    local rage=math.min(100,math.max(0,input.rage or 0))
    local per=10*e.chain_amplitude
    local extra=math.max(0,rage-o.cost)
    o.coeff=per.." per Rage"
    result(o,"Damage",a,(a+extra*per)*mult,
      extra.." extra Rage at "..per.." damage each. Target at 20% health or less.")
    if rage<o.cost then
      o.total,o.delta,o.numeric="—",nil,false
      o.summary="Needs "..o.cost.." Rage. Target at 20% health or less."
    end
  elseif base==23923 and (input.block or 0)>0 then
    -- Add Block Value to the damage roll before applying physical bonuses.
    local mods={}
    for k,v in pairs(m) do mods[k]=v end
    mods.amountFlat=(m.amountFlat or 0)+input.block
    for k,v in pairs(NS.CompendiumEngine.estimate(r,input,mods)) do o[k]=v end
    o.coeff="100% Block Value"
  elseif base==23892 or base==402927 then
    local ratio=base==23892 and b or (effect(r,2) or {}).base_points
    if not ratio then return end
    o.coeff=ratio.."% AP"
    local ap=(input.ap or 0)*(1+(m.powerPct or 0)/100)
    local extra
    if base==23892 then
      extra="+"..effect(r,2).base_points.."% movement speed."
    elseif (input.maxHealth or 0)>0 then
      extra="Heals for "..math.floor(input.maxHealth*b/100+.5).." health."
    else extra="Heals for "..b.."% of maximum health." end
    result(o,"Damage",a,(a+ap*ratio/100)*mult,extra)
    o.summary="Damage "..o.total..". "..extra
  elseif base==1719 then
    o.kind,o.base,o.total="Crit",a.."%",a.."%"
    o.summary="+"..a.."% critical chance. Immune to Fear. +"..b.."% damage taken."
  elseif base==5246 and o.duration then
    o.kind,o.base,o.total="Fear",o.duration.." s",o.duration.." s"
    o.summary="The target cowers and nearby enemies flee for "..o.duration.." s."
  elseif base==100 and b then
    o.duration=1
    result(o,"Rage",b/10,b/10+(m.rageGain or 0),"Generates Rage and stuns for 1 s. Out of combat only.")
  elseif base==1310185 then
    result(o,"Rage",a,a+(m.rageGain or 0),"Maximum Rage retained when changing stance.")
  elseif base==2687 then
    -- Trigger 29131 generates another 10 tenths of Rage per second for 10 s.
    healthCost(o,input,r)
    local gain=1+(m.bloodPct or 0)/100
    o.duration=10
    result(o,"Rage",a/10+10,(a/10+10)*gain,a/10*gain.." Rage immediately and "..10*gain.." more over 10 s.")
  elseif base==18499 then
    local n=m.berserk or 0
    result(o,"Rage",0,n*5,"Fear and Incapacitate immunity. "..(n*50).."% chance to break movement effects.")
  elseif base==7405 then
    local n=1+(m.stacks or 0)
    result(o,"Armor lost",-a,-a*n,"Armor reduction at "..n.." of 5 stacks.")
  elseif base==20616 then
    local damage=second and ({[20253]=25,[20614]=45,[20615]=65})[second.trigger_spell]
    if damage then
      o.duration=3
      result(o,"Damage",damage,damage*mult,"Charges the target and stuns for 3 s.")
    end
  end
end
NS.CompendiumRules[1]=function(base,id,race,raw)
  local t={talents={},modifiers={},other={},inputs=extras[base] or {}}
  if improve[base] then t.talents[1]=improve[base] end
  if offense[base] then t.talents[#t.talents+1]=focused end
  if shouts[base] then t.talents[#t.talents+1]=voice end
  if base==12323 then t.talents[#t.talents+1]=howlVoice end
  if base==1310222 then t.modifiers[1]=spearTarget end
  if base==12975 then t.modifiers[1]=glory end
  if physical[base] then t.modifiers[#t.modifiers+1]=wish end
  if base==6572 then
    t.modifiers[#t.modifiers+1]=talent("defensive","Defensive Stance",132341,1,
      "22.5% AP instead of 25%",function(m,n) m.defensive=n>0 end)
  end
  if base==7405 then t.modifiers[1]=stacks end
  if melee[base] then t.modifiers[#t.modifiers+1]=helm end
  if base==1680 then t.modifiers[#t.modifiers+1]=whirlHelm end
  local h=hints[base]
  if h then t.other[1]={label=h[1],effect=h[2],icon=h[3] or raw and raw.icon} end
  if physical[base] then
    t.modifiers[#t.modifiers+1]=enrage
    t.modifiers[#t.modifiers+1]=enrageCrit
    t.other[#t.other+1]={label="Enrage triggers",icon=136224,
      effect="The tooltip lists a 30% chance after damage. Select the active effect. A critical hit grants the stronger version."}
  end
  if base==1680 then
    t.other[#t.other+1]={label="Dual Wield Specialization",icon=132147,
      effect="Each point adds 5% off-hand damage and 10% off-hand Rage. Include the damage bonus in the combined weapon input."}
  end
  t.adjust=function(o,input,m,r) adjust(base,o,input,m,r) end
  return t
end
