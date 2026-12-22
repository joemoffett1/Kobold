-- Forever Warrior. Talent ranks are trait tree 1117 in kobold-db/out/rows/talent.jsonl.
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
local offense={}
for _,id in ipairs({72,78,676,694,772,845,1160,1161,1680,1715,5246,5308,6343,6552,6572,7384,7405,20616,21551,23892,23923,1240193}) do offense[id]=true end
local shouts={[1160]=true,[1161]=true,[5246]=true,[6673]=true}
local physical={}
for _,id in ipairs({72,78,694,772,845,1680,1715,5308,6343,6552,6572,7384,20616,21551,23892,23923,402927,1240193}) do physical[id]=true end
local wish=talent("deathWish","Death Wish",136146,1,"+20% Physical damage while active",boost("amountPct",20))
local stacks=talent("sunderStacks","Existing stacks",132363,4,"Stacks already on this target",boost("stacks",1))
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
  [18499]={"Berserker Rage","Immune to Fear and Incapacitate. Grants extra Rage when hit."},
  [20230]={"Retaliation","Up to 30 counterattacks. Attacks from behind excluded."},
  [21551]={"Mortal Strike","150% weapon damage plus the rank bonus. Reduces healing received by 50%."},
  [23923]={"Shield Slam","Also has a 50% chance to dispel one magic effect."},
  [402927]={"Victory Rush","Available for 20 s after killing a non-trivial enemy."},
  [1240193]={"Improved Slam","Also shortens the global cooldown and preserves melee swings.",132340}
}
local extras={[5308]={"rage"},[6572]={"ap"},[23892]={"ap"},[402927]={"ap"},[23923]={"block"}}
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
    -- 71542 SpellEffect 1378984/5/6/8: effect 31, index 2. Supply the
    -- missing row without changing the cached spell or doubling future data.
    if not effect(r,2) then
      local rank={}
      for k,v in pairs(r) do rank[k]=v end
      rank.effects={e,second,{index=2,effect=31,base_points=150}}
      for k,v in pairs(NS.CompendiumEngine.estimate(rank,input,m)) do o[k]=v end
    end
    o.coeff="150% weapon"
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
    result(o,"Damage",a,(a+ap*ratio/100)*mult,
      base==23892 and "Also increases movement speed by 10%." or "Also heals for 10% of maximum health.")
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
  if physical[base] then t.modifiers[1]=wish end
  if base==6572 then
    t.modifiers[#t.modifiers+1]=talent("defensive","Defensive Stance",132341,1,
      "22.5% AP instead of 25%",function(m,n) m.defensive=n>0 end)
  end
  if base==7405 then t.modifiers[1]=stacks end
  local h=hints[base]
  if h then t.other[1]={label=h[1],effect=h[2],icon=h[3] or raw and raw.icon} end
  t.adjust=function(o,input,m,r) adjust(base,o,input,m,r) end
  return t
end
