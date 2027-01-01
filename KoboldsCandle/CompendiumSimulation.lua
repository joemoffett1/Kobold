-- A visit holds only scalar settings. The selected spell owns its decoded
-- records and modifiers. No catalogue-wide calculation when the UI opens.
local NS=KoboldsCandleNS
local S={}
NS.CompendiumSimulation=S
NS.CompendiumRules={}
local floor,min,max=math.floor,math.min,math.max
local defaults={sp=100,heal=100,targets=1,combo=1,speed=2,rage=30,weaponMin=90,weaponMax=140,
  offMin=45,offMax=70,ap=500,block=100,spirit=100,baseMana=1600,maxMana=3600,intellect=160}
local limits={level=60,combo=5,rage=100,crit=100,energy=65,targets=40,speed=20,sp=9999,heal=9999}
local lower={level=1,combo=1,targets=1,speed=.1}
local channels={[10]=true,[136]=true,[689]=true,[740]=true,[755]=true,[1120]=true,
  [1510]=true,[1949]=true,[5138]=true,[5143]=true,[5740]=true,[12051]=true,
  [16914]=true,[17311]=true,[1240720]=true,[1316697]=true}
local function valid(key,n)
  n=tonumber(n) or defaults[key] or 0
  if n~=n then n=0 end
  local scale=key=="speed" and 100 or 1
  return floor(max(lower[key] or 0,min(limits[key] or 99999,n))*scale+.5)/scale
end
local function inputField(k)
  if k=="sp" then return "previewPower" end
  if k=="level" then return "level" end
  return "calcInput_"..k
end
local function normalize(s)
  return s:lower():gsub("[^a-z0-9]","")
end

function S.build(cid,base,id,state,race)
  local original=cid==7 and NS.CompendiumBonuses.build(id,state,race)
  if original then return original end
  local raw=NS.CompendiumSpellData.get(id)
  if not raw then return end
  local E=NS.CompendiumEngine
  local sim={family=base,universal=true,raw=raw,enabled=state.previewBonuses~=false,
    inputs={},inputKeys={},talents={},modifiers={},other={}}
  local seen,controls={},{}
  local function input(key)
    if sim.inputs[key]~=nil then return end
    if defaults[key] and state[inputField(key)]==nil then sim.example=true end
    sim.inputs[key]=valid(key,state[inputField(key)])
    if key~="level" then sim.inputKeys[#sim.inputKeys+1]=key end
  end
  input("level")
  for _,k in ipairs(E.inputs(raw)) do input(k) end
  function sim.setInput(k,n)
    if sim.inputs[k]==nil then return end
    sim.inputs[k]=valid(k,n)
    state[inputField(k)]=sim.inputs[k]
  end
  function sim.setEnabled(on)
    sim.enabled=not not on
    state.previewBonuses=sim.enabled
  end
  local function include(group,source,prefix)
    for _,row in ipairs(source or {}) do
      local key=normalize(row.label)
      if not seen[key] then
        seen[key]=true
        local t={}
        for k,v in pairs(row) do t[k]=v end
        if row.apply then
          local field=prefix..row.id
          t.max=row.max or 1
          local suggested=cid==7 and NS.CompendiumBonuses.suggested(row.id) or 0
          t.points=min(t.max,max(0,tonumber(state[field]) or suggested))
          function t.set(n)
            t.points=max(0,min(t.max,floor(n)))
            state[field]=t.points
          end
          controls[#controls+1]=t
        end
        group[#group+1]=t
      end
    end
  end
  local class=NS.CompendiumRules[cid]
  local rules=class and class(base,id,race,raw) or {}
  local racial=NS.CompendiumRacials(cid,base,id,race,raw,rules.inputs) or {}
  local classKey=cid==7 and "preview_" or "calc_"..cid.."_"
  local raceKey=classKey.."race_"..tostring(race).."_"
  for _,source in ipairs({rules,racial}) do
    for _,k in ipairs(source.inputs or {}) do input(k) end
  end
  include(sim.talents,rules.talents,classKey)
  include(sim.modifiers,rules.modifiers,classKey)
  include(sim.modifiers,racial.modifiers,raceKey)
  include(sim.other,rules.other)
  include(sim.other,racial.other)
  include(sim.other,NS.CompendiumTalentHints(cid,base,id,raw))
  function sim.reset()
    for _,t in ipairs(controls) do t.set(0) end
  end
  function sim.estimate(rankId)
    local r=rankId==id and raw or NS.CompendiumSpellData.get(rankId)
    if not r then return end
    local mods={}
    if sim.enabled then
      for _,t in ipairs(controls) do
        if t.points>0 then t.apply(mods,t.points,sim.inputs,r) end
      end
    end
    local result=E.estimate(r,sim.inputs,mods)
    if rules.adjust then rules.adjust(result,sim.inputs,mods,r) end
    if sim.enabled and racial.adjust then racial.adjust(result,sim.inputs,mods,r) end
    result.channel=channels[base] and (result.duration or 0)>0
    for i=#result.notes,1,-1 do
      if result.notes[i]:find("^No supported amount") then table.remove(result.notes,i) end
    end
    if rankId==id then result.description=NS.CompendiumDescription.text(r,sim.inputs,result) end
    return result
  end
  return sim
end
