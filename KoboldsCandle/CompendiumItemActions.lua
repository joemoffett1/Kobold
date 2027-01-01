-- Common item behavior for native rows, cards, icons and preview headers.
-- No navigation or chat insertion from a tooltip, repaint or keyboard shortcut.
local N=KoboldsCandleNS
local Skin=N.Skin
local A={}
N.CompendiumItemActions=A
local over
local function valid(id)
  return type(id)=="number" and id>0 and id%1==0 and id
end
function A.id(info)
  if type(info)~="table" then return end
  if valid(info.item) then return info.item end
  for _,key in ipairs({"action","preview"}) do
    local target=info[key]
    if type(target)=="table" and target.kind=="item" and valid(target.id) then return target.id end
  end
  if info.kind=="item" then return valid(info.id) end
end
function A.bindRow(button,row,hint)
  local id=A.id(row)
  if not id then return A.bind(button,nil) end
  local target=row
  if type(row.action)=="table" and row.action.kind=="item" and row.action.id==id then target=row.action
  elseif type(row.preview)=="table" and row.preview.kind=="item" and row.preview.id==id then target=row.preview end
  local variant=row.itemVariant or target.kind=="item" and target.variant or nil
  A.bind(button,id,row.tip or row.label,variant,row.itemNote,hint,row.questReward or target.questReward)
  return id
end
function A.leave(b)
  if over~=b then return false end
  over=nil
  local tip=rawget(_G,"GameTooltip")
  if tip then
    local ok,owner=Skin.call(tip,"GetOwner")
    if ok and owner and owner~=b then return true end
  end
  Skin.tipHide()
  return true
end
function A.enter(b,id,lines,variant)
  if not b then return false end
  local state=rawget(b,"candleItem")
  if not id and state then id,lines,variant=state.id,state.lines,state.variant end
  if not valid(id) then return false end
  if over then A.leave(over) end
  over=b
  if variant then variant=N.Game.itemVariant(id,variant) end
  -- Reuse the quest-reward tooltip and client-validated item strings.
  local tip=N.QuestSheet
  if tip and tip.itemTip and tip.itemTip(b,id,nil,variant) then
    local T=rawget(_G,"GameTooltip")
    Skin.call(T,"AddLine","Shift-click to link in open chat",.85,.74,.5,true)
    if state and state.note then Skin.call(T,"AddLine",state.note,1,.84,.47,true) end
    if state and state.hint then Skin.call(T,"AddLine",state.hint,1,.84,.47,true) end
    Skin.call(T,"Show")
    return true
  end
  if type(lines)~="table" then lines={lines or ("Item "..id)} end
  Skin.tipShow(b,lines)
  return true
end
function A.bind(b,id,lines,variant,note,hint,questReward)
  local current=rawget(b,"candleItem")
  if not valid(id) then
    if current then A.leave(b) b.candleItem=nil end
    return
  end
  if variant then variant=N.Game.itemVariant(id,variant) or variant end
  local changed=not current or current.id~=id or current.variant~=variant or current.note~=note or current.hint~=hint
  current=current or {}
  current.id,current.lines,current.variant,current.note,current.hint=id,lines,variant,note,hint
  current.questReward=questReward==true
  b.candleItem=current
  if changed and over==b then A.enter(b) end
end
function A.wire(b,ordinary)
  b:SetScript("OnClick", function(self,button)
    local item=rawget(self,"candleItem")
    if item and self.IsVisible and self:IsVisible()==false then return end
    if item and button=="LeftButton" then
      if Skin.itemPress(button,item.id,item.questReward,item.variant) then return end
    end
    if ordinary then return ordinary(self,button) end
  end)
end
-- For controls entirely devoted to one item. Mixed-use controls can call
-- bind, enter and leave independently and keep their non-item behavior.
function A.target(b,ordinary)
  A.wire(b,ordinary)
  b:SetScript("OnEnter",function(self) A.enter(self) end)
  b:SetScript("OnLeave",function(self) A.leave(self) end)
  b:SetScript("OnHide",function(self) A.leave(self) end)
end
