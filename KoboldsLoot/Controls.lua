-- Common grips, single-choice menus and contextual farm artwork for both windows.
local _,L=...
local K,C=L.K,L.K.c
local floor,max,min=math.floor,math.max,math.min

-- Measure from the initial pointer on every update. A snapped row or a screen
-- clamp must not accumulate rounding errors or cause the next drag to jump.
function K.resize(frame,options)
  local grip=K.button(frame,nil,"Drag to resize. Double-click to reset.\nHover and use arrows to resize or Home to reset.")
  grip:SetSize(18,18)
  grip:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-1,1)
  grip:SetFrameLevel((frame:GetFrameLevel() or 0)+12)
  for i=1,3 do
    for j=1,i*2 do
      K.block(grip,"edge"..i.."p"..j,16-j*2,14-i*4+j*2,2,2,C.metal)
    end
  end
  local x,y,w,h,scale,prevW,prevH
  local function stop()
    x=nil
    grip:SetScript("OnUpdate",nil)
  end
  local function update(_,_,done)
    if not x then return end
    local a,b=L.call(GetCursorPosition)
    local width=a and floor(w+(a-x)/scale+.5) or prevW
    local height=b and floor(h+(y-b)/scale+.5) or prevH
    if done then stop() end
    if done or width~=prevW or height~=prevH then
      prevW,prevH=width,height
      options.change(width,height,done==true)
    end
  end
  grip:SetScript("OnMouseDown",function(_,button)
    if button~="LeftButton" then return end
    x,y=L.call(GetCursorPosition)
    if not x or not y then return end
    scale=L.call(frame.GetEffectiveScale,frame) or 1
    w,h=frame:GetWidth(),frame:GetHeight()
    prevW,prevH=w,h
    grip:SetScript("OnUpdate",update)
    K.untip()
  end)
  grip:SetScript("OnMouseUp",function(self,button)
    if button=="LeftButton" then update(self,0,true) end
  end)
  grip:SetScript("OnDoubleClick",function(_,button)
    if button=="LeftButton" then stop() options.reset() end
  end)
  local keys={UP={0,1},DOWN={0,-1},LEFT={-1,0},RIGHT={1,0}}
  local function blur()
    grip.focused=false
    grip:EnableKeyboard(false)
    K.untip()
  end
  function grip:FocusResize()
    if not self.SetPropagateKeyboardInput or L.call(InCombatLockdown) then return end
    self.focused=true
    self:SetPropagateKeyboardInput(true)
    self:EnableKeyboard(true)
    K.tip(self,"Arrow keys resize. Home resets. Enter or Escape exits.")
  end
  grip:SetScript("OnHide",function() stop() blur() end)
  -- Only take keys when the mouse is over the grip, and let unrelated game
  -- bindings propagate. On clients without propagation keep the mouse path.
  if grip.SetPropagateKeyboardInput then
    grip:SetScript("OnEnter",function(self)
      K.tip(self,"Drag or use arrows to resize.\nDouble-click or press Home to reset.")
      if not L.call(InCombatLockdown) then
        self:SetPropagateKeyboardInput(true)
        self:EnableKeyboard(true)
      end
    end)
    grip:SetScript("OnLeave",function(self) if not self.focused then blur() end end)
    grip:SetScript("OnKeyDown",function(self,key)
      if L.call(InCombatLockdown) then blur() return end
      if self.focused and (key=="ESCAPE" or key=="ENTER" or key=="TAB") then
        self:SetPropagateKeyboardInput(false)
        blur()
        return
      end
      local d=keys[key]
      self:SetPropagateKeyboardInput(not d and key~="HOME")
      if key=="HOME" then options.reset()
      elseif d then options.change(frame:GetWidth()+d[1]*24,frame:GetHeight()+d[2]*40,true) end
    end)
  end
  return grip
end

-- Keep only one page of real buttons even with a lifetime of monsters.
function K.picker(parent,onChoose)
  local dismiss=K.frame(parent,nil,"Button")
  dismiss:SetScript("OnClick",function(self) self.popup:Hide() end)
  dismiss:SetAllPoints(parent)
  dismiss:SetFrameLevel((parent:GetFrameLevel() or 0)+20)
  dismiss:Hide()
  local menu=K.frame(parent)
  dismiss.popup=menu
  menu:SetFrameLevel((parent:GetFrameLevel() or 0)+22)
  menu:EnableMouse(true)
  menu:EnableMouseWheel(true)
  menu:SetClampedToScreen(true)
  menu:Hide()
  menu.rows,menu.search={},K.edit(menu)
  local entries,current,w,page,offset,filtered,step
  local function choose(b)
    local item=b.entry
    menu:Hide()
    K.untip()
    if item then onChoose(item.id,item) end
  end
  local function render()
    local many=#entries>page
    local extra=many and 36 or 0
    local count=min(#filtered,page)
    local h=extra+max(1,count)*step+12+(many and 27 or 0)
    offset=min(max(0,offset),max(0,floor((#filtered-1)/page)*page))
    menu:SetSize(w,h)
    K.clear(menu)
    K.block(menu,"border",0,0,w,h,C.metal,1,-6)
    K.block(menu,"paper",1,1,w-2,h-2,C.bar,1,-5)
    if many then
      K.field(menu.search,7,7,w-40,28,"Search…")
      K.draw(menu.close,w-33,7,26,28,"X",false,"link")
      K.draw(menu.prev,6,h-31,36,24,"<",false,"link",15)
      K.draw(menu.next,w-42,h-31,36,24,">",false,"link",15)
      menu.prev:SetEnabled(offset>0)
      menu.next:SetEnabled(offset+page<#filtered)
      K.text(menu,"count",42,h-31,w-84,24,#filtered==0 and "0" or
        ((offset+1).."–"..min(#filtered,offset+page).." of "..#filtered),C.dim,12,"CENTER")
    else
      menu.search:Hide()
      menu.close:Hide()
      menu.prev:Hide()
      menu.next:Hide()
    end
    if count==0 then K.text(menu,"empty",8,extra+6,w-16,step,"No matches",C.dim,13,"CENTER") end
    for i=1,count do
      local entry=filtered[offset+i]
      if not entry then break end
      local b=menu.rows[i]
      if not b then
        b=K.button(menu,choose,function(button)
          local e=button.entry
          if e.data or e.boss then return L.sourceTip(e) end
          return e.hint or e.name..(e.note and "\n"..e.note or "")
        end)
        menu.rows[i]=b
      end
      b.entry=entry
      K.at(b,menu,5,6+extra+(i-1)*step,w-10,step)
      K.clear(b)
      if entry.id==current then K.block(b,"picked",0,0,w-10,step,C.lit) end
      local x=9
      if entry.npc then x=x+K.portrait(b,entry.npc,6,3,step-6) end
      local note=entry.note and min(floor(w*.35),102) or 0
      local label=K.text(b,"name",x,0,w-20-x-note,step,entry.name,entry.id==current and C.gold or C.ink,14)
      label:SetWordWrap(step>=40)
      label:SetMaxLines(step>=40 and 2 or 1)
      if entry.note then K.text(b,"note",w-note-20,0,note,step,entry.note,C.dim,12,"RIGHT") end
      b:Show()
    end
    for i=max(0,min(page,#filtered-offset))+1,#menu.rows do menu.rows[i]:Hide() end
  end
  local function turn(n)
    if offset+n*page>=0 and offset+n*page<#filtered then offset=offset+n*page render() end
  end
  menu.prev=K.button(menu,function() turn(-1) end)
  menu.next=K.button(menu,function() turn(1) end)
  menu.close=K.button(menu,function() menu:Hide() end)
  menu:SetScript("OnMouseWheel",function(_,delta) turn(delta>0 and -1 or 1) end)
  menu:SetScript("OnHide",function() dismiss:Hide() menu.search:ClearFocus() end)
  menu.search:SetScript("OnTextChanged",function(self,user)
    if not user then return end
    local q=(self:GetText() or ""):lower()
    filtered,offset={},0
    for _,entry in ipairs(entries) do
      if entry.name:lower():find(q,1,true) or tostring(entry.id):find(q,1,true) then
        filtered[#filtered+1]=entry
      end
    end
    render()
  end)
  menu.search:SetScript("OnEscapePressed",function() menu:Hide() end)
  menu.search:SetScript("OnEnterPressed",function() if #filtered>0 then choose(menu.rows[1]) end end)
  function menu:Open(anchor,items,selected,width,maxRows)
    self:Hide()
    entries,current,w,page,offset,filtered,step=items,selected,width or 240,maxRows or 8,0,items,31
    for i,entry in ipairs(items) do
      if entry.id==current then offset=floor((i-1)/page)*page end
      if entry.npc then step=42 end
    end
    self.search:SetText("")
    self:ClearAllPoints()
    self:SetPoint("TOPRIGHT",anchor,"BOTTOMRIGHT",0,-2)
    render()
    dismiss:Show()
    self:Show()
    if #items>page then self.search:SetFocus() end
  end
  return menu
end

-- Instance map IDs from the dungeon list. Texture IDs are the same native
-- loading screens used by CompendiumGuide, so the addon ships no game art.
local dungeons={
  [389]=131862,[43]=131882,[36]=131833,[33]=131869,[48]=131823,[34]=131870,
  [90]=131841,[47]=131865,[189]=131852,[129]=131864,[70]=131876,[209]=131885,
  [349]=131850,[109]=131872,[230]=131824,[229]=131825,[429]=131835,
  [329]=131871,[289]=131868,
}
local screens={
  ["zul'farrak"]=209,["the deadmines"]=36,["the stockade"]=34,["ragefire chasm"]=389,
  ["wailing caverns"]=43,["shadowfang keep"]=33,["blackfathom deeps"]=48,
  ["gnomeregan"]=90,["razorfen kraul"]=47,["scarlet monastery"]=189,["razorfen downs"]=129,
  ["uldaman"]=70,["maraudon"]=349,["sunken temple"]=109,["blackrock depths"]=230,
  ["blackrock spire"]=229,["dire maul"]=429,["stratholme"]=329,["scholomance"]=289,
}
local scenes="Interface\\AddOns\\KoboldsLoot\\Art\\Scenes.tga"
function L.titleKey(name)
  return ((name or ""):gsub("%s+"," "):match("^%s*(.-)%s*$")):lower()
end
function L.farmKey(run)
  return L.titleKey(L.runTitle(run))
end

function K.manualArt(run)
  local name=L.farmKey(run)
  local opts=L.db.options
  if type(opts.farmArt)~="table" then opts.farmArt={} end
  local n=opts.farmArt[name]
  if n~=1 and n~=2 and n~=3 then
    n=math.random(3)
    opts.farmArt[name]=n
  end
  return n
end
function K.shuffleArt(run)
  local old=K.manualArt(run)
  L.db.options.farmArt[L.farmKey(run)]=(old+math.random(2)-1)%3+1
end

-- A single central map tile is enough behind a short title. Cache successful
-- lookups, but retry after a client which had not loaded a zone's art yet.
local tiles={}
local function zoneArt(zone)
  if not zone or not C_Map then return end
  if tiles[zone] then return tiles[zone] end
  local layers=L.call(C_Map.GetMapArtLayers,zone)
  local l=layers and layers[1]
  if not l or not l.tileWidth or not l.tileHeight or l.tileWidth<=0 or l.tileHeight<=0
      or not l.layerWidth or not l.layerHeight then return end
  local files=L.call(C_Map.GetMapArtLayerTextures,zone,1)
  local cols=math.ceil(l.layerWidth/l.tileWidth)
  local rows=math.ceil(l.layerHeight/l.tileHeight)
  local file=files and files[math.ceil(rows/2)*cols-floor(cols/2)]
  if file and file~=0 then tiles[zone]=file return file end
end
function K.placeArt(parent,key,run,x,y,w,h,seed)
  if not run then return end
  local dungeon=run.kind=="dungeon"
  local manual=run.kind=="manual"
  local map=run.map or screens[(run.dungeonName or run.name or ""):lower()]
  local file=dungeon and (dungeons[map] or zoneArt(run.zoneID)) or not manual and zoneArt(L.outdoorMap(run))
  local l,r,t,b=0,1,.12,.82
  local field=not dungeon and not manual
  if file then
    local center=dungeon and .48 or .5
    local slice=min(dungeon and .245 or .45,h/w*(dungeon and .67 or .5))
    t,b=center-slice,center+slice
  else
    local wiki=rawget(_G,"KoboldsCandleNS")
    local zone=field and wiki and wiki.WikiPlace
    file=zone and L.call(zone.icon,L.runLocation(run) or run.name)
    if file then
      l,r,t,b=.07,.93,.24,.76
    else
      local n=manual and (seed or K.manualArt(run)) or field and 2 or 1
      file=scenes
      l=max(0,1-w/h/6)
      t,b=(n-1)/3+.004,n/3-.004
    end
  end
  local pic=K.image(parent,key,x,y,w,h,file,l,r,t,b,"BACKGROUND",-3)
  pic:SetAlpha(field and .54 or .8)
  K.block(parent,key.."veil",x,y,w,h,C.black,.19,-2)
  K.fade(parent,key.."shade",x,y,w*.92,h,C.tree,1,"left")
  K.fade(parent,key.."bottom",x,y,w,h*.98,C.black,.42,"bottom")
end
