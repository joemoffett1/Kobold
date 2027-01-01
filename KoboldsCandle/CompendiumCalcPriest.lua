-- Forever Priest. Talent points from the client trait tree 1114.
-- Membership lists are spell_detail.family_mask intersected with each
-- spell_effect.class_mask. A triggered heal can differ from its parent.
local NS=KoboldsCandleNS
local function set(...)
  local t={}
  for _,id in ipairs({...}) do t[id]=true end
  return t
end
local agile=set(17,139,453,527,528,552,585,586,588,589,976,1243,1706,2944,6346,
  8122,10060,14752,14914,15286,15430,15473,15487,19261,19271,21562,27681,27683,1240826)
local fury=set(585,2054,2060,14914)
local efficient=set(2050,2054,2060,1240720,1240826)
local twin=set(139,589,2944,17311,19296,15430,1277371,1309595,1240720)
local healing=set(139,596,2050,2054,2060,2061,1277371)
local shadow=set(589,2944,8092,17311,1309595)
local holy=set(585,14914,15430,1240720)
-- Child IDs referenced by the rank descriptions in spell_text.
local nova={[15237]=23455,[15430]=23458,[15431]=23459,[27799]=27803,[27800]=27804,[27801]=27805}
local bolts={[402174]={402284,402289},[1240720]={1240727,1240723},[1240721]={1240730,1240724},[1316995]={1316993,1316991}}

local function add(m,k,n) m[k]=(m[k] or 0)+n end
local function points(r,x,e)
  local level=x.level or r.spell_level or 1
  if (r.max_level or 0)>0 then level=math.min(r.max_level,level) end
  return e.base_points+math.max(0,level-(r.base_level or level))*(e.points_per_level or 0)
end
local function round(n) return math.floor(n+.5) end
local function plus(k,values)
  return function(m,n) add(m,k,type(values)=="table" and values[n] or n*values) end
end
local function triggered(out,x,m,rank)
  local pair=bolts[rank.id]
  local healingMode=m.priestHeal
  local id=pair and pair[healingMode and 2 or 1] or (healingMode and nova[rank.id] or rank.id)
  local child=NS.CompendiumSpellData.get(id)
  if not child then return end
  local pct=(m.amountPct or 0)+(healingMode and (m.priestHealing or 0) or (m.priestHoly or 0))
  local z=NS.CompendiumEngine.estimate(child,x,{amountPct=pct,powerPct=m.powerPct,
    damagePct=not healingMode and m.damagePct or nil})
  if not z.numeric then return end
  out.numeric,out.kind,out.coeff,out.notes=true,z.kind,z.coeff,z.notes
  out.total,out.base,out.delta=z.total,z.base,z.delta
  if pair then
    -- Spell 402261 channels for 2 s at 1 s intervals plus an immediate bolt.
    out.duration=2
    local a,b=tonumber(z.base),tonumber(z.total)
    if a and b then
      out.base,out.total,out.delta=tostring(a*3),tostring(b*3),string.format("%+d",3*(b-a))
      out.coeff="19% per bolt"
    end
    out.summary=z.kind.." "..out.total.." · "..z.total.." per bolt"
  else out.summary=z.summary..(healingMode and " per party member" or " per enemy") end
end

-- SpellDescriptionVariables.csv (71542) row 1015 names both talents
-- in the priest healing multiplier. The learnable ranks have a dummy
-- effect, so expose the amount of one heal without assuming any jumps.
local function mending(out,x,m,r)
  local heal,jumps=r.effects[1],r.effects[2]
  local aura=NS.CompendiumSpellData.get(401877)
  local jump=NS.CompendiumSpellData.get(401880)
  local power=(x.heal or 0)*(1+(m.powerPct or 0)/100)
  local value=heal.base_points+power*heal.sp_coefficient
  value=value*(1+(m.priestTwin or 0)/100)*(1+(m.priestHealing or 0)/100)
  value=round(value*(1+(m.amountPct or 0)/100))
  out.kind,out.numeric,out.base,out.total="Per heal",true,tostring(heal.base_points),tostring(value)
  out.coeff=(100*heal.sp_coefficient).."% healing"
  out.delta=string.format("%+d",value-heal.base_points)
  out.duration=aura and aura.duration_ms and aura.duration_ms/1000
  out.summary=value.." per heal · Up to "..jumps.base_points.." jumps"
  out.notes={"Triggers on damage or non-periodic healing. Duration restarts after a jump.",
    "Estimated with Twin Disciplines and Spiritual Healing multiplied separately."}
  local radius=jump and jump.effects[1].radius
  if radius then out.notes[#out.notes+1]="Jump range "..radius.." yd." end
end

-- 1225139 specifies an increase relative to the previous tick.
-- Start with the engine's first tick so percentage bonuses apply once.
local function mindFlay(out,m,r)
  local first=r.effects[1]
  if not (m.flay and out.numeric and out.duration and first.period_ms>0) then return end
  local count=math.floor(out.duration*1000/first.period_ms)
  if count<2 or not tonumber(out.total) then return end
  local initial=tonumber(out.total)/count
  local total,ticks=0,{}
  for i=1,count do
    local tick=round(initial*(1+m.flay/100)^(i-1))
    total=total+tick
    ticks[i]=tostring(tick)
  end
  out.total=tostring(total)
  out.delta=string.format("%+d",total-tonumber(out.base))
  out.summary="Damage "..out.total.." · "..table.concat(ticks," + ")
  out.notes={"Full channel. Each tick scales from the previous tick. Server rounding unverified.",
    out.coeff and out.coeff.." spell power" or nil}
end

-- The client specifies healing as a fraction of actual damage. Applying
-- damage bonuses here would count them twice. Keep the per-hit result
-- fractional because the server's rounding of small hits is unknown.
local function embrace(out,x,r)
  local party=r.effects[1].base_points
  local self=party*(1+r.effects[2].base_points/100)
  local damage=x.shadowDamage or 0
  out.kind="Per ally"
  if damage>0 then
    out.numeric,out.total=true,tostring(damage*party/100)
    out.summary=out.total.." healing per party member · "..(damage*self/100).." for you"
    out.notes={"Before rounding and overhealing.",party.."% per party member · "..self.."% for you."}
  else
    out.total=party.."%"
    out.summary=party.."% of Shadow damage per party member · "..self.."% for you"
    out.notes={"Enter actual Shadow damage dealt."}
  end
  out.base=out.total
  out.notes[#out.notes+1]="Use one hit on the afflicted target, including damage bonuses."
end

NS.CompendiumRules[5]=function(base,id,race,raw)
  local t,m,o={},{},{}
  local mixed=base==15430 or base==1240720
  local function rule(list,key,label,icon,max,effect,apply)
    list[#list+1]={id=key,label=label,icon=icon,max=max,effect=effect,apply=apply}
  end
  local function info(label,icon,effect)
    o[#o+1]={label=label,icon=icon,effect=effect}
  end
  local function toggle(k)
    return function(mod,n) if n>0 then mod[k]=true end end
  end
  if base==17 then
    rule(t,"shield","Improved Power Word: Shield",135940,3,"+7 / 14 / 20% absorbed",plus("amountPct",{7,14,20}))
    rule(t,"ward","Soul Warding",135948,1,"-4s cooldown, -15% mana",function(mod,n)
      add(mod,"cooldownSec",-4*n) add(mod,"costPct",-15*n)
    end)
    info("Weakened Soul",135940,"Prevents another shield for 15s, independently of cooldown.")
  elseif base==139 then
    rule(t,"renew","Improved Renew",135953,3,"+5% healing per point",plus("amountPct",5))
  elseif base==589 then
    rule(t,"pain","Improved Shadow Word: Pain",136207,2,"+3s per point",plus("durationSec",3))
  elseif base==2944 then
    rule(t,"contagion","Devouring Contagion",252996,2,"-25% mana per point",plus("costPct",-25))
    info("Devouring Plague",raw.icon,"Also heals the caster for the damage dealt.")
  elseif base==8092 then
    rule(t,"blast","Improved Mind Blast",136224,5,"-0.5s cooldown per point",plus("cooldownSec",-.5))
  elseif base==8122 then
    rule(t,"scream","Improved Psychic Scream",136184,2,"-2s cooldown per point",plus("cooldownSec",-2))
  elseif base==8129 then
    rule(t,"burn","Improved Mana Burn",136170,2,"-0.5s cast per point",plus("castSec",-.5))
    info("Mana Burn",raw.icon,"Damage equals half the mana actually drained.")
  elseif base==10060 then
    info("Power Infusion",raw.icon,"Select a damage or healing spell and turn on Power Infusion under Modifiers.")
  elseif base==14751 then
    info("Inner Focus",raw.icon,"Turn on Inner Focus under Modifiers on your next spell to see the free cast.")
  elseif base==15286 then
    info("Spirit Tap",136188,"When the afflicted enemy dies, Spirit Tap can increase your Spirit.")
  elseif base==15473 then
    info("Shadowform",raw.icon,"Turn on Shadowform under Modifiers on a Shadow spell to preview its reduced cost.")
  elseif base==15487 then
    info("Shadow Focus",136126,"Improves your chance to hit. The preview assumes Silence lands.")
  elseif base==17311 then
    rule(t,"flay","Improved Mind Flay",136213,2,"+18 / 35% per successive tick",plus("flay",{18,35}))
  elseif base==1240826 then
    rule(t,"twin","Twin Disciplines",135969,5,"+1% per point",plus("priestTwin",1))
    rule(t,"spiritual","Spiritual Healing",136057,3,"+3 / 7 / 10% healing",plus("priestHealing",{3,7,10}))
    info("Prayer of Mending",135944,"Only one active target per caster. Each jump refreshes the duration.")
  elseif base==1309595 then
    info("Backlash",raw.icon,"If the target survives, lose 30% of maximum health.")
  elseif base==1277325 then
    info("Dark Sacrifice",raw.icon,"Mana gained also depends on Spirit.")
  elseif base==1277371 then
    info("Divine Grace",raw.icon,"Removes Weakened Soul. Cannot target yourself.")
  elseif base==2061 then
    info("Holy Binding",135883,"Healing another player can also heal you for 50%.")
  elseif base==588 then
    rule(t,"fire","Improved Inner Fire",135926,3,"+15% armor, +4 charges",plus("innerFire",1))
  end
  if mixed then
    rule(m,"friendly","Preview healing",135923,1,base==15430 and "Party heal instead of damage" or "Friendly target",toggle("priestHeal"))
    if base==15430 then
      rule(m,"nova","Holy Nova proc",135922,1,"Free cast after Holy Fire proc",toggle("free"))
    end
  end
  if healing[base] or mixed then
    rule(t,"spiritual","Spiritual Healing",136057,3,"+3 / 7 / 10% healing",
      plus(mixed and "priestHealing" or "amountPct",{3,7,10}))
  end
  if holy[base] then
    rule(t,"light","Searing Light",135973,2,"+2 / 5% Holy damage",
      plus(mixed and "priestHoly" or "amountPct",{2,5}))
  end
  if base==585 or base==14914 then
    rule(t,"reach","Holy Reach",135949,2,"+10% range per point",plus("rangePct",10))
  end
  if fury[base] then
    rule(t,"fury","Divine Fury",135971,5,"-0.1s cast per point",plus("castSec",-.1))
  end
  if efficient[base] then
    rule(t,"efficient","Improved Healing",135916,3,"-5% mana per point",plus("costPct",-5))
  end
  if shadow[base] then
    rule(t,"dark","Darkness",136223,5,"+2% damage per point",plus("amountPct",2))
    rule(t,"shadowReach","Shadow Reach",136130,2,"+10% range per point",plus("rangePct",10))
    rule(m,"weaving","Shadow Weaving",136123,5,"+2% per active stack",plus("amountPct",2))
    info("Vampiric Embrace",136230,"Enter the damage dealt on the Vampiric Embrace card to preview party healing.")
  end
  if raw.school_mask==32 and base~=1277325 and base~=15473 then
    local effect=shadow[base] and "-50% mana, +10% Shadow damage" or "-50% mana"
    rule(m,"shadowform","Shadowform",136200,1,effect,function(mod,n)
      add(mod,"costPct",-50*n)
      if shadow[base] then add(mod,"amountPct",10*n) end
    end)
  end
  if twin[base] then
    rule(t,"twin","Twin Disciplines",135969,5,"+1% per point",plus("amountPct",1))
  end
  if agile[base] then
    rule(t,"agility","Mental Agility",132156,3,"-3 / 7 / 10% mana",plus("costPct",{-3,-7,-10}))
  end
  if base~=1277325 and base~=1277371 and base~=14751 then
    rule(m,"focus","Inner Focus",135863,1,"Next cast costs no mana",toggle("free"))
  end
  if healing[base] or shadow[base] or holy[base] or base==19296 or base==1240826 then
    rule(m,"infusion","Power Infusion",135939,1,"+20% damage and healing",plus("amountPct",20))
    info("Spiritual Guidance",135977,"Include Spirit-derived power only once in the power field.")
  end
  local function adjust(out,x,mods,r)
    if mixed then
      triggered(out,x,mods,r)
    elseif base==14751 then
      local cost,crit=r.effects[1].base_points,r.effects[2].base_points
      out.kind,out.base,out.total="Mana",cost.."%",cost.."%"
      out.summary="Next spell costs no mana · +"..crit.."% critical chance"
      out.notes={"Only non-periodic spells that can crit gain critical chance.","Consumed by one cast."}
    elseif base==10060 then
      -- Effects 1–2 target the ally, 3–4 target the caster. Do not stack.
      local amount="+"..r.effects[2].base_points.."%"
      out.kind,out.base,out.total="Bonus",amount,amount
      out.summary=amount.." spell damage and healing for you and your target"
      out.notes={r.costs[1].cost_pct.."% of base mana","Applies to the priest and the target separately."}
    elseif base==15487 then
      -- The second duration in spell_text is a distinct interrupt effect.
      local interrupt=NS.CompendiumSpellData.get(1241057)
      out.kind="Silence"
      out.summary=out.total.." silence"
      if interrupt and interrupt.duration_ms then
        out.summary=out.summary.." · "..(interrupt.duration_ms/1000).." s interrupt"
      end
      out.notes={"Interrupts a spell already being cast."}
    elseif base==15286 then
      embrace(out,x,r)
    elseif base==15473 then
      local e=r.effects
      local damage="+"..e[2].base_points.."%"
      out.kind,out.base,out.total="Shadow",damage,damage
      out.summary=damage.." Shadow damage · "..e[4].base_points.."% Shadow mana cost · "..e[3].base_points.."% physical damage taken"
      out.notes={"Cannot cast healing spells in this form.",
        "+"..e[5].base_points.."% to the critical damage bonus of Shadow spells.",
        "Costs "..r.costs[1].cost_pct.."% of base mana to enter. Lasts until cancelled."}
    elseif base==1240826 then
      mending(out,x,mods,r)
    elseif base==17311 then
      mindFlay(out,mods,r)
    elseif base==527 or base==528 or base==2006 then
      local first=r.effects[1]
      local value=tostring(first.base_points)
      out.kind,out.base,out.total,out.numeric=base==2006 and "Health" or "Dispel",value,value,true
      out.summary=base==2006 and ("Revive with "..value.." health and "..first.misc_value.." mana")
        or base==528 and ("Diseases removed · "..value) or ("Magic effects dispelled · "..value)
      out.notes={out.summary}
    elseif base==8129 then
      local e=r.effects[1]
      local avg=points(r,x,e)
      local spread=e.base_points*(e.variance or 0)/2
      local lo,hi=round(avg-spread),round(avg+spread)
      local drain=lo.."–"..hi
      out.kind,out.base,out.total,out.numeric="Drain",drain,drain,true
      out.summary=drain.." mana · "..(lo/2).."–"..(hi/2).." damage at full drain"
      out.notes={"Deals half the mana actually drained in Shadow damage."}
    elseif base==1277325 and out.duration then
      local hp,mana=r.effects[1],r.effects[2]
      local lost=round(points(r,x,hp))*math.floor(out.duration*1000/hp.period_ms)
      local gain=round(points(r,x,mana))*math.floor(out.duration*1000/mana.period_ms)
      local spirit=x.spirit or 0
      out.kind,out.base,out.total,out.numeric="Mana",tostring(gain),tostring(gain+spirit),true
      out.delta=tostring(spirit)
      out.summary=lost.." health for "..out.total.." mana"
      out.notes={"Total assumes a full channel. Spirit is added once."}
    elseif base==588 then
      local e=r.effects[1]
      if e and e.aura==674 then
        local n=mods.innerFire or 0
        local armor=math.floor(e.base_points*(1+.15*n)+.5)
        out.kind,out.base,out.total,out.numeric="Armor",tostring(e.base_points),tostring(armor),true
        out.summary=armor.." armor · "..((r.proc_charges or 20)+4*n).." charges"
        out.notes={out.summary}
      end
    elseif base==17 then
      out.notes[#out.notes+1]="Weakened Soul lasts 15 seconds."
    end
  end
  return {talents=t,modifiers=m,other=o,inputs=mixed and {"sp","heal"} or base==1277325 and {"spirit"}
    or base==1240826 and {"heal"} or base==15286 and {"shadowDamage"} or {},adjust=adjust}
end
