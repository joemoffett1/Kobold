-- Warlock. Values and caps from kobold-db/out/rows/talent.jsonl tree 1116.
-- Spell groups checked against spell_detail family masks, spell_effect
-- (notably 18218, 17917, 17778, 17927) and the matching spell_text.
local NS=KoboldsCandleNS
local function set(...)
  local ids={}
  for _,id in ipairs({...}) do ids[id]=true end
  return ids
end
local affliction=set(172,603,689,702,704,980,1120,1714,5138,5782,6789,18223,18879,440892,1316697)
local destruction=set(348,686,1949,5676,5740,6353,18867,1293812,1293818)
local shadow=set(172,603,686,689,980,1120,6789,18867,18879,1316697)
local fire=set(348,1949,5676,5740,6353,1293812,1293818)
local bane=set(348,686,6353,1293812)
local nightfall=set(172,689,1120,1316697)
local utility={
  [126]="Scout through a fragile summoned eye.",[132]="Grant a friendly target invisibility detection.",
  [698]="Two party members must assist with the summon.",
  [710]="One Demon or Elemental at a time. Banished targets are invulnerable.",
  [1098]="Repeated attempts make the demon harder to control.",
  [5484]="Nearby enemies flee. Damage can break fear.",[5500]="Track nearby demons until cancelled.",
  [5697]="The target can breathe underwater.",[5782]="Damage can interrupt fear.",
  [6229]="Absorbs Shadow damage only.",[18540]="Requires four helpers and sacrifices a random participant.",
  [437169]="Requires two helpers to create the summoning portal.",
  [603]="Cannot target players. A killing blow may summon a Doomguard.",
  [980]="Damage ramps up. The table estimates the full duration.",
  [1120]="A non-trivial target killed by this spell grants a Soul Shard.",
  [18867]="Eligible kills during the effect grant a Soul Shard.",
  [1293818]="Requires your Immolate and normally consumes it.",
  [1316697]="Corruption, Siphon Life and Bane of Agony tick twice as fast. Their damage is separate.",
  [1225228]="Enter damage dealt to other targets, including periodic hits. One Havoc target at a time.",
  [18788]="Lasts two hours. Demonic Pact keeps the effect if you summon a different demon.",
  [18708]="Applies to the next Imp, Voidwalker, Succubus, Incubus or Felhunter summon.",
  [19028]="Requires an active demon. The shared damage and damage bonus end with the demon."
}
local function add(m,k,v) m[k]=(m[k] or 0)+v end
local function linear(key,step)
  return function(m,n) add(m,key,step*n) end
end
local function round(n) return math.floor(n+.5) end
local function points(r,e,x)
  local level=x.level or r.level or r.spell_level or 1
  if (r.max_level or 0)>0 then level=math.min(level,r.max_level) end
  return e.base_points+(e.points_per_level or 0)*math.max(0,level-(r.base_level or level))
end
local function amount(o,kind,a,b,summary)
  o.base,o.total,o.kind,o.numeric=tostring(a),tostring(b),kind,true
  o.delta=(b>a and "+" or "")..(b-a)
  o.summary=summary or kind.." "..b
  o.notes={o.summary}
end
local function referenced(rank)
  local id=(rank.description or ""):match("%$(%d+)[ms]")
  return id and NS.CompendiumSpellData.get(tonumber(id))
end
local function effect(id)
  return NS.CompendiumSpellData.get(id).effects[1].base_points
end
local function utilityValue(o,kind,value,summary)
  o.kind,o.numeric,o.base,o.total,o.summary=kind,false,value,value,summary
  o.notes[#o.notes+1]=summary
end

-- Scripted effects, mixed recipients and tooltip-linked damage. Keep the
-- caster's health loss separate from damage to enemies and healing to pets.
local function special(base,o,x,m,r)
  local e=r.effects or {}
  local first=e[1]
  if not first then return end
  local factor=1+(m.amountPct or 0)/100
  if base==1316697 then
    o.notes[#o.notes+1]="Channel damage only. Active effects tick "..e[2].base_points.."% faster."
  elseif base==18223 then
    local slow=math.abs(first.base_points)
    local boosted=slow+(m.exhaustion or 0)
    for i=#o.notes,1,-1 do
      if o.notes[i]:find("^Speed ") then table.remove(o.notes,i) end
    end
    utilityValue(o,"Slow",boosted.."%","Slows movement by "..boosted.."% for "..o.duration.." s.")
    o.base=slow.."%"
    if boosted~=slow then o.delta="+"..(boosted-slow).."%" end
  elseif base==18288 then
    utilityValue(o,"Amplify",first.base_points.."% / "..math.abs(e[2].base_points).."%",
      "Weakness or Agony +"..first.base_points.."% · Exhaustion +"..math.abs(e[2].base_points).." points.")
  elseif base==18708 then
    local seconds=math.abs(first.base_points)/1000
    utilityValue(o,"Cast time","−"..seconds.." s","Next summon costs "..math.abs(e[2].base_points).."% less mana and casts "..seconds.." s faster.")
  elseif base==18788 then
    utilityValue(o,"Damage","+"..effect(18789).."%","Imp +"..effect(18789).."% Shadow · Succubus or Incubus +"..effect(18791).."% Fire.")
    o.notes[#o.notes+1]="Voidwalker restores "..effect(18792).."% mana or Felhunter restores "..effect(18790).."% health every 4 s."
  elseif base==19028 then
    utilityValue(o,"Redirect",effect(18814).."%",effect(18814).."% damage redirected to demon · Both deal +"..effect(25228).."% damage.")
  elseif base==1225228 then
    -- Damage already dealt, including bonuses. Havoc never amplifies it again.
    local share=first.base_points
    local damage=round((x.hitDamage or 0)*share/100)
    amount(o,"Damage",damage,damage,share.."% of damage to other targets · "..damage.." mirrored.")
  elseif (base==5484 or base==5782) and o.duration then
    o.kind,o.numeric,o.base,o.total="Control",false,(r.duration_ms/1000).." s",o.duration.." s"
    o.summary="Flee in terror for up to "..o.total.."."
  elseif base==1098 then
    local cap=round(points(r,first,x))
    amount(o,"Level cap",cap,cap,"Control a demon up to level "..cap..".")
  elseif base==1454 then
    local initial=round(points(r,first,x))
    local health=initial+(x.spirit or 0)
    local mana=round(health*(1+(m.tap or 0)/100))
    amount(o,"Mana",initial,mana,health.." health converts to "..mana.." mana.")
    o.cost,o.baseCost,o.resource=health,initial,"Health"
  elseif base==755 and e[4] then
    local n=math.floor((r.duration_ms or 0)/first.period_ms)
    local gain=round(first.base_points*(1+(m.funnel or 0)/100))*n
    local loss=round(e[4].base_points*(1-(m.funnelCost or 0)/100))*n
    amount(o,"Healing",first.base_points*n,gain,gain.." pet healing for "..loss.." health over "..n.." ticks.")
  elseif base==5138 then
    local n=math.floor((r.duration_ms or 0)/first.period_ms)
    local p=points(r,first,x)
    amount(o,"Mana",round(p)*n,round(p*factor)*n,round(p*factor).." mana drained × "..n.." ticks.")
  elseif base==1949 or base==5740 then
    local target=base==1949 and NS.CompendiumSpellData.get(first.trigger_spell) or referenced(r)
    if not target or not target.effects[1] then return end
    local v=target.effects[1]
    local ticks=base==5740 and 4 or math.floor(r.duration_ms/first.period_ms)
    local p=points(target,v,x)
    local coeff=v.sp_coefficient or 0
    local power=(x.sp or 0)*(1+(m.powerPct or 0)/100)
    local hit=round((p+coeff*power)*factor*(1+(m.damagePct or 0)/100))
    amount(o,"Damage",round(p)*ticks,hit*ticks,hit.." Fire damage × "..ticks.." ticks per enemy.")
    o.coeff=(coeff*100).."%/tick"
    if base==1949 then o.notes[#o.notes+1]="Caster also takes damage. Self-damage excluded." end
  elseif base==687 or base==706 then
    local function scaled(v) return round(v.base_points*(1+(m.aegis or 0)/100)) end
    local armor=scaled(first)
    local resist=base==706 and ", +"..scaled(e[2]).." Shadow resist" or ""
    amount(o,"Armor",first.base_points,armor,"+"..armor.." armor"..resist..", +"..scaled(e[#e]).." health per 5 s.")
  elseif base==702 then
    local p=math.abs(first.base_points)
    local loss=round(p*(1+(m.weak or 0)/100))
    amount(o,"Reduction",p,loss,"Reduces physical damage dealt by "..loss..".")
  elseif base==704 and e[2] then
    local p=math.abs(e[2].base_points)
    amount(o,"Armor loss",p,p,"Removes "..p.." armor and prevents fleeing.")
  elseif base==440892 and e[2] then
    local p=math.abs(first.base_points)
    amount(o,"Resist loss",p,p,"−"..p.." magic resistance and +"..e[2].base_points.."% magic damage taken.")
  elseif base==1714 then
    local p=math.abs(first.base_points)
    amount(o,"Cast time",p,p,"Increases the target's cast times by "..p.."%.")
  elseif base==6201 or base==6366 or base==2362 or base==1122 or base==693 then
    local ref=referenced(r)
    if not ref or not ref.effects[1] then return end
    local p=math.abs(ref.effects[1].base_points)
    if base==6201 then amount(o,"Healing",p,p,"Healthstone restores "..p.." health.")
    elseif base==693 then amount(o,"Health",p,p,"Soulstone resurrection restores "..p.." health.")
    elseif base==1122 then amount(o,"Damage",p,p,"Meteor deals "..p.." base Fire damage. Outdoors only.")
    elseif ref.effects[2] then
      local bonus=base==2362 and "Shadow power, spell haste" or "Fire power, spell crit"
      amount(o,"Power",p,p,"+"..p.." "..bonus.." +"..ref.effects[2].base_points.."%.")
    end
  end
end

NS.CompendiumRules[9]=function(base,id,race,raw)
  local t,misc,notes={},{},{}
  local function talent(key,name,icon,max,effect,apply)
    t[#t+1]={id=key,label=name,icon=icon,max=max,effect=effect,apply=apply}
  end
  local function mod(key,name,icon,max,effect,apply)
    misc[#misc+1]={id=key,label=name,icon=icon,max=max,effect=effect,apply=apply}
  end
  local function note(label,icon,effect)
    notes[#notes+1]={label=label,icon=icon,effect=effect}
  end
  if utility[base] then note(raw.name,raw.icon,utility[base]) end
  if base==172 then
    talent("corruption","Improved Corruption",136118,5,"−0.4 s and +2% per point",function(m,n)
      add(m,"castSec",-.4*n) add(m,"amountPct",2*n)
    end)
  elseif base==1454 then
    talent("tap","Improved Life Tap",136126,2,"+10% mana per point",linear("tap",10))
    note("Demonic Energies",237564,"The summoned demon can also regain mana.")
  elseif base==755 then
    talent("funnel","Improved Health Funnel",136168,2,"+20% healing, −15% cost",function(m,n)
      m.funnel,m.funnelCost=20*n,15*n
    end)
  elseif base==687 or base==706 then
    talent("aegis","Demonic Aegis",136185,2,"+15% per point",linear("aegis",15))
  elseif base==980 or base==702 then
    if base==980 then talent("agony","Improved Bane of Agony",136139,2,"+5% per point",linear("amountPct",5)) end
    mod("amplify","Amplify Curse",136132,1,"+50% to the next cast",linear(base==980 and "amountPct" or "weak",50))
  elseif base==18223 then
    mod("amplify","Amplify Curse",136132,1,"+20 points of slowing",linear("exhaustion",math.abs(NS.CompendiumSpellData.get(18288).effects[2].base_points)))
  elseif base==689 or base==1120 or base==5138 or base==1316697 then
    if base~=1316697 then
      talent("drains","Improved Drains",136163,3,"+7 / 13 / 20%",function(m,n) add(m,"amountPct",({7,13,20})[n] or 0) end)
    end
    if base~=5138 then
      talent("siphon","Soul Siphon",136169,3,"+4% per point per effect",linear("siphon",4))
      mod("dots","Active effects",136169,3,"Corruption, Siphon Life, Bane of Agony",function(m,n)
        add(m,"amountPct",(m.siphon or 0)*n)
      end)
    end
    note("Fel Concentration",136157,"Reduces channel pushback from damage.")
  elseif base==686 then
    mod("trance","Shadow Trance",136223,1,"Nightfall makes this instant",function(m,n) if n>0 then m.instant=true end end)
  elseif base==6353 then
    talent("decimate","Decimation",135808,2,"−45% cooldown per point",linear("cooldownPct",-45))
    mod("decimateBuff","Decimation active",135808,2,"−20% cast time per active rank",linear("castPct",-20))
  elseif base==1293812 then
    mod("immolate","Immolate active",135817,1,"Extra damage against burning targets",function(m,n,x,r)
      if r.effects[2] then add(m,"amountPct",n*r.effects[2].base_points) end
    end)
  elseif base==1293818 then
    note("Fire and Brimstone",135821,"Increases critical chance. Normal hits are unchanged.")
  end
  -- Trait 130616, tree 1116. Effect 1 rolls for a daze on Conflagrate.
  -- Effect 2 increases the initial Immolate hit only, not its burn.
  if base==348 or base==1293818 then
    talent("aftermath","Aftermath",135805,5,base==348 and "+10% initial hit per point" or "+20% daze chance per point",
      function(m,n)
        if base==348 then
          add(m,"amountPct",10*n)
          add(m,"periodicPct",-10*n)
        else m.daze=20*n end
      end)
  end
  if bane[base] then
    local seconds=base==6353 and .4 or .1
    talent("bane","Bane",136146,5,"−"..seconds.." s per point",linear("castSec",-seconds))
  end
  if destruction[base] then
    talent("cataclysm","Cataclysm",135831,3,"−3 / 6 / 10% mana",function(m,n) add(m,"costPct",({-3,-6,-10})[n] or 0) end)
    if base~=1949 then
      talent("destReach","Destructive Reach",136133,2,"+10% range per point",linear("rangePct",10))
      talent("flames","Agonizing Flames",135827,3,"+3 / 7 / 10% damage",function(m,n) add(m,"amountPct",({3,7,10})[n] or 0) end)
    end
    note("Ruin",136207,"Changes critical damage. The preview uses normal hits.")
  elseif affliction[base] then
    talent("grimReach","Grim Reach",136127,2,"+10% range per point",linear("rangePct",10))
  end
  if shadow[base] then
    talent("mastery","Shadow Mastery",136195,5,"+2% per point",linear("amountPct",2))
    mod("bolt","Improved Shadow Bolt",136197,5,"Active vulnerability +4% per rank",linear("amountPct",4))
  end
  if shadow[base] or fire[base] then
    mod("soulLink","Soul Link",136160,1,"+3% with active demon",linear("damagePct",effect(25228)))
    mod(shadow[base] and "sacrificeImp" or "sacrificeSuccubus","Demonic Sacrifice",136184,1,
      shadow[base] and "Imp +15% Shadow" or "Succubus or Incubus +15% Fire",function(m,n)
        local pct=effect(shadow[base] and 18789 or 18791)*n
        add(m,"damagePct",pct*(1+(m.damagePct or 0)/100))
      end)
    note("Demonic Pact",237562,"Keeps Demonic Sacrifice when you summon a different demon.")
    mod("shadowFlame","Shadow and Flame",135823,5,shadow[base] and "After Conflagrate +4% per rank" or "After Shadowburn +4% per rank",linear("amountPct",4))
    mod("masterDemon","Master Demonologist",136203,5,shadow[base] and "Succubus or Incubus +2% per rank" or "Imp +2% per rank",linear("amountPct",2))
  end
  -- Trait 130644 and triggered spell 17941. Chance per damaging event,
  -- never a guaranteed extra Shadow Bolt or an increase to this cast.
  if nightfall[base] then
    talent("nightfall","Nightfall",136223,2,"+2% proc chance per point",linear("nightfall",2))
    note("Shadow Trance",136223,"Nightfall can make the next Shadow Bolt instant.")
  end
  local inputs=base==1225228 and {"hitDamage"} or base==1454 and {"spirit"} or (base==5740 or base==1949) and {"sp"} or {}
  return {talents=t,modifiers=misc,other=notes,inputs=inputs,adjust=function(o,x,m,r)
    special(base,o,x,m,r)
    if m.daze then
      o.summary=o.summary.." · "..m.daze.."% daze chance"
      o.notes[#o.notes+1]="Aftermath · "..m.daze.."% chance to slow movement by 50% for 5 s."
    elseif m.nightfall then
      o.summary=o.summary.." · "..m.nightfall.."% Nightfall per tick"
      o.notes[#o.notes+1]="Each damaging tick can make your next Shadow Bolt instant."
    end
  end}
end
