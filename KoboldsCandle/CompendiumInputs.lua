-- Per-canvas numeric controls. The simulation owns validation and persistence.
local NS=KoboldsCandleNS
local I={}
NS.CompendiumInputs=I
local floor,min,max=math.floor,math.min,math.max
local paper,gold,edge={.94,.88,.78},{1,.84,.48},{.36,.28,.17}
local panel,well={.135,.11,.092},{.056,.046,.04}
local labels={
  crit="Crit (%)",hitDamage="Hit damage",bleedDamage="Bleed damage",
  level="Level",sp="Spell power",heal="Healing",ap="Attack power",
  weaponMin="Min hit",weaponMax="Max hit",speed="Speed (s)",
  offMin="Off-hand min",offMax="Off-hand max",energy="Extra energy",
  combo="Combo pts",rage="Rage",targets="Targets",baseMana="Base mana",
  maxMana="Max mana",intellect="Intellect",spirit="Spirit",block="Block value"
}
local help={
  crit="Critical strike chance as a percentage.",
  hitDamage="Damage dealt during Death Mark, excluding bleeds.",
  bleedDamage="Bleed damage during Death Mark. Counts twice.",
  weaponMin="Minimum damage per swing, including attack power.",
  weaponMax="Maximum damage per swing, including attack power.",
  offMin="Minimum off-hand damage per swing.",
  offMax="Maximum off-hand damage per swing.",
  speed="Seconds between weapon swings.",heal="Bonus healing.",
  baseMana="Mana before gear and Intellect bonuses.",
  maxMana="Total mana including gear and Intellect."
}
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
    local value=a.sim.inputs[a.key] or 0
    if a.key=="speed" then value=floor(value*100+d*10+.5)/100
    else value=value+d end
    commit(e,max(0,value))
    if e.binding then e:SetText(tostring(e.binding.sim.inputs[e.binding.key] or 0)) end
  end
end
local function create(host)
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
    skin.edgeColour(border,gold)
    self:HighlightText()
  end)
  e:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
  e:SetScript("OnEscapePressed",function(self)
    if self.binding then self:SetText(tostring(self.binding.sim.inputs[self.binding.key] or 0)) end
    self:ClearFocus()
  end)
  e:SetScript("OnEditFocusLost",function(self)
    skin.edgeColour(border,edge)
    local s=self:GetText() or ""
    local valid=s:match("^%d+$") or (self.binding and self.binding.key=="speed" and s:match("^%d*%.%d*$"))
    commit(self,valid and tonumber(s))
  end)
  e:SetScript("OnEnter",function(self)
    if self.binding then skin.tipShow(self,self.binding.tip) end
  end)
  e:SetScript("OnLeave",function() skin.tipHide() end)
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
function I.draw(pool,host,ctx,sim,x,y,w,h,tile)
  local keys=sim.inputKeys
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
    local full=labels[key] or key:gsub("(%l)(%u)","%1 %2"):gsub("^%l",string.upper)
    local tip={full,help[key] or "Preview value","Enter to apply, Escape to cancel or scroll to adjust."}
    local e=edits[i] or create(host)
    edits[i]=e
    if type(e.binding)=="table" and e.binding.key~=key then release(e) end
    e.binding={key=key,sim=sim,refresh=ctx.refresh,tip=tip}
    local left=x+(i-1)*stride
    tile(left,y,stride-60,h,{label=full,tip=tip,role=stride<155 and "small" or "line",
      bg=panel,color=paper,wheel=function(d) wheel(e,d) end})
    e:ClearAllPoints()
    e:SetPoint("TOPLEFT",host,"TOPLEFT",left+stride-60,-y-2)
    e:SetSize(56,h-4)
    if e:HasFocus()~=true then
      e:SetNumeric(key~="speed")
      e:SetText(tostring(sim.inputs[key] or 0))
    end
    e:Show()
  end
  for i=shown+1,#edits do release(edits[i]) end
end
