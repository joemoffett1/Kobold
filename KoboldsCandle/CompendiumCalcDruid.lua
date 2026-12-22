-- Forever Druid. Talent values from talent.jsonl tree 1089 (system 0),
-- matched to spell_text and spell_effect. Preview normal hits, not crits.
local NS=KoboldsCandleNS
local function set(...)
  local t={}
  for _,id in ipairs({...}) do t[id]=true end
  return t
end
local balance=set(339,2912,5176,8921,16914,24974)
local heal=set(740,774,5185,8936,1238214)
local melee=set(779,1822,3029,5221,6785,6808,9005,9492,1238069,1328616,1328618)
local cat=set(1822,3029,5221,6785,9005,9492,1328618)
local periodic=set(339,740,774,1822,8921,8936,9005,9492,16914,24974,1238214,1328616)
local swiftness=set(339,2637,2908,5176,5185,8936,20484,437138,1238214)
local ferocity=set(779,1822,3029,6808,1238069)
local savage=set(779,1822,3029,5221,6808)
local splendor={[8921]=3,[774]=3,[8936]=6,[24974]=2}
local function add(m,k,v) m[k]=(m[k] or 0)+v end
local function points(key,value)
  return function(m,n) add(m,key,type(value)=="table" and (value[n] or 0) or n*value) end
end
local function round(n) return math.floor(n+.5) end
-- Rank tooltip endpoints for one combo point. Raw variance rounds differently
-- at some ranks. Effect 1 adds per combo point, effect 2 is hundredths per Energy.
local bite={
  [1328618]={40,54},[22568]={62,82},[22827]={99,129},
  [22828]={152,202},[22829]={215,279},[31018]={245,321}
}
local function finisher(r,p,m,rank)
  local first=bite[rank.id]
  if not first or not rank.effects[2] then return end
  local shift=((p.combo or 1)-1)*rank.effects[1].points_per_combo
  local extra=(p.energy or 0)*rank.effects[2].base_points/100
  local a,b=first[1]+shift,first[2]+shift
  local factor=(1+(m.amountPct or 0)/100)*(1+(m.damagePct or 0)/100)
  local lo,hi=round((a+extra)*factor),round((b+extra)*factor)
  r.base,r.total=a.."–"..b,lo.."–"..hi
  r.delta,r.coeff=nil,nil
  r.numeric,r.kind=true,"Damage"
  r.summary="Bite for "..r.total.." before AP. Extra Energy contributes "..extra.." before bonuses."
  for i,note in ipairs(r.notes) do
    if note:find("^Damage ") then r.notes[i]="Damage "..r.total.." before attack power" end
  end
end

-- Spell descriptions reference separate channel damage records rather than
-- effect.trigger_spell. Channel amount per target, using child level caps.
local storm={[16914]=1278965,[17401]=1278968,[17402]=1278759}
local function hurricane(r,p,m,rank)
  local child=storm[rank.id] and NS.CompendiumSpellData.get(storm[rank.id])
  if not child then return end
  local e=child.effects[1]
  local level=p.level or child.base_level
  if (child.max_level or 0)>0 then level=math.min(level,child.max_level) end
  local amount=e.base_points+math.max(0,level-child.base_level)*e.points_per_level
  local ticks=math.floor((r.duration or 10))
  local power=(p.sp or 0)*e.sp_coefficient*(1+(m.powerPct or 0)/100)
  local tick=(amount+power)*(1+((m.amountPct or 0)+(m.periodicPct or 0))/100)*(1+(m.damagePct or 0)/100)
  r.base,r.total=tostring(round(amount)*ticks),tostring(round(tick)*ticks)
  r.numeric,r.kind,r.coeff,r.delta=true,"Damage","3% per tick",nil
  r.summary=ticks.." ticks per target. Channel to maintain."
end
local function pounce(r,p,m,rank)
  local trigger=rank.effects[2] and rank.effects[2].trigger_spell
  local child=trigger and NS.CompendiumSpellData.get(trigger)
  if not child then return end
  -- Brutal Impact extends the stun only, never the triggered bleed.
  local bleed=NS.CompendiumEngine.estimate(child,p,{periodicPct=m.periodicPct,
    amountPct=m.amountPct,damagePct=m.damagePct})
  r.numeric,r.kind,r.base,r.total=bleed.numeric,bleed.kind,bleed.base,bleed.total
  r.summary="Stun for "..r.duration.." s. Bleed for "..r.total.." over "..bleed.duration.." s."
end
-- Lacerate, SpellEffect 71542 index 1. Existing applications determine
-- the weapon hit. Do not include old bleeds or predict a refreshed duration.
local function lacerate(r,p,m,rank)
  local stacks=math.min(rank.max_stacks or 5,m.stacks or 0)
  local pct=20*stacks
  local lo,hi=p.weaponMin or 0,p.weaponMax or 0
  if lo==0 then lo=hi elseif hi==0 then hi=lo end
  local function range(ticks,mult)
    local a=tonumber(ticks)+round(math.min(lo,hi)*pct/100*mult)
    local b=tonumber(ticks)+round(math.max(lo,hi)*pct/100*mult)
    return a==b and tostring(a) or a.."–"..b
  end
  local bleed=r.total
  local factor=(1+(m.amountPct or 0)/100)*(1+(m.damagePct or 0)/100)
  r.base,r.total,r.delta=range(r.base,1),range(bleed,factor),nil
  r.summary=bleed.." bleed + "..pct.."% weapon damage · "..r.total.." total"
  r.notes[#r.notes+1]="One new bleed and the weapon hit. Prior applications excluded."
end

-- Bloom, trait 129578 / spell 1328621. A dispel can interrupt the
-- periodic heal before its last tick, so show that payout separately.
local function bloom(r,p,m)
  if not m.bloom then return end
  local spirit=p.spirit or 0
  r.notes[#r.notes+1]="Bloom · "..spirit.." at expiry or "..round(spirit/2).." on dispel."
  r.total=r.total:gsub("%d+",function(n) return tostring(tonumber(n)+spirit) end)
  r.summary="Healing "..r.total.." including "..spirit.." on expiry"
  r.delta=nil
end
local function regenerate(r,p)
  local rage=math.min(100,p.rage or 0)
  r.total,r.base,r.kind=rage.."%","1% / Rage","Healing"
  r.summary="Up to "..rage.."% health from "..rage.." Rage over 10 s, consuming up to 10 Rage/s."
end
-- Use the passive spells referenced by the form descriptions and both
-- resource fields from the resurrection effect ($s1 health, $q1 mana).
local utility=set(783,9634,5229,20484,437138,29166,8998,1328829)
local function utilityEffect(r,p,m,rank)
  local function amount(source,e)
    local level=p.level or source.base_level
    if (source.max_level or 0)>0 then level=math.min(level,source.max_level) end
    return e.base_points+math.max(0,level-source.base_level)*e.points_per_level
  end
  local name,first=rank.name,rank.effects[1]
  local kind,value,summary
  if rank.id==783 or rank.id==9634 then
    local form=NS.CompendiumSpellData.get(rank.id==783 and 5419 or 9635)
    if not form then return end
    local f=form.effects
    if rank.id==783 then
      kind,value="Speed","+"..f[1].base_points.."%"
      summary=value.." movement speed outdoors. Shifting removes movement impairments."
    else
      kind,value="Health","+"..amount(form,f[3])
      summary=value.." health, +"..amount(form,f[4]).." attack power, +"..f[1].base_points.."% armor from items."
    end
  elseif rank.id==5229 then
    local instant=rank.effects[2].base_points/10
    kind,value="Rage",tostring(instant+first.base_points)
    summary=instant.." Rage immediately and "..first.base_points.." more over "..r.duration.." s."
  elseif first.effect==329 then
    kind,value="Health",tostring(first.base_points)
    summary=name.." restores "..value.." health and "..first.misc_value.." mana."
  elseif rank.id==29166 then
    kind,value="Mana regen","+"..rank.effects[2].base_points.."%"
    summary=value.." mana regeneration. "..first.base_points.."% continues while casting."
  elseif first.effect==63 then
    kind,value="Threat",tostring(amount(rank,first))
    summary="Reduces threat by "..math.abs(tonumber(value)).." without dealing damage."
  elseif rank.id==1328829 then
    local passive=NS.CompendiumSpellData.get(1328827)
    if not passive then return end
    kind,value="Energy",tostring(passive.effects[1].base_points)
    summary="Next ability costs "..math.abs(tonumber(value)).." less Energy from full Energy out of combat."
  end
  if not kind then return end
  r.kind,r.base,r.total,r.summary=kind,value,value,summary
  for i=#r.notes,1,-1 do
    if r.notes[i]:find("^No supported amount") then table.remove(r.notes,i) end
  end
end
NS.CompendiumRules[11]=function(base)
  if base==1328617 then base=1328616 elseif base==1079 then base=9492 end
  local t,u,other={},{},{}
  local result={talents=t,modifiers=u,other=other}
  local function rule(list,id,label,icon,max,effect,apply)
    list[#list+1]={id=id,label=label,icon=icon,max=max,effect=effect,apply=apply}
  end
  local function note(label,icon,effect)
    other[#other+1]={label=label,icon=icon,effect=effect}
  end
  if balance[base] or melee[base] or heal[base] then
    if base~=5176 then
      rule(u,"clear","Clearcasting",136170,1,"Free cast",function(m,n) if n>0 then m.free=true end end)
    else note("Omen of Clarity",136017,"Wrath does not consume Clearcasting.") end
    if periodic[base] then
      rule(t,"genesis","Genesis",135730,5,"+2% periodic per point",points("periodicPct",2))
    end
    if not heal[base] or base==5185 or base==1238214 then
      local cast=heal[base]
      rule(t,"naturalist","Naturalist",136041,5,cast and "-0.1 s per point" or "+2% damage per point",
        points(cast and "castSec" or "amountPct",cast and -.1 or 2))
    end
  end
  if balance[base] then
    rule(t,"moonfury","Moonfury",136057,5,"+2% damage per point",points("amountPct",2))
    rule(t,"moonglow","Moonglow",136087,3,"-8/17/25% mana",points("costPct",{-8,-17,-25}))
    rule(u,"moonkin","Moonkin Form",136036,1,"+10% spell damage",points("amountPct",10))
    note("Vengeance",136075,"Increases critical damage only.")
  end
  if balance[base] or base==770 then
    rule(t,"reach","Nature's Reach",136065,2,"+10% range per point",points("rangePct",10))
  end
  if swiftness[base] then
    rule(u,"swift","Nature's Swiftness",136076,1,"Instant Nature spell",function(m,n) if n>0 then m.instant=true end end)
  end
  if swiftness[base] or base==2912 then
    rule(u,"grace","Nature's Grace",136062,1,"+10% cast speed after critical",points("hastePct",10))
  end
  if splendor[base] then
    rule(t,"splendor","Nature's Splendor",136061,1,"+"..splendor[base].." s duration",points("durationSec",splendor[base]))
  end
  if base==5176 or base==2912 then
    rule(t,"wrath","Improved Wrath",136006,5,base==5176 and "-0.1 s, -10% mana per point" or "-0.1 s per point",
      function(m,n) add(m,"castSec",-.1*n) if base==5176 then add(m,"costPct",-10*n) end end)
    if base==2912 then
      rule(u,"eclipse","Eclipse",236151,3,"After Wrath: -0.17/0.33/0.5 s",points("castSec",{-.17,-.33,-.5}))
      note("Improved Starfire",135753,"Adds a chance to stun, no cast time reduction in the current description.")
    end
  elseif base==8921 then
    rule(t,"moonfire","Improved Moonfire",136096,2,"+5% damage per point",points("amountPct",5))
  elseif base==339 then
    rule(t,"roots","Improved Entangling Roots",136100,3,"+25% damage per point",points("amountPct",25))
  elseif base==16914 then
    result.inputs={"sp"}
    result.adjust=hurricane
    note("Channel",136018,"Per-target estimate assumes every tick lands.")
  end
  if heal[base] then
    rule(t,"gift","Gift of Nature",136074,5,"+2% healing per point",points("amountPct",2))
    if base==5185 or base==740 then
      rule(t,"spirit","Tranquil Spirit",135900,5,"-2% mana per point",points("costPct",-2))
    end
    if base==740 then
      rule(t,"tranquility","Improved Tranquility",136107,2,"-30% cooldown per point",points("cooldownPct",-30))
    elseif base==774 then
      rule(t,"rejuvenation","Improved Rejuvenation",136081,3,"+5% healing per point",points("amountPct",5))
    elseif base==8936 then
      note("Improved Regrowth",136085,"Adds critical chance, excluded from normal healing.")
    elseif base==1238214 then
      note("Wild Growth",236153,"Healing per target is front-loaded. Individual ticks vary.")
    end
    if base==774 or base==8936 then
      result.inputs={"spirit"}
      result.adjust=bloom
      rule(t,"bloom","Bloom",134206,1,"+100% Spirit at expiry",points("bloom",1))
    end
  end
  if melee[base] then
    rule(u,"tear","Rend and Tear",132138,5,"Bleeding target: +3% per point",points("amountPct",3))
    if cat[base] then rule(u,"poised","Poised",132138,1,"From full Energy out of combat: -10",points("costFlat",-10)) end
    if ferocity[base] then
      rule(t,"ferocity","Ferocity",132190,5,"-1 cost per point",points("costFlat",-1))
    end
    if savage[base] then
      rule(t,"fury","Savage Fury",132141,2,"+5% damage per point",points("amountPct",5))
    end
    if base==5221 or base==1328616 then
      local v=base==5221 and -6 or -1
      rule(t,"shred","Shredding Attacks",136231,3,v.." cost per point",points("costFlat",v))
    end
    if base==779 then rule(t,"instinct","Feral Instinct",132089,3,"+10% damage per point",points("amountPct",10)) end
    if base==1328618 then
      result.inputs={"combo","energy"}
      result.adjust=finisher
      note("Attack Power",132127,"AP scaling is unconfirmed and excluded. Energy input is excess after cost.")
    elseif base==9492 then
      note("Rip",132152,"The export omits AP scaling. Estimate uses combo points and bleed ticks.")
    elseif base==1328616 then
      result.inputs={"weaponMin","weaponMax"}
      result.adjust=lacerate
      rule(u,"stacks","Existing stacks",132131,5,"+20% weapon damage per stack",points("stacks",1))
    end
  end
  if base==5211 or base==9005 then
    if base==9005 then result.adjust=pounce end
    rule(t,"brutal","Brutal Impact",132114,2,base==5211 and "+0.5 s stun, -15 s CD per point" or "+0.5 s stun per point",
      function(m,n) add(m,"durationSec",.5*n) if base==5211 then add(m,"cooldownSec",-15*n) end end)
  elseif base==783 or base==9634 then
    rule(t,"shape","Natural Shapeshifter",136116,3,"-10% mana per point",points("costPct",-10))
    if base==9634 then note("Furor",135881,"20% chance per point to gain Rage on shifting.") end
  elseif base==22842 then
    result.inputs={"rage"}
    result.adjust=regenerate
  end
  if utility[base] then result.adjust=utilityEffect end
  if #t+#u+#other>0 or result.adjust then return result end
end
