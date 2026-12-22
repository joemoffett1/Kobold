-- Compact class masthead. Controls belong to the shell header, never the visit.
local NS=KoboldsCandleNS
local D,W,Skin=NS.WikiClassData,NS.WikiClass,NS.Skin
local Banner={}
NS.CompendiumBanner=Banner
local floor,min,max=math.floor,math.min,math.max
local gold,ink,blue={1,.84,.48},{.97,.91,.81},{.67,.8,.91}
local trim,dark={.43,.34,.21},{.06,.095,.13}
local roles={
  [161]="Melee damage",[164]="Melee damage",[163]="Tank",
  [382]="Healing",[383]="Tank",[381]="Melee damage",
  [361]="Pet damage",[363]="Ranged damage",[362]="Ranged damage",
  [182]="Melee damage",[181]="Melee damage",[183]="Melee damage",
  [201]="Support",[202]="Healing",[203]="Ranged damage",
  [261]="Ranged damage",[263]="Melee damage",[262]="Healing",
  [283]="Ranged damage",[281]="Melee / tank",[282]="Healing"
}
local function place(obj,parent,x,y,w,h)
  obj:ClearAllPoints()
  obj:SetPoint("TOPLEFT",parent,"TOPLEFT",floor(x),-floor(y))
  obj:SetSize(max(1,floor(w)),max(1,floor(h)))
  obj:Show()
end
local function label(fs,parent,x,y,w,h,value,role,color)
  Skin.font(fs,role)
  Skin.ink(fs,color)
  fs:SetText(value)
  place(fs,parent,x,y,w,h)
end
local function control(parent)
  local b=CreateFrame("Button",nil,parent)
  b.nameText=Skin.text(b,"line")
  b.subText=Skin.text(b,"line")
  b.pic=b:CreateTexture(nil,"ARTWORK")
  b.rim=Skin.rect(b,trim)
  b.rim:Hide()
  b.pic:Hide()
  b.hover=Skin.rect(b,gold,"HIGHLIGHT",0,.12)
  b.hover:SetAllPoints(b)
  b:SetScript("OnEnter",function(self) if self.tip then Skin.tipShow(self,self.tip) end end)
  b:SetScript("OnLeave",function() Skin.tipHide() end)
  b:SetScript("OnClick",function(self) Skin.tipHide() self.run() end)
  return b
end
local function portrait(b,spec,size,active,x)
  local icon=spec and NS.WikiPage.icon(spec)
  if not icon or not (icon.file or icon.atlas) or size==0 then
    b.pic:Hide() b.rim:Hide()
    return 0
  end
  x=x or 0
  local y=floor(((tonumber(b:GetHeight()) or size)-size)/2)
  place(b.rim,b,x,y,size,size)
  Skin.fill(b.rim,active and gold or trim)
  if icon.file then b.pic:SetTexture(icon.file) b.pic:SetTexCoord(.055,.945,.055,.945)
  else b.pic:SetAtlas(icon.atlas) end
  place(b.pic,b,x+1,y+1,size-2,size-2)
  return size+5
end
local function level(a,n)
  local ctx=a.ctx
  if not ctx then return end
  n=min(60,max(1,floor(n or ctx.state.level)))
  a.edit:SetText(tostring(n))
  if n~=ctx.state.level then
    ctx.state.level,ctx.state.scroll=n,0
    ctx.refresh()
  end
end
local function create(host)
  local root=CreateFrame("Frame",nil,host)
  local a={root=root,roles={},races={},skills={},lines={}}
  Skin.rect(root,dark):SetAllPoints(root)
  local art=root:CreateTexture(nil,"BACKGROUND",nil,1)
  art:SetTexture(131861) -- Battleground loading illustration, also used by Home.
  art:SetTexCoord(.06,.94,.32,.44)
  art:SetAlpha(.17)
  art:SetAllPoints(root)
  Skin.rect(root,{.02,.09,.18},"BACKGROUND",2,.36):SetAllPoints(root)
  Skin.edge(root,trim)
  for i=1,3 do
    a.lines[i]=Skin.rect(root,blue,"BORDER",1,.2)
    a.roles[i]=control(root)
    a.skills[i]=control(root)
  end
  a.class=control(root)
  -- Expressway has no down-arrow glyph.
  for i=0,3 do
    local line=Skin.rect(a.class,gold,"ARTWORK")
    line:SetPoint("RIGHT",a.class,"RIGHT",-3-i,2-i)
    line:SetSize(7-i*2,1)
  end
  a.caption=Skin.text(root,"pgLabel",blue)
  a.players=Skin.text(root,"pgLabel",blue)
  local edit=CreateFrame("EditBox",nil,root)
  a.edit=edit
  Skin.rect(edit,dark):SetAllPoints(edit)
  Skin.edge(edit,trim)
  Skin.font(edit,"pgHead")
  Skin.ink(edit,gold)
  edit:SetTextInsets(5,2,0,0)
  edit:SetAutoFocus(false)
  edit:SetNumeric(true)
  edit:SetMaxLetters(2)
  edit:EnableMouseWheel(true)
  edit:SetScript("OnEditFocusGained",function(self) self:HighlightText() end)
  edit:SetScript("OnMouseWheel",function(_,d) if a.ctx then level(a,a.ctx.state.level+d) end end)
  edit:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
  edit:SetScript("OnEscapePressed",function(self)
    self:SetText(tostring(a.ctx.state.level))
    self:ClearFocus()
  end)
  edit:SetScript("OnEditFocusLost",function(self) level(a,tonumber(self:GetText())) end)
  edit:SetScript("OnEnter",function(self) Skin.tipShow(self,{"Preview level","Enter 1-60 or scroll to adjust."}) end)
  edit:SetScript("OnLeave",function() Skin.tipHide() end)

  local menu=CreateFrame("Frame",nil,root)
  a.menu=menu
  menu:SetFrameStrata("DIALOG")
  menu:EnableMouse(true)
  Skin.rect(menu,{.083,.074,.066}):SetAllPoints(menu)
  Skin.edge(menu,trim)
  for i,c in ipairs(D.classes()) do
    local b=control(menu)
    place(b,menu,6+((i-1)%3)*121,6+floor((i-1)/3)*34,120,33)
    local pad=portrait(b,{key="class:"..c.id},26,false,3)
    label(b.nameText,b,pad+3,0,113-pad,33,c.name,"pgBody",ink)
    b.run=function()
      menu:Hide()
      if c.id~=a.cid then a.ctx.activate({kind="class",id=c.id}) end
    end
  end
  menu:SetScript("OnEvent",function()
    if not menu:IsMouseOver() and not a.class:IsMouseOver() then menu:Hide() end
  end)
  menu:SetScript("OnShow",function(self) Skin.call(self,"RegisterEvent","GLOBAL_MOUSE_DOWN") end)
  menu:SetScript("OnHide",function(self) Skin.call(self,"UnregisterEvent","GLOBAL_MOUSE_DOWN") end)
  menu:Hide()
  a.class.run=function() menu:SetShown(not menu:IsShown()) end
  host:SetScript("OnHide",function()
    a.ctx=nil
    menu:Hide()
    edit:ClearFocus()
  end)
  return a
end

local function skills(a,ctx,x,w,h,compact)
  local groups={{"Armor",{}},{"Starting Skills",{}},{"Trained Skills",{}}}
  for _,r in ipairs(NS.CompendiumSpells.skills(a.cid,ctx.state.race,ctx.state.level)) do
    local list=groups[r.group=="Armor" and 1 or r.start and 2 or 3][2]
    local name=r.label:gsub("Two%-Handed ","2H "):gsub("One%-Handed ","1H ")
    if r.group=="Armor" and not r.start then
      local n=r.cells[2]:match("Level (%d+)")
      if n then name=name.." ("..n..")" end
    end
    list[#list+1]=r.locked and ("|cffff8c78"..name.."|r") or name
  end
  local step=(h-6)/3
  local indent=compact and 79 or 95
  for i,g in ipairs(groups) do
    local b=a.skills[i]
    place(b,a.root,x,3+(i-1)*step,w,step)
    local words=table.concat(g[2],", ")
    local role=compact and "pgLabel" or "line"
    label(b.nameText,b,0,0,indent-2,step,g[1],role,blue)
    label(b.subText,b,indent,0,w-indent,step,words,role,ink)
    local n=#g[2]
    while n>1 and Skin.textWidth(b.subText,role)>w-indent-3 do
      n=n-1
      b.subText:SetText(table.concat(g[2],", ",1,n).."  +"..(#g[2]-n))
    end
    b.tip={g[1],words,"Open Skills for requirements"}
    b.run=function()
      ctx.state.query,ctx.state.pick,ctx.state.scroll="",nil,0
      NS.Wiki.setTab("skills")
    end
  end
end

function Banner.draw(host,ctx,x,y,w,h,cid)
  local a=type(host.classBanner)=="table" and host.classBanner or create(host)
  host.classBanner=a
  a.ctx,a.cid=ctx,cid
  local root,c,s=a.root,D.class(cid),ctx.state
  local compact=w<1100
  local gap=compact and 6 or 13
  local classW=compact and 94 or 149
  local levelW=compact and 47 or 56
  local roleW=min(139,floor(w*(compact and .091 or .096)))
  local races=D.racesOfClass(cid)
  local raceW=max(compact and 105 or 145,#races*(compact and 21 or 28))
  place(root,host,x,y,w,h)
  a.menu:ClearAllPoints()
  a.menu:SetPoint("TOPLEFT",root,"BOTTOMLEFT",0,-2)
  a.menu:SetSize(375,12+math.ceil(#D.classes()/3)*34)
  a.menu:Hide()
  place(a.class,root,gap,0,classW,h)
  local offset=portrait(a.class,{key="class:"..cid},compact and 0 or 33)
  label(a.class.nameText,a.class,offset,0,classW-offset-12,h,c.name,compact and "pgHead" or "pgTitle",gold)
  local left=gap+classW
  label(a.caption,root,left,h/2-19,levelW,14,"PREVIEW","pgLabel",blue)
  place(a.edit,root,left,h/2-3,levelW,22)
  if not a.edit:HasFocus() then a.edit:SetText(tostring(s.level)) end
  left=left+levelW+gap
  local function separator(i)
    place(a.lines[i],root,left,7,1,h-14)
    left=left+gap
  end
  separator(1)
  local trees=D.trees(cid)
  for i,b in ipairs(a.roles) do
    local t=trees[i]
    if t then
      local role=roles[t.id] or "Ranged damage"
      local color=role=="Healing" and {.59,.87,.72} or role:match("^Melee") and {1,.8,.56} or blue
      place(b,root,left,0,roleW-2,h)
      local pad=portrait(b,t.icon,compact and 0 or 24)
      label(b.nameText,b,pad,h/2-16,roleW-pad-3,16,t.name,compact and "line" or "pgBody",ink)
      label(b.subText,b,pad,h/2,roleW-pad-3,16,role,compact and "pgLabel" or "line",color)
      b.tip={t.name,"Open talents"}
      b.run=function()
        s.tree,s.pick,s.query,s.scroll=t.id,nil,"",0
        if ctx.tab=="talents" then ctx.refresh() else NS.Wiki.setTab("talents") end
      end
    else b:Hide() end
    left=left+roleW
  end
  separator(2)
  label(a.players,root,left,h/2-19,raceW,14,"PLAYABLE RACES","pgLabel",blue)
  local step=min(compact and 21 or 28,floor(raceW/max(1,#races)))
  for i,r in ipairs(races) do
    local b=a.races[i] or control(root)
    a.races[i]=b
    local active=s.race==r.id
    local size=step-(active and 1 or 3)
    place(b,root,left+(i-1)*step,h/2+9-size/2,size,size)
    if W.PORTRAIT[r.file] then
      portrait(b,W.raceIcon(r),size,active)
      b.pic:SetAlpha(active and 1 or .78)
      b.nameText:Hide()
    else
      b.pic:Hide()
      place(b.rim,b,0,0,size,size)
      Skin.fill(b.rim,active and trim or {.09,.17,.21})
      local initials=r.name:gsub("(%S)%S*%s*","%1")
      label(b.nameText,b,0,0,size,size,initials,"pgLabel",active and gold or blue)
      b.nameText:SetJustifyH("CENTER")
    end
    b.tip={r.name,"Preview this race"}
    b.run=function()
      s.race,s.scroll=r.id,0
      if cid==7 and (not ctx.tab or ctx.tab=="over" or ctx.tab=="spells") then
        s.modifierTab,s.modifierTop,s.modifierMenu=2,1,nil
      end
      ctx.refresh()
    end
  end
  for i=#races+1,#a.races do a.races[i]:Hide() end
  left=left+raceW+gap
  separator(3)
  skills(a,ctx,left,w-left-gap,h,compact)
end
