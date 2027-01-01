-- Candle's dark navigation, inset tables and single gold selection.
local _, L = ...
local K = {}
L.K = K
local floor,max,min = math.floor,math.max,math.min
local function rgb(hex)
  return {tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255}
end
local C = {
  base=rgb("201e1b"),bar=rgb("191715"),panel=rgb("292520"),band=rgb("302921"),
  tree=rgb("161412"),line=rgb("393127"),edge=rgb("574830"),metal=rgb("8a7445"),
  well=rgb("110f0e"),row=rgb("201e1b"),alt=rgb("24211f"),lit=rgb("3b3020"),
  top=rgb("342c22"),ink=rgb("f4e9d1"),dim=rgb("c3b497"),title=rgb("fff3da"),
  gold=rgb("f4c45e"),live=rgb("97da86"),bad=rgb("f89a80"),black=rgb("090706"),
  partial=rgb("eeba74"),link=rgb("93c7f7"),accent=rgb("dfab45"),dark=rgb("241707")
}
K.c = C
local grades = {
  [0]={.67,.64,.59},[1]=C.ink,[2]={.63,.829,.291},[3]={.527,.739,1},
  [4]={.821,.567,1},[5]={1,.575,.218},
}
function K.quality(rank) return grades[rank] or C.ink end
local art = "Interface\\AddOns\\KoboldsLoot\\Art\\"
local face = "Interface\\AddOns\\KoboldsCandle\\Fonts\\Expressway.ttf"
local title = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local small = "Fonts\\ARIALN.TTF"

function K.at(o,p,x,y,w,h)
  o:ClearAllPoints()
  -- The tracker opts in to physical pixels. Snap opposite edges together
  -- so adjacent backgrounds share a boundary, including at fractional scale.
  local grid=p.lootPixelScale
  if grid then
    o.lootPixelScale=grid
    local l,t=floor(x*grid+.5),floor(y*grid+.5)
    local r,b=floor((x+w)*grid+.5),floor((y+h)*grid+.5)
    o:SetPoint("TOPLEFT",p,"TOPLEFT",l/grid,-t/grid)
    o:SetSize(max(1,r-l)/grid,max(1,b-t)/grid)
    return
  end
  o:SetPoint("TOPLEFT",p,"TOPLEFT",floor(x),-floor(y))
  o:SetSize(max(1,floor(w)),max(1,floor(h)))
end

-- Prefer Candle's face when present. The standalone folder uses game fonts.
function K.font(t,size,serif,outline)
  local useFace = not serif and rawget(_G,"KoboldsCandleNS")~=nil
  local font = serif and title or useFace and face or small
  local flags = outline and "OUTLINE" or ""
  if t.lootFont==font and t.lootSize==size and t.lootFlags==flags then return end
  t.lootFont,t.lootSize,t.lootFlags = font,size,flags
  if not L.call(t.SetFont,t,font,size,flags) then
    if not L.call(t.SetFont,t,small,size+1,flags) then L.call(t.SetFont,t,title,size,flags) end
  end
end

-- Regions have stable names per row. Relayout never allocates another set,
-- and edit boxes are kept separate so typing survives each repaint.
local function region(p,key,kind,layer,order)
  if not p.lootParts then p.lootParts={} end
  local t = p.lootParts[key]
  if not t then
    if kind=="text" then
      t = p:CreateFontString(nil,"OVERLAY")
      t:SetWordWrap(false)
      t:SetShadowColor(0,0,0,.92)
      t:SetShadowOffset(1,-1)
    else t = p:CreateTexture(nil,layer or "BACKGROUND",nil,order or 0) end
    p.lootParts[key] = t
  end
  t:Show()
  return t
end

function K.clear(p)
  if p.lootParts then for _,t in pairs(p.lootParts) do t:Hide() end end
end

function K.text(p,key,x,y,w,h,s,c,size,align,serif,outline)
  local t = region(p,key,"text")
  K.at(t,p,x,y,w,h)
  K.font(t,size or 14,serif,outline)
  t:SetJustifyH(align or "LEFT")
  t:SetTextColor(unpack(c or C.ink))
  t:SetText(s or "")
  return t
end

function K.block(p,key,x,y,w,h,c,a,order)
  local t = region(p,key,"fill","BACKGROUND",order)
  K.at(t,p,x,y,w,h)
  t:SetColorTexture(c[1],c[2],c[3],a or 1)
  return t
end

function K.image(p,key,x,y,w,h,path,l,r,t,b,layer,order)
  local tex = region(p,key,"texture",layer or "ARTWORK",order)
  K.at(tex,p,x,y,w,h)
  tex:SetTexture(path)
  tex:SetTexCoord(l or 0,r or 1,t or 0,b or 1)
  return tex
end

function K.fade(p,key,x,y,w,h,c,alpha,side)
  local tex=K.image(p,key,x,y,w,h,art.."Fade.tga",0,1,0,1,"BACKGROUND",4)
  if side=="left" then tex:SetTexCoord(0,0, 1,0, 0,1, 1,1)
  elseif side=="right" then tex:SetTexCoord(0,1, 1,1, 0,0, 1,0)
  elseif side=="bottom" then tex:SetTexCoord(0,1,1,0) end
  tex:SetVertexColor(c[1],c[2],c[3],alpha)
  return tex
end

function K.frame(parent,name,kind)
  local frame = CreateFrame(kind or "Frame",name,parent)
  frame:Show()
  return frame
end

function K.plate(p,parent,x,y,w,h,color,edge)
  K.at(p,parent,x,y,w,h)
  K.block(p,"rim",0,0,w,h,edge or C.edge,1,-8)
  K.block(p,"bg",1,1,w-2,h-2,color or C.panel,1,-7)
  p:Show()
end

function K.window(name,point,x,y)
  local f = CreateFrame("Frame",name,UIParent)
  f:Hide()
  f:SetPoint(point,UIParent,point,x,y)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart",function(self) self:StartMoving() end)
  f:SetScript("OnDragStop",function(self)
    self:StopMovingOrSizing()
    if self.onMoved then self.onMoved() end
  end)
  return f
end

function K.tip(b,line)
  local t = rawget(_G,"GameTooltip")
  if not t then return end
  t:SetOwner(b,"ANCHOR_RIGHT")
  if type(line)=="table" and line.id then
    local link=line.link
    if link and L.itemLink(link)~=line.id then link=nil end
    L.call(t.SetHyperlink,t,link or "item:"..line.id)
  elseif type(line)=="number" then L.call(t.SetHyperlink,t,"item:"..line)
  else t:SetText(line,1,.92,.76,1,true) end
  t:Show()
end
function K.untip() if GameTooltip then GameTooltip:Hide() end end

function K.button(parent,fn,hint)
  local b = K.frame(parent,nil,"Button")
  b:SetScript("OnClick",fn)
  local glow = b:CreateTexture(nil,"HIGHLIGHT")
  glow:SetAllPoints(b)
  glow:SetColorTexture(1,.786,.357,.085)
  if hint then
    b:SetScript("OnEnter",function(self)
      K.tip(self,type(hint)=="function" and hint(self) or hint)
    end)
    b:SetScript("OnLeave",K.untip)
  end
  return b
end

function K.draw(b,x,y,w,h,text,on,style,size)
  local p = b:GetParent()
  K.at(b,p,x,y,w,h)
  K.clear(b)
  local color=on and C.title or C.ink
  if style=="tab" then
    color=on and C.gold or C.dim
    if on then
      K.fade(b,"glint",0,1,w,h-1,C.gold,.075,"bottom")
      K.block(b,"active",0,h-2,w,2,C.gold)
    end
  elseif style=="action" then
    K.block(b,"edge",0,0,w,h,C.metal,1,-2)
    K.block(b,"fill",1,1,w-2,h-2,C.lit,1,-1)
    K.fade(b,"sheen",1,1,w-2,h-2,C.gold,.14)
    color=C.gold
  elseif style~="link" then
    K.block(b,"edge",0,0,w,h,on and C.metal or C.edge,1,-2)
    K.block(b,"fill",1,1,w-2,h-2,on and C.lit or C.panel,1,-1)
    K.fade(b,"sheen",1,1,w-2,h-2,C.gold,on and .10 or .036)
    if on then color=C.gold end
  end
  b.txt=K.text(b,"caption",2,0,w-4,h,text,color,size or 13,"CENTER")
  b:Show()
end

-- Pixel chevrons keep dropdowns readable on every language's game font.
function K.chevron(parent,x,y)
  for i=0,3 do
    K.block(parent,"downA"..i,x+i,y+i,2,2,C.gold,1,6)
    K.block(parent,"downB"..i,x+7-i,y+i,2,2,C.gold,1,6)
  end
end

function K.dropdown(b,x,y,w,h,label,on,style)
  K.draw(b,x,y,w,h,label,on,style,13)
  K.at(b.txt,b,8,0,max(1,w-29),h)
  b.txt:SetJustifyH("LEFT")
  K.chevron(b,w-17,floor(h/2)-2)
end

function K.edit(p)
  local e = K.frame(p,nil,"EditBox")
  e:SetAutoFocus(false)
  e:SetTextInsets(8,8,0,0)
  e:SetTextColor(unpack(C.ink))
  K.font(e,14)
  e:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
  return e
end

function K.field(e,x,y,w,h,hint,z)
  K.plate(e,e:GetParent(),x,y,w,h,C.well,e:HasFocus() and C.metal or C.edge)
  K.font(e,z or 14)
  local show = not e:HasFocus() and (e:GetText() or "")==""
  K.text(e,"hint",8,0,w-16,h,show and hint or "",C.dim,z or 13)
end

function K.time(sec)
  local m,s = floor(sec/60),floor(sec)%60
  if m>=60 then return string.format("%d:%02d:%02d",floor(m/60),m%60,s) end
  return string.format("%d:%02d",m,s)
end
function K.num(n)
  local whole = tostring(n)
  return (whole:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
end
function K.decimal(n,precision)
  if not n then return "—" end
  local scale=10^(precision or 3)
  local s = string.format("%."..(precision or 3).."f",floor(n*scale+.5)/scale)
  if n>0 and tonumber(s)==0 then return precision==2 and "<0.01" or "<0.001" end
  return (s:gsub("0+$",""):gsub("%.$",""))
end

function K.coinIcon(metal)
  return "Interface\\MoneyFrame\\UI-"..metal.."Icon"
end
function K.coins(copper)
  local n=math.abs(copper)
  return floor(n/10000),floor(n/100)%100,n%100
end
local function denomination(n,metal)
  return n.."|T"..K.coinIcon(metal)..":0|t"
end
function K.cash(c,compact)
  if not c then return "—" end
  local g,s,b = K.coins(c)
  local sign = c<0 and "-" or ""
  if compact and g>=100 then return sign..denomination(K.num(g),"Gold") end
  local parts = {}
  if g>0 then parts[#parts+1]=denomination(K.num(g),"Gold") end
  if s>0 then parts[#parts+1]=denomination(s,"Silver") end
  if b>0 or c==0 then parts[#parts+1]=denomination(b,"Copper") end
  return sign..table.concat(parts," ")
end
function K.count(n,singular,plural)
  return K.num(n).." "..(n==1 and singular or plural or singular.."s")
end

function K.icon(p,item,x,y,size)
  K.block(p,"iconEdge",x,y,size,size,item.quality and item.quality>1 and K.quality(item.quality) or C.metal,1,6)
  K.block(p,"iconDark",x+1,y+1,size-2,size-2,C.black,1,7)
  K.image(p,"icon",x+2,y+2,size-4,size-4,item.icon or "Interface\\Icons\\INV_Misc_QuestionMark",.06,.94,.06,.94)
end

-- One slider and a fixed-height pool per list. Off-screen entries have no UI.
function K.list(parent)
  local a = {frame=K.frame(parent),rows={},offset=0,cursor=1,data={}}
  local bar = K.frame(a.frame,nil,"Slider")
  local thumb = bar:CreateTexture(nil,"ARTWORK")
  thumb:SetColorTexture(unpack(C.metal))
  bar:SetOrientation("VERTICAL")
  bar:SetValueStep(1)
  bar:SetObeyStepOnDrag(true)
  for _,f in ipairs({a.frame,bar}) do
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel",function(_,delta)
      a.offset = a.offset-delta
      L.paint()
    end)
  end
  bar:SetScript("OnValueChanged",function(_,v)
    if not a.adjusting then a.offset=floor(v+.5) L.paint() end
  end)
  function a.layout(x,y,w,h,n,rowHeight,capacity)
    K.at(a.frame,parent,x,y,w,h)
    a.frame:Show()
    a.visible=capacity or max(1,floor(h/rowHeight))
    local limit=max(0,n-a.visible)
    a.offset=min(max(0,a.offset),limit)
    bar:SetShown(limit>0)
    if limit>0 then
      a.adjusting=true
      K.at(bar,a.frame,w-6,0,6,h)
      K.block(bar,"track",0,0,6,h,C.well)
      bar:SetMinMaxValues(0,limit)
      bar:SetValue(a.offset)
      thumb:SetSize(6,max(18,floor(h*a.visible/n)))
      bar:SetThumbTexture(thumb)
      a.adjusting=false
    end
    a.width=w-(limit>0 and 7 or 0)
    a.used=min(a.visible,n-a.offset)
    for i=a.used+1,#a.rows do a.rows[i]:Hide() end
    return a.used
  end
  return a
end

function K.sorted(rows,query,key,reverse,hideUnknown)
  local data = {}
  query = (query or ""):lower()
  for id,row in pairs(rows or {}) do
    if not (hideUnknown and id==0) and
        (row.name:lower():find(query,1,true) or tostring(id):find(query,1,true)) then
      data[#data+1]=row
    end
  end
  table.sort(data,function(x,y)
    local a,b = x[key],y[key]
    if a==b then
      if x.value~=y.value then return (x.value or -1)>(y.value or -1) end
      if x.id~=y.id then return x.id<y.id end
      return tostring(x.key)<tostring(y.key)
    end
    if not a then return false end
    if not b then return true end
    if reverse then return a>b end
    return a<b
  end)
  return data
end
