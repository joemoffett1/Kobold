-- Rank estimates from the client export. See kobold-db/build/client/spells.py
-- for effect units. No tooltip expression evaluation or server-side guesses.
local NS=KoboldsCandleNS
local E={}
NS.CompendiumEngine=E
local floor,min,max=math.floor,math.min,math.max
local function round(n) return floor(n+.5) end
local function fmt(n) return tostring(round(n*100)/100) end
local function signed(n) return (n>0 and "+" or "")..fmt(n) end
local function range(a,b) return a==b and fmt(a) or fmt(a).."–"..fmt(b) end
local function modify(n,flat,pct) return max(0,(n+(flat or 0))*(1+(pct or 0)/100)) end
local resources={[-2]="Health",[0]="Mana",[1]="Rage",[2]="Focus",[3]="Energy",[4]="Combo"}
local weapon={[17]=true,[58]=true,[121]=true,[31]=true}
local function weaponFields(r)
  -- Shank uses the same off-hand swing as Mutilate, including across ranks.
  if r.base_id==1329283 then return "offMin","offMax" end
  return "weaponMin","weaponMax"
end
local direct={[2]="Damage",[9]="Damage",[10]="Healing"}
local periodic={[3]="Damage",[8]="Healing",[53]="Damage"}
local absorb={[69]=true,[97]=true}
local stats={[0]="Strength","Agility","Stamina","Intellect","Spirit",[-1]="Stats"}
local buffs={
  [13]={"Damage dealt"},[15]={"Retaliation"},[22]={"Resistance"},[29]={"Stat"},
  [31]={"Speed","%"},[33]={"Speed","%"},[49]={"Dodge","%"},[51]={"Block","%"},
  [54]={"Hit chance","%"},[79]={"Damage","%"},[87]={"Damage taken","%"},
  [99]={"Attack power"},[124]={"Ranged AP"},[137]={"Stats","%"},
  [140]={"Ranged haste","%"},[319]={"Haste","%"},[674]={"Armor"}
}
local function kindOf(e)
  return direct[e.effect] or periodic[e.aura] or (absorb[e.aura] and "Absorb")
end
local function scaling(e,r)
  if r.school_mask==1 or weapon[e.effect] then return 0 end
  return e.sp_coefficient or 0
end
local function heals(kind,r)
  return kind=="Healing" or kind=="Absorb" and (r.class_id==5 or r.family==6)
end
local function periodicTrigger(e)
  if e.aura~=23 or not e.trigger_spell then return end
  local data=NS.CompendiumSpellData
  local child=data and data.get(e.trigger_spell)
  if child then
    for _,c in ipairs(child.effects or {}) do
      if direct[c.effect] then return c,child end
    end
  end
end

function E.inputs(r)
  local keys,seen={},{}
  local function need(key)
    if not seen[key] then keys[#keys+1]=key seen[key]=true end
  end
  if (r.duration_per_combo_ms or 0)~=0 then need("combo") end
  for _,e in ipairs(r.effects or {}) do
    local trigger,child=periodicTrigger(e)
    local v=trigger or e
    local kind=kindOf(v)
    if weapon[e.effect] then
      local low,high=weaponFields(r)
      need(low)
      need(high)
    end
    if (e.points_per_combo or 0)~=0 then need("combo") end
    if kind and scaling(v,child or r)~=0 then need(heals(kind,r) and "heal" or "sp") end
    if kind and (v.ap_coefficient or 0)~=0 then need("ap") end
    if (e.chain_targets or 0)>1 then need("targets") end
  end
  for _,c in ipairs(r.costs or {}) do
    if c.power_type==0 and (c.cost_pct or 0)>0 then need("baseMana") end
    if c.power_type==4 and (c.optional_cost or 0)>0 then need("combo") end
  end
  if r.name=="Execute" then need("rage") end
  return keys
end

local function prices(r,x,m,out,level,combo,note)
  for _,c in ipairs(r.costs or {}) do
    local k=c.power_type
    local unit=resources[k] or "Power"
    local divisor=k==1 and 10 or 1
    local cost=((c.cost or 0)+(c.cost_per_level or 0)*level)/divisor
    local pct=c.cost_pct or 0
    if k==4 then
      note(cost.."–"..(cost+(c.optional_cost or 0)).." combo points · preview "..combo)
    elseif c.required_aura then
      note("Conditional cost requires aura "..c.required_aura)
    elseif not out.resource then
      out.resource=unit
      if pct>0 then
        note(fmt(pct).."% of base "..unit:lower())
        if k==0 and (x.baseMana or 0)>0 then cost=cost+pct*x.baseMana/100
        else cost=nil end
      end
      if (c.cost_max_pct or 0)>0 then
        note("Maximum resource cost is not included.")
        cost=nil
      end
      if cost then
        out.baseCost=round(cost)
        out.cost=m.free and 0 or round(modify(cost,m.costFlat,m.costPct))
      elseif m.free then out.cost=0 end
      if (c.cost_per_second or 0)~=0 then
        note("Additional "..fmt(c.cost_per_second/divisor).." "..unit:lower().." per second")
      end
    else note(fmt(cost).." "..unit:lower().." additional cost") end
  end
  out.resource=out.resource or "Cost"
end

local function duration(r,level,combo,m,note)
  local ms=r.duration_ms
  if not ms then return end
  if ms<0 then note("Lasts until cancelled or consumed.") return end
  ms=ms+(r.duration_per_level_ms or 0)*max(0,level-(r.spell_level or level))+(r.duration_per_combo_ms or 0)*combo
  if (r.max_duration_ms or 0)>0 then ms=min(ms,r.max_duration_ms) end
  return modify(ms/1000,m.durationSec,m.durationPct)
end

function E.estimate(r,x,m)
  r,x,m=r or {},x or {},m or {}
  local out={base="—",total="—",kind="Effect",notes={},numeric=false}
  local function note(s) out.notes[#out.notes+1]=s end
  local level=x.level or r.level or r.spell_level or 1
  local combo=max(1,min(5,floor(x.combo or 1)))
  local function points(v,e)
    local cap=(v.max_level or 0)>0 and min(v.max_level,level) or level
    local growth=max(0,cap-(v.base_level or cap))
    return (e.base_points or 0)+(e.points_per_level or 0)*growth+(e.points_per_combo or 0)*combo
  end
  out.duration=duration(r,level,combo,m,note)
  if r.cast_ms and r.cast_ms>=0 then
    out.cast=m.instant and 0 or modify(r.cast_ms/1000,m.castSec,m.castPct)/max(.01,1+(m.hastePct or 0)/100)
    out.cast=round(out.cast*100)/100
  end
  local cd=max(r.cooldown_ms or 0,r.category_cooldown_ms or 0)
  if cd>0 then out.cooldown=modify(cd/1000,m.cooldownSec,m.cooldownPct) end
  local yards=max(r.range_max or 0,r.range_max_friend or 0)
  if yards>0 then out.yards=modify(yards,m.rangeYd,m.rangePct) end
  prices(r,x,m,out,level,combo,note)

  local a,b,c,d=0,0,0,0
  local function add(kind,lo,hi,bonus,e,ticks)
    local cap=(e.chain_targets or 0)+(m.extraTargets or 0)
    local n=min(max(1,cap),max(1,floor(x.targets or 1)))
    local fall=m.chainFactor or e.chain_amplitude or 1
    local al,ah,bl,bh=0,0,0,0
    local pct=(m.amountPct or 0)+(ticks and m.periodicPct or 0)
    local factor=kind=="Damage" and max(0,1+(m.damagePct or 0)/100) or 1
    local low=modify(lo+bonus,m.amountFlat,pct)*factor
    local high=modify(hi+bonus,m.amountFlat,pct)*factor
    for i=1,n do
      local scale=fall^(i-1)
      al,ah=al+round(lo*scale),ah+round(hi*scale)
      bl,bh=bl+round(low*scale),bh+round(high*scale)
    end
    local line=kind.." "..range(bl,bh)
    if n>1 then line=line.." across "..n.." targets" end
    if ticks then line=line.." × "..ticks.." ticks" end
    note(line)
    if out.numeric and out.kind~=kind then return end
    out.kind,out.numeric=kind,true
    local count=ticks or 1
    a,b,c,d=a+al*count,b+ah*count,c+bl*count,d+bh*count
  end

  local swing,flat,multiplier,weaponSpread=nil,0,1,0
  local buff,control,proc,threat
  for _,e in ipairs(r.effects or {}) do
    local trigger,child=periodicTrigger(e)
    local v,source=trigger or e,child or r
    local kind=kindOf(v)
    local aura=e.aura
    if aura==42 or aura==43 then proc=true end
    if e.trigger_spell then
      local data=NS.CompendiumSpellData
      local t=data and data.get(e.trigger_spell)
      note((aura==42 and "Proc" or "Trigger").." · "..(t and t.name or ("Spell "..e.trigger_spell)))
    end
    if (e.radius or 0)>0 then note("Radius "..fmt(e.radius).." yd") end
    if weapon[e.effect] then
      if not swing or (e.chain_targets or 0)>1 then swing=e end
      if e.effect==31 then multiplier=points(r,e)/100
      else
        flat=flat+points(r,e)
        weaponSpread=weaponSpread+(e.base_points or 0)*(e.variance or 0)/2
      end
    elseif kind and not (r.name=="Bloodthirst" or r.name=="Victory Rush") then
      local base=points(source,v)
      local spread=(v.base_points or 0)*(v.variance or 0)/2
      local ratio=scaling(v,source)
      local power=heals(kind,r) and (x.heal or 0) or (x.sp or 0)
      local bonus=(ratio*power+(v.ap_coefficient or 0)*(x.ap or 0))*(1+(m.powerPct or 0)/100)
      local ticks,skip
      if periodic[aura] or trigger then
        if (e.period_ms or 0)>0 and (out.duration or 0)>0 then
          ticks=floor(out.duration*1000/e.period_ms/max(.01,1+(m.tickPct or 0)/100)+.000001)
          if ticks==0 then skip=true end
        else skip=true end
        if skip then note("Unknown tick count. Periodic effect excluded.") end
      end
      if not skip and (base~=0 or bonus~=0) then
        if ratio~=0 then
          local coef=fmt(ratio*100).."%"..(ticks and "/tick" or "")
          note(coef.." of "..(heals(kind,r) and "healing power" or "spell power"))
          out.coeff=out.coeff and out.coeff.." + "..coef or coef
        end
        add(kind,base-spread,base+spread,bonus,v,ticks)
      end
    elseif buffs[aura] then
      local info=buffs[aura]
      local val=points(r,e)
      if val~=0 then
        local text=signed(round(val))..(info[2] or "")
        local label=aura==29 and stats[e.misc_value] or info[1]
        note(label.." "..text)
        if not buff then buff={label,text} end
      end
    elseif e.effect==63 then
      local pointsChanged=round(points(r,e))
      if pointsChanged~=0 then
        threat={"Threat",signed(pointsChanged)}
        note("Threat "..threat[2])
      end
    elseif e.effect==30 then
      local unit=resources[e.misc_value] or "Power"
      local val=points(r,e)/(e.misc_value==1 and 10 or 1)
      if val~=0 then
        note("Generates "..fmt(val).." "..unit:lower())
        if not buff and e.misc_value~=4 then buff={unit,signed(val)} end
      end
    elseif aura==12 or aura==26 or aura==7 or aura==5 or e.effect==68 then
      control=e.effect==68 and "Interrupt" or "Control"
    end
  end
  if swing then
    local a,b=weaponFields(r)
    local low,high=x[a],x[b]
    -- Standalone callers may supply a single range without separate hands.
    if low==nil and high==nil then low,high=x.weaponMin,x.weaponMax end
    low,high=low or 0,high or 0
    if a=="offMin" then note(fmt(100*multiplier).."% off-hand damage")
    else note(fmt(100*multiplier).."% weapon damage"..(flat~=0 and " "..signed(flat) or "")) end
    if low>0 or high>0 then
      if low<=0 then low=high elseif high<=0 then high=low end
      note("Use final weapon damage. Normalization and armor are excluded.")
      add("Damage",min(low,high)*multiplier+flat-weaponSpread,max(low,high)*multiplier+flat+weaponSpread,0,swing)
    else note("Enter weapon damage to estimate a strike.") end
  end
  if (r.proc_charges or 0)>0 then note(r.proc_charges..(r.proc_charges==1 and " charge" or " charges")) end
  if proc and (r.proc_chance or 0)>0 and r.proc_chance<=100 then note(fmt(r.proc_chance).."% proc chance") end
  buff=buff or threat
  if out.numeric then
    out.base,out.total=range(a,b),range(c,d)
    out.delta=signed(c-a)
    if d-b~=c-a then out.delta=out.delta..".."..signed(d-b) end
    out.summary=out.kind.." "..out.total
  elseif buff and not (control and (out.duration or 0)>0) then
    out.kind,out.base,out.total=buff[1],buff[2],buff[2]
    out.summary=out.kind.." "..out.total
  elseif (out.duration or 0)>0 then
    out.kind=control or "Duration"
    out.base,out.total=fmt(duration(r,level,combo,{},note)).." s",fmt(out.duration).." s"
    out.summary=(control or r.name or "Duration").." · "..out.total
  else
    out.summary=r.name or "Effect unavailable"
    note("No supported amount. Consult the spell tooltip for special rules.")
  end
  return out
end
