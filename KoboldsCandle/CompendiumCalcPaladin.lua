-- Paladin, trait tree 1100. Values from the hotfixed talent, spell_text and
-- spell_effect tables. The legacy talent tab has different names and caps.
local NS=KoboldsCandleNS
local get=NS.CompendiumSpellData.get
local floor=math.floor
local function round(v) return floor(v+.5) end
local function range(a,b)
  a,b=round(a),round(b)
  return a==b and tostring(a) or a.."–"..b
end
local function scale(m) return 1+(m.amountPct or 0)/100 end
local function power(i,m) return (i.sp or 0)*(1+(m.powerPct or 0)/100) end
local function set(r,kind,base,total,summary,coeff)
  r.kind,r.base,r.total,r.summary=kind,tostring(base),tostring(total),summary
  r.numeric,r.delta,r.coeff=true,nil,coeff
end
local function control(list,id,label,icon,max,effect,key,value)
  list[#list+1]={id=id,label=label,icon=icon,max=max,effect=effect,
    apply=function(m,n)
      if n>0 then
        local delta=type(value)=="table" and value[n] or n*value
        m[key]=(m[key] or 0)+delta
      end
    end}
end
local function note(v,label,effect,icon)
  v.other[#v.other+1]={label=label,effect=effect,icon=icon}
end
-- Reference the description's child spell. Keep the parent cast, cooldown,
-- mana and range. A second dummy effect on a judgement is not another hit.
local function child(r,i,m,id)
  local raw=get(id)
  if not raw then return end
  local result=NS.CompendiumEngine.estimate(raw,i,m)
  if not result.numeric then return end
  set(r,result.kind,result.base,result.total,result.summary,result.coeff)
  r.delta=result.delta
end

-- review/casts.js: the rank table compares Judgement on ordinary and
-- incapacitated targets. The unrelated chance-on-hit amount is per proc.
local function command(r,i,m,rank)
  local raw=get(tonumber(rank.description:match("%$/2;(%d+)s1")))
  if not raw then return end
  local effect=raw.effects[1]
  local mid=effect.base_points
  local spread=round(mid*effect.variance/2)
  local powered=mid+power(i,m)*effect.sp_coefficient
  local function hit(value,factor)
    return range((value-spread)*factor,(value+spread)*factor)
  end
  local f=scale(m)
  local normal,full=hit(powered,f*.5),hit(powered,f)
  local extra=m.commandBonus and power(i,m)*.29 or 0
  local lo,hi=i.weaponMin or 0,i.weaponMax or 0
  if lo<=0 then lo=hi elseif hi<=0 then hi=lo end
  local proc=hi>0 and range((math.min(lo,hi)*.70+extra)*f,(math.max(lo,hi)*.70+extra)*f) or "—"
  set(r,"Judgement",hit(mid,m.commandStun and 1 or .5),m.commandStun and full or normal,
    "Normal "..normal.." · Stunned "..full.." · Proc "..proc,"42.9% full hit")
  if m.commandBonus then
    r.notes[#r.notes+1]="The 29% spell power bonus to the weapon proc is unverified."
  end
end
-- Spell 1328548 supplies the three caps, in tooltip order. The published
-- Forever combat-log observations (EV-0267) support a flat add before
-- healing modifiers and a level share for downranked Holy / Flash of
-- Light. The same share for lower Holy Shock ranks remains an estimate.
local oathSlot={[635]=1,[19750]=2,[20473]=3}
local function oathCap(base,level)
  local oath=get(1328548)
  local e=oath.effects[oathSlot[base]]
  return e.base_points+(level-oath.base_level)*e.points_per_level
end
local function oathBonus(base,i,rank)
  local level=i.level or rank.spell_level
  local cap=oathCap(base,level)
  local share=math.max(0,math.min(1,(rank.spell_level+32-level)/20))
  return cap*share,share
end
local function oathControl(list,base)
  local oath=get(1328548)
  local shock=base==20473
  list[#list+1]={
    id="oath",label=oath.name,icon=oath.icon,max=1,
    effect="Your Oath adds healing to one sworn ally. Lower-rank scaling is estimated.",
    describe=function(sim)
      local bonus,share=oathBonus(base,sim.inputs,sim.raw)
      if shock then
        for _,option in ipairs(sim.modifiers) do
          if option.id=="shockAlly" and option.points==0 then return "Requires Friendly target" end
        end
      end
      return "+"..round(bonus).." healing"..(share<1 and " (rank estimate)" or " on the sworn ally")
    end,
    apply=function(m,n,i,rank)
      if n==0 then return end
      m.oath,m.oathShare=oathBonus(base,i,rank)
      -- Holy Shock chooses a healing or damage child only after evaluation.
      if not shock then m.amountFlat=(m.amountFlat or 0)+m.oath end
    end,
  }
end
local function oathNote(r,i,m)
  if m.oath then
    r.notes[#r.notes+1]="Oath of Light +"..round(m.oath).." healing before bonuses"..
      (m.oathShare<1 and " (estimated lower-rank share)." or ".")
  end
end
local function shock(r,i,m,rank)
  local damage,heal=rank.description:match("%$(%d+)s1.-%$(%d+)s1")
  local healing=m.shockAlly
  local amount=healing and (m.healingLight or 0) or (m.amountPct or 0)
  child(r,i,{amountPct=amount,powerPct=m.powerPct,amountFlat=healing and m.oath or nil,
    damagePct=not healing and m.damagePct or nil},
    tonumber(healing and heal or damage))
  r.yards=healing and rank.range_max_friend or rank.range_max
  if healing then oathNote(r,i,m)
  elseif m.oath then r.notes[#r.notes+1]="Oath of Light requires a friendly target." end
  if healing and m.vigil then r.cooldown=0 end
end
local function ground(r,i,m,rank)
  local raw=get(tonumber(rank.description:match("%$(%d+)m1")))
  if not raw then return end
  local all,early=raw.effects[1],raw.effects[2]
  local n=math.max(1,i.targets or 1)
  local first=math.min(n,rank.effects[3].base_points)
  local base=all.base_points*n+early.base_points*first
  local boosted=(all.base_points+early.base_points+power(i,m)*early.sp_coefficient)*first
  local remaining=all.base_points*(n-first)
  local total=round(8*(boosted*(scale(m)+(m.ground or 0)/100)+remaining*scale(m)))
  set(r,"Damage",base*8,total,total.." Holy over 8 ticks · "..first.." of "..n.." get bonus damage","4.2% per bonus tick")
end
local function support(r,i,m,rank)
  local proc,judge=rank.description:match("%$(%d+)s1.-%$(%d+)s1")
  local a,b=get(tonumber(proc)),get(tonumber(judge))
  if not a or not b then return end
  local kind=a.effects[1].effect==10 and "Healing" or "Mana"
  local x,y=a.effects[1].base_points,b.effects[1].base_points
  set(r,kind,x,x,kind.." per proc · Seal "..x.." · Judgement "..y)
end
local function fury(r,i,m,rank)
  local strike,judge=rank.description:match("%$(%d+)s1.-%$(%d+)s1")
  local raw=get(tonumber(strike))
  if not raw then return end
  child(r,i,m,tonumber(judge))
  local hit=raw.effects[1]
  local n=(hit.base_points+power(i,m)*hit.sp_coefficient)*scale(m)
  r.summary="Hit "..round(n).." · Shield "..round(n*rank.effects[2].base_points/100).." · Judgement "..r.total.." + 3s taunt"
end
local function righteousness(r,i,m,rank)
  -- SpellDescriptionVariables.csv (71542) row 1023. These are the two
  -- displayed endpoints, not a continuous weapon-speed interpolation.
  -- Rank 1 uses its own s1, later ranks reference the judgement's s3.
  local judge=rank.description:match("%$(%d+)s1")
  local source=get(tonumber(rank.description:match("%$(%d+)s3"))) or rank
  local effect
  for _,e in ipairs(source.effects) do
    if e.index==(source==rank and 0 or 2) then effect=e break end
  end
  if not effect then return end
  local level=i.level or source.spell_level
  if (source.max_level or 0)>0 then level=math.min(level,source.max_level) end
  local raw=effect.base_points+math.max(0,level-source.base_level)*(effect.points_per_level or 0)
  local low,high=raw/87,raw/25
  local sp=power(i,m)
  local total=range((low+.0765*sp)*scale(m),(high+.12*sp)*scale(m))
  local extra=""
  if judge then
    child(r,i,m,tonumber(judge))
    if r.numeric then extra=" · Judgement "..r.total end
  end
  set(r,"Per swing",range(low,high),total,"Holy damage "..total.." per swing"..extra,"7.65% / 12%")
  r.notes={"Tooltip endpoints for one-handed and two-handed weapons. Exact speed scaling is unknown.",
    "Judgement is a separate hit and is excluded from the swing amount."}
end
local function shield(r,i,m,rank)
  local block,hit=rank.effects[1],rank.effects[2]
  local total=round((hit.base_points+power(i,m)*hit.sp_coefficient)*scale(m))
  set(r,"Per block",hit.base_points,total,"+"..block.base_points.."% block · "..total.." Holy per block",
    (hit.sp_coefficient*100).."% per block")
end

-- Utility spells need their own quantity rather than the first numeric aura
-- or triggered cost. These describe the outcome for a single beneficiary.
local utility={
  [1328548]=function(r,i,m,rank)
    local level=i.level or 1
    local duration=rank.duration_ms/3600000 .." hr"
    set(r,"Duration",duration,duration,"Holy Light +"..round(oathCap(635,level))..
      " · Flash of Light +"..round(oathCap(19750,level)).." · Holy Shock +"..round(oathCap(20473,level)))
    r.notes={"Maximum healing bonus on one sworn ally. Lower ranks may receive less."}
  end,
  [1311015]=function(r,i,m,rank)
    local pct=rank.effects[1].base_points
    local amount=(i.maxHealth or 0)>0 and round(i.maxHealth*pct/100) or pct.."%"
    set(r,"Absorb",pct.."%",amount,"Absorb "..amount..((i.maxHealth or 0)>0 and " damage" or " of maximum health").." for "..r.duration.." s.")
    r.notes={"Applies Forbearance for "..get(25771).duration_ms/1000 .." s. Unavailable during Forbearance."}
  end,
  [20216]=function(r,i,m,rank)
    local pct=rank.effects[1].base_points.."%"
    set(r,"Crit",pct,pct,pct.." critical chance on your next Holy Light, Flash of Light or Holy Shock.")
  end,
  [1310994]=function(r)
    r.summary="Triggers the active Seal without consuming it. Independent of Judgement's cooldown."
  end,
  [20066]=function(r)
    r.summary="Incapacitate a Humanoid for up to "..r.duration.." s. Damage breaks the effect."
  end,
  [633]=function(r,i,m,rank)
    local mana=rank.effects[2].base_points
    set(r,"Max HP","100%","100%","Heals for caster max HP"..(mana>0 and " + "..mana.." mana" or "")..". Drains caster mana.")
  end,
  [1152]=function(r) set(r,"Dispels",2,2,"Removes one disease and one poison.") end,
  [4987]=function(r) set(r,"Dispels",3,3,"Removes one disease, one poison and one magic effect.") end,
  [5502]=function(r) r.summary="Tracks nearby undead on the minimap until cancelled." end,
  [7328]=function(r,i,m,rank)
    local e=rank.effects[1]
    set(r,"HP",e.base_points,e.base_points,"Revive with "..e.base_points.." HP and "..e.misc_value.." mana outside combat.")
  end,
  [6940]=function(r,i,m,rank)
    local n=rank.effects[1].base_points
    set(r,"Per hit",n,n,"Transfers "..n.." damage per hit to the caster.")
  end,
  [19746]=function(r,i,m,rank)
    local n=rank.effects[1].base_points.."%"
    set(r,"Resist",n,n,n.." chance to ignore interruption from damage.")
  end,
  [19752]=function(r)
    local raw=get(19753)
    if raw and raw.duration_ms then
      local seconds=(raw.duration_ms/1000).." s"
      set(r,"Duration",seconds,seconds,"Sacrifice caster. Ally is immune and cannot act for "..seconds..".")
    end
  end,
  [25780]=function(r,i,m,rank)
    local holy=rank.effects[1].base_points.."%"
    local threat=rank.effects[5].base_points.."%"
    local reduction=m.furyReduction and " "..m.furyReduction.."% less damage taken." or ""
    set(r,"Threat",threat,threat,"+"..threat.." threat. Holy attacks generate an additional "..holy.."."..reduction)
  end,
  [19742]=function(r,i,m,rank)
    local e=rank.effects[1]
    set(r,"Mana/tick",e.base_points,e.base_points,e.base_points.." mana per target every "..(e.period_ms/1000).." s.")
  end,
}
utility[25894]=utility[19742]

local seals={[20154]=true,[20164]=true,[20165]=true,[20166]=true,[20915]=true,[21082]=true,[1311649]=true}
local damage={[679]=true,[879]=true,[2812]=true,[24275]=true,[20473]=true,[20927]=true,[26573]=true,
  [20915]=true,[20154]=true,[1311649]=true}
NS.CompendiumRules[2]=function(base,id,race,raw)
  local v={talents={},modifiers={},other={},inputs={},adjust=utility[base]}
  local t,a=v.talents,v.modifiers
  if base==1311015 then v.inputs={"maxHealth"} end
  if raw.cast_ms==0 then
    for _,cost in ipairs(raw.costs or {}) do
      if cost.power_type==0 and ((cost.cost or 0)>0 or (cost.cost_pct or 0)>0) then
        control(t,"benediction","Benediction",135863,5,"-2% mana per point","costPct",-2)
        break
      end
    end
  end
  if base==635 or base==19750 or base==20473 then
    control(t,"healingLight","Healing Light",135920,3,"+4% healing per point",base==20473 and "healingLight" or "amountPct",4)
    note(v,"Divine Favor","Guarantees a critical effect on the next cast. Preview shows normal hits and heals.",135915)
    if base~=20473 then
      oathControl(a,base)
      v.adjust=oathNote
    end
  end
  if base==635 or base==19750 or base==20473 or base==1311590 then
    note(v,"Illumination","Critical heal only. Each point adds a 20% chance to refund 70% of base mana cost. Refund excluded.",135913)
  end
  if base==26573 or base==2812 or base==879 or base==24275 then
    control(t,"holyConduit","Holy Conduit",237539,2,"-20% mana per point","costPct",-20)
  end
  if base==4987 or base==1152 then
    control(t,"purify","Purifying Power",135950,2,"-10% mana per point","costPct",-10)
  elseif base==879 or base==2812 then
    control(t,"purify","Purifying Power",135950,2,"-17% / -33% cooldown","cooldownPct",{-17,-33})
  end
  if seals[base] then
    note(v,"Judgement","Only one seal may be active. Judgement retains it.",135959)
    if damage[base] then
      control(t,"improvedSeals","Improved Seals",132325,5,"+3% damage per point","amountPct",3)
    end
  end
  if base==20915 then
    v.inputs,v.adjust={"weaponMin","weaponMax","sp"},command
    control(a,"commandStun","Stunned target",135963,1,"Full Judgement hit on stunned or incapacitated targets","commandStun",1)
    control(a,"commandBonus","Possible proc bonus",135959,1,"29% spell power on proc (unverified)","commandBonus",1)
    note(v,"Seal proc","70% weapon damage per successful proc. Proc rate excluded.",135959)
  elseif base==20154 then
    v.inputs,v.adjust={"sp"},righteousness
    note(v,"Weapon speed","The range shows tooltip endpoints. Slower weapons cause more Holy damage per swing.",135959)
  elseif base==1311649 then
    v.inputs,v.adjust={"sp"},fury
    note(v,"Shield","Absorb requires an equipped shield. Assumes no mitigation.",135911)
  elseif base==20165 or base==20166 then
    v.adjust=support
  elseif base==20164 then
    v.adjust=function(r) r.summary="Chance to stun for 2s · Judgement prevents fleeing for 10s" end
  elseif base==21082 then
    v.adjust=function(r,i,m,rank)
      local raw=get(tonumber(rank.description:match("%$(%d+)s1")))
      if raw then
        local amount=raw.effects[1].base_points
        set(r,"Judgement",amount,amount,"Judgement adds up to "..amount.." Holy damage taken")
      end
    end
  elseif base==20271 then
    control(t,"judgement","Improved Judgement",135959,2,"-1s cooldown per point","cooldownSec",-1)
    note(v,"Sanctified Judgement","Refund depends on the active seal's cost and proc chance.",236255)
    v.adjust=function(r) r.summary="Choose a seal to preview its Judgement. The seal stays active." end
  elseif base==20473 then
    v.inputs,v.adjust={"sp","heal"},shock
    control(a,"shockAlly","Friendly target",135920,1,"Heal an ally instead of dealing damage","shockAlly",1)
    oathControl(a,base)
    control(a,"vigil","Light's Vigil",236256,1,"No cooldown on a marked ally. Party heal listed separately.","vigil",1)
    note(v,"Boundless Light","Only allies without your Oath gain 15% / 30% critical chance. Critical heals are excluded.",236261)
  elseif base==1311590 then
    v.inputs={"heal"}
    v.adjust=function(r,i,m,rank)
      child(r,i,m,tonumber(rank.description:match("%$(%d+)s1")))
      r.summary=r.total.." healing per ally on the next Holy Shock"
    end
  elseif base==26573 then
    v.inputs,v.adjust={"sp","targets"},ground
    control(a,"ground","Consecrated Ground",135926,2,"+5% per point on first targets in the area","ground",5)
    note(v,"Full duration","Assumes all targets stay in the area for eight ticks.",135926)
  elseif base==20927 then
    v.inputs,v.adjust={"sp"},shield
  elseif base==635 then
    control(a,"infusion","Infusion of Light",236254,2,"-0.5s per point after a qualifying critical heal","castSec",-.5)
  elseif base==24275 then
    control(t,"champion","Champion of the Light",236251,5,"-0.2s cast per point","castSec",-.2)
    note(v,"Intellect","Enter spell power including the Intellect bonus only once.",236251)
  elseif base==679 then
    v.inputs={"sp"}
    v.adjust=function(r,i,m,rank)
      local ratio=rank.effects[1].sp_coefficient
      local mods={}
      for k,value in pairs(m) do mods[k]=value end
      mods.amountFlat=(m.amountFlat or 0)+power(i,m)*ratio
      child(r,i,mods,rank.id)
      r.coeff="42.9% spell power"
      if not r.numeric then r.summary="Enter weapon damage to calculate this Holy strike." end
    end
    control(t,"arbiter","Sacred Arbiter",135278,1,"+20% damage","amountPct",20)
    control(t,"sworn","Shieldsworn",135911,1,"-4s cooldown","cooldownSec",-4)
  elseif base==853 then
    control(t,"hammer","Improved Hammer of Justice",135963,3,"-5s cooldown per point","cooldownSec",-5)
  elseif base==25780 then
    control(t,"improvedFury","Improved Righteous Fury",135962,3,"-4% damage taken per point","furyReduction",4)
  elseif base==1022 then
    -- Only rank 3 uses a percentage. Keep the input available for the
    -- entire table so selecting a different rank never changes that cost.
    v.inputs={"baseMana"}
    control(t,"guardian","Guardian's Favor",135964,2,"-60s cooldown per point","cooldownSec",-60)
  elseif base==1044 then
    control(t,"guardian","Guardian's Favor",135964,2,"+3s per point","durationSec",3)
  elseif base==642 or base==498 then
    control(t,"sacredDuty","Sacred Duty",135896,2,"-30s cooldown per point","cooldownSec",-30)
  elseif base==2878 then
    control(t,"turnEvil","Turn Evil",135983,2,"-0.5s cast, -5s cooldown per point","castSec",-.5)
    local apply=t[#t].apply
    t[#t].apply=function(m,n) apply(m,n) m.cooldownSec=(m.cooldownSec or 0)-5*n end
  end
  if damage[base] then
    control(a,"twoHand","Two-Handed Weapon Specialization",133041,3,"+2% damage per point with two-handed weapon","amountPct",2)
  end
  if #t+#a+#v.other>0 or v.adjust then return v end
end
