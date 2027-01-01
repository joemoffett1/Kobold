-- Realm racial spell IDs, icons and amounts from spell, spell_text,
-- spell_detail and spell_effect in kobold-db/out/rows. Check the live
-- race/class index first. No button should alter a normal hit by default.
local NS=KoboldsCandleNS

-- Eureka! Each class has a different family and two independent masks
-- (SpellMod cost 14, amount 0). Never infer coverage from class alone.
local eureka={
  [1]={1259813,4,{1784679630,5,1},{1784679630,5,1}},
  [4]={1259812,8,{100794910,2097408,4},{100794910,2097408}},
  [5]={1259823,6,{150224528,8388614},{150224528,8486918}},
  [8]={1259817,3,{549591799,4096},{551688947,4096,0,8}},
  [9]={1259821,5,{541165,8650880},{524773,8388736}}
}
local function intersects(a,b)
  if not a then return false end
  for i,mask in ipairs(b) do
    local n=a[i] or 0
    while mask>0 do
      if n%2==1 and mask%2==1 then return true end
      n,mask=math.floor(n/2),math.floor(mask/2)
    end
  end
  return false
end
local function types(raw)
  local hit,heal,dot=false,false,false
  for _,e in ipairs(raw.effects or {}) do
    if e.aura==23 and e.trigger_spell and NS.CompendiumSpellData then
      local child=NS.CompendiumSpellData.get(e.trigger_spell)
      for _,trigger in ipairs(child and child.effects or {}) do
        if trigger.effect==2 or trigger.effect==9 or trigger.effect==10 then
          e=trigger
          dot=true
          break
        end
      end
    end
    local k=e.effect
    if k==2 or k==9 or k==17 or k==58 or k==121 or k==31 then hit=true end
    if k==10 or e.aura==8 then heal=true end
    if e.aura==3 or e.aura==53 then hit=true end
    if e.aura==3 or e.aura==8 or e.aura==53 then dot=true end
  end
  return hit,heal,dot
end

local indirect={[5308]=true,[20616]=true,[1241582]=true,[1293525]=true,[23892]=true,[402927]=true,
  -- Holy Shock chooses between its offensive and healing children at preview time.
  [20473]=true,
  -- Hunter channel and trap placements refer to separate damage records.
  [1510]=true,[13795]=true,[13813]=true}
function NS.CompendiumRacials(cid,base,id,race,raw,extra)
  local D=NS.WikiClassData
  if not race or not raw or not D or not D.racials then return end
  local allowed={}
  for _,t in ipairs(D.racials(race,cid)) do allowed[t.spell]=true end
  local controls,notes={},{}
  local function toggle(spell,label,icon,effect,key,value)
    if not allowed[spell] then return end
    controls[#controls+1]={id="racial"..spell,label=label,icon=icon,max=1,effect=effect,
      apply=type(key)=="function" and key or function(m,n)
        m[key]=(m[key] or 0)+value*n
      end}
  end
  local function note(spell,label,icon,effect)
    if allowed[spell] then notes[#notes+1]={label=label,icon=icon,effect=effect} end
  end
  local hit,heal,dot=types(raw)
  hit=hit or indirect[base]
  if hit then
    toggle(20557,"Beast Slaying",134357,"+5% vs beasts","damagePct",5)
    toggle(1259721,"Big Game Hunter",135614,"+5% vs beasts","damagePct",5)
    toggle(1259707,"Elemental Insight",4630367,"+5% vs elementals","damagePct",5)
    note(1259719,"Artisan's Precision",133046,"+1% hit chance. Damage assumes a hit.")
    for _,spell in ipairs({1260189,1260201}) do
      note(spell,"Touch of the Grave",136157,"Separate health drain proc. Excluded from normal hits.")
    end
  end
  if hit or heal then
    note(20597,"Ruthless",132292,"+1% critical chance. Normal hit shown.")
    note(1259799,"Elune's Light",136057,"+10% critical chance while active. Normal hit shown.")
  end
  -- Multi-Shot's windup and Volley's channel each shorten with haste
  -- despite both having a zero cast-time field.
  local hunterHaste=cid==3 and (base==2643 or base==1510)
  if ((raw.cast_ms or 0)>0 or hunterHaste) and (hit or heal or (raw.family or 0)>0) then
    toggle(20554,"Berserking",135727,"+10% cast speed for 15 sec","hastePct",10)
    toggle(1259710,"Wind Blessed",463565,"+2% cast speed","hastePct",2)
  end
  if allowed[20572] then
    local keys=NS.CompendiumEngine.inputs(raw)
    for _,key in ipairs(extra or {}) do keys[#keys+1]=key end
    for _,key in ipairs(keys) do
      if key=="sp" or key=="heal" or key=="ap" then
        toggle(20572,"Blood Fury",135726,"+10% AP and spell power for 15 sec","powerPct",10)
        break
      end
    end
  end
  local r=eureka[cid]
  if r and allowed[r[1]] and raw.family==r[2] and (hit or cid==5 and heal) and (not dot or cid==8) then
    local cost=intersects(raw.family_mask,r[3]) and #(raw.costs or {})>0
    local amount=intersects(raw.family_mask,r[4])
    if cost or amount then
      toggle(r[1],"Eureka!",4226119,(cost and "-10% cost " or "")..(amount and "+10% amount " or "").."for 8 sec",
        function(m,n)
          if cost then m.costPct=(m.costPct or 0)-10*n end
          if amount then m.amountPct=(m.amountPct or 0)+10*n end
        end)
    end
  end
  if #controls+#notes>0 then return {modifiers=controls,other=notes} end
end
