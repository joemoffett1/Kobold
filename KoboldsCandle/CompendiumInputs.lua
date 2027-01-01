-- Per-canvas numeric controls. The simulation owns validation and persistence.
local NS=KoboldsCandleNS
local I={}
NS.CompendiumInputs=I
local floor,min,max=math.floor,math.min,math.max
local paper,gold,edge={.94,.88,.78},{1,.84,.48},{.36,.28,.17}
local panel,well={.135,.11,.092},{.056,.046,.04}
local labels={
  crit="Crit (%)",hitDamage="Hit damage",bleedDamage="Bleed damage",
  shadowDamage="Shadow damage",baseHealth="Base health",maxHealth="Max health",
  level="Level",sp="Spell power",heal="Healing power",ap="Attack power",
  weaponMin="Min hit",weaponMax="Max hit",speed="Speed (s)",
  offMin="Off-hand min",offMax="Off-hand max",energy="Extra energy",
  combo="Combo pts",rage="Rage",targets="Targets",baseMana="Base mana",
  maxMana="Max mana",intellect="Intellect",spirit="Spirit",block="Block value"
}
local help={
  sp="Spell power before the modifiers selected below.",
  crit="Critical strike chance as a percentage.",
  hitDamage="Damage dealt while the effect is active. Enter Death Mark bleed damage separately.",
  shadowDamage="Actual Shadow damage dealt to the afflicted target. Include bonuses once.",
  baseHealth="Base health before Stamina, gear and buffs.",
  maxHealth="Maximum health before this effect, including gear and buffs.",
  bleedDamage="Bleed damage during Death Mark. Counts twice.",
  weaponMin="Minimum damage per swing, including attack power.",
  weaponMax="Maximum damage per swing, including attack power.",
  offMin="Minimum off-hand damage per swing.",
  offMax="Maximum off-hand damage per swing.",
  speed="Seconds between weapon swings.",heal="Bonus healing.",
  baseMana="Mana before gear and Intellect bonuses.",
  maxMana="Total mana including gear and Intellect."
}
function I.label(key)
  return labels[key] or key:gsub("(%l)(%u)","%1 %2"):gsub("^%l",string.upper)
end
local function read(e)
  local s=e:GetText() or ""
  if s:match("^%d+$") or (e.binding and e.binding.key=="speed" and s:match("^%d*%.%d*$")) then
    return tonumber(s)
  end
end
local function commit(e,n)
  local a=e.binding
  if not a then return end
  local old=a.sim.inputs[a.key] or 0
  if n and n~=old then
    a.sim.setInput(a.key,n)
    a.refresh()
  end
  if e.binding==a then e:SetText(tostring(a.sim.inputs[a.key] or 0)) end
end
local function wheel(e,d)
  local a=e.binding
  if a then
    local value=e:HasFocus() and read(e) or a.sim.inputs[a.key] or 0
    if a.key=="speed" then value=floor(value*100+d*10+.5)/100
    else value=value+d end
    commit(e,max(0,value))
    if e.binding then e:SetText(tostring(e.binding.sim.inputs[e.binding.key] or 0)) end
  end
end
local function create(host,pool)
  local e=CreateFrame("EditBox",nil,host)
  local skin=NS.Skin
  skin.rect(e,well):SetAllPoints(e)
  local border=skin.edge(e,edge)
  skin.font(e,"input")
  skin.ink(e,gold)
  e:SetAutoFocus(false)
  e:SetTextInsets(4,2,0,0)
  e:SetMaxLetters(6)
  e:EnableMouseWheel(true)
  e:SetScript("OnMouseWheel",wheel)
  e:SetScript("OnEditFocusGained",function(self)
    pool.focused=self
    skin.edgeColour(border,gold)
    self:HighlightText()
  end)
  e:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
  e:SetScript("OnEscapePressed",function(self)
    if self.binding then self:SetText(tostring(self.binding.sim.inputs[self.binding.key] or 0)) end
    self:ClearFocus()
  end)
  e:SetScript("OnEditFocusLost",function(self)
    if pool.focused==self then pool.focused=nil end
    skin.edgeColour(border,edge)
    commit(self,read(self))
  end)
  e:SetScript("OnEnter",function(self)
    if self.binding then
      self.showingTip=true
      skin.tipShow(self,self.binding.tip)
    end
  end)
  local function leave(self)
    if self.showingTip then self.showingTip=nil skin.tipHide() end
  end
  e:SetScript("OnLeave",leave)
  e:SetScript("OnHide",function(self)
    -- A tab switch hides the whole canvas without rebinding these fields.
    -- Never submit a draft into a visit that just left the screen.
    self.binding=nil
    if pool.focused==self then pool.focused=nil end
    self:ClearFocus()
    leave(self)
  end)
  return e
end
local function release(e)
  e.binding=nil
  e:ClearFocus()
  e:Hide()
end
function I.hide(pool)
  for _,e in ipairs(pool.statEdits or {}) do release(e) end
end
-- Use the same well for damage and healing, including Shaman's custom
-- formulas. A hybrid with both inputs keeps its secondary field in the row.
function I.split(sim)
  if not sim then return nil,{} end
  local key=sim.inputs.sp~=nil and "sp" or sim.inputs.heal~=nil and "heal" or nil
  local other={}
  for _,k in ipairs(sim.inputKeys or {}) do
    if k~=key then other[#other+1]=k end
  end
  return key,other
end
local function bind(e,host,ctx,sim,key,x,y,w,h,tile,align)
  local ranged=key=="ap" and sim.raw and sim.raw.class_id==3
  local full=ranged and "Ranged AP" or I.label(key)
  local tip={full,ranged and "Ranged attack power before these bonuses." or help[key] or "Preview value",
    "Enter to apply, Escape to cancel or scroll to adjust."}
  if e.binding and (e.binding.key~=key or e.binding.visit~=ctx.state) then release(e) end
  e.binding={key=key,sim=sim,refresh=ctx.refresh,tip=tip,visit=ctx.state}
  tile(x,y,w-60,h,{label=full,tip=tip,role=w<155 and "small" or "line",align=align,
    bg=panel,color=paper,wheel=function(d) wheel(e,d) end})
  -- A larger spell grid can allocate its backing tile after a pooled input.
  -- Keep every edit one frame level above the host's buttons.
  local layer=host.GetFrameLevel and host:GetFrameLevel()
  if layer then e:SetFrameLevel(layer+2) end
  e:ClearAllPoints()
  e:SetPoint("TOPLEFT",host,"TOPLEFT",x+w-60,-y-2)
  e:SetSize(56,h-4)
  if e:HasFocus()~=true then
    e:SetNumeric(key~="speed")
    e:SetMaxLetters((key=="sp" or key=="heal") and 4 or 6)
    e:SetText(tostring(sim.inputs[key] or 0))
  end
  e:Show()
end
function I.power(pool,host,ctx,sim,key,right,y,tile)
  if not key then
    if pool.power then release(pool.power) end
    return
  end
  pool.power=pool.power or create(host,pool)
  bind(pool.power,host,ctx,sim,key,right-198,y,150,24,tile,"RIGHT")
end
function I.draw(pool,host,ctx,sim,x,y,w,h,tile,keys)
  keys=keys or sim.inputKeys
  if not keys or #keys==0 then I.hide(pool) return end
  local edits=pool.statEdits or {}
  pool.statEdits=edits
  local count=max(1,floor(w/155))
  if #keys>count then count=max(1,floor((w-60)/140)) end
  local pages=math.ceil(#keys/count)
  local signature=table.concat(keys,"/")
  if pool.statKeys~=signature or pool.statVisit~=ctx.state then
    pool.statKeys,pool.statVisit,pool.statPage=signature,ctx.state,1
    I.hide(pool)
  end
  local page=min(pool.statPage,pages)
  if pages>1 then
    w=w-60
    for i,d in ipairs({-1,1}) do
      tile(x+w+(i-1)*30,y+2,28,h-4,{label=d<0 and "<" or ">",align="CENTER",color=gold,
        tip="Inputs "..page.." / "..pages,action=function()
          pool.statPage=(page-1+d)%pages+1
          ctx.refresh()
        end})
    end
  end
  local first=(page-1)*count+1
  local shown=min(count,#keys-first+1)
  local stride=min(185,floor(w/shown))
  for i=1,shown do
    local key=keys[first+i-1]
    local e=edits[i] or create(host,pool)
    edits[i]=e
    bind(e,host,ctx,sim,key,x+(i-1)*stride,y,stride,h,tile,key=="heal" and "RIGHT" or nil)
  end
  for i=shown+1,#edits do release(edits[i]) end
end
