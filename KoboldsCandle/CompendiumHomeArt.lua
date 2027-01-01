-- Illustrated section doors and live character summary for the native Home.
-- All textures are resolved by the client. No browser or extracted art needed.
local NS=KoboldsCandleNS
local Skin=NS.Skin
local call=Skin.call
local Art={}
NS.CompendiumHomeArt=Art
local floor,min,max=math.floor,math.min,math.max
local IC="Interface\\Icons\\"
-- FileDataIDs from kobold-db/sources/dbc/ManifestInterfaceData.csv.
-- Glues paths can be accepted by SetTexture and still paint nothing.
local kalimdor=131848
local title,ivory,dim,blue={1,.86,.6},{.97,.91,.77},{.75,.67,.54},{.44,.72,1}
local line,black={.35,.28,.18},{.055,.04,.028}
local doors={
  quests={131839,"INV_Misc_Note_01","All quests",.30,134327}, -- Eastern Kingdoms
  creatures={131825,"INV_Misc_Head_Dragon_01","All zones",.35,134153}, -- Blackrock Spire
  items={131829,"INV_Sword_27","All items",.60,135328}, -- Cave
  profs={131833,"Trade_BlackSmithing","All professions",.55,136241}, -- Deadmines
  classes={131861,"ClassIcon_Shaman","Playable pairs",.25,626006}, -- PvP Battleground
  dungeons={131824,"Achievement_Dungeon_ClassicDungeonMaster","Dungeon list",.30,255343}, -- Blackrock Depths
  rep={131886,"Achievement_Reputation_01","All factions",.50,236681}, -- Zul'Gurub
  pvp={131883,"INV_BannerPVP_01","Honor ranks",.30,132485}, -- Warsong Gulch
}
local jobs={
  [164]="Trade_BlackSmithing",[165]="Trade_LeatherWorking",[171]="Trade_Alchemy",
  [182]="Trade_Herbalism",[186]="Trade_Mining",[197]="Trade_Tailoring",
  [202]="Trade_Engineering",[333]="Trade_Engraving",[393]="INV_Misc_Pelt_Wolf_01",
  [129]="Spell_Holy_SealOfSacrifice",[185]="INV_Misc_Food_15",[356]="Trade_Fishing",
}
local races={[1]="Human",[2]="Orc",[3]="Dwarf",[4]="Nightelf",[5]="Undead",[6]="Tauren",[7]="Gnome",[8]="Troll"}
local function read(fn,...)
  if type(fn)=="function" then
    local ok,value=pcall(fn,...)
    if ok then return value end
  end
end
local function place(o,p,x,y,w,h)
  call(o,"ClearAllPoints")
  call(o,"SetPoint","TOPLEFT",p,"TOPLEFT",floor(x),-floor(y))
  call(o,"SetSize",max(1,floor(w)),max(1,floor(h)))
  call(o,"Show")
end
local pools={}
local function begin(p)
  local a=pools[p] or {pieces={}}
  pools[p]=a
  a.next=0
  return a
end
local function piece(a,kind,parent,make)
  a.next=a.next+1
  local n=a.next
  local entry=a.pieces[n]
  if not entry or entry.kind~=kind or entry.parent~=parent then
    if entry then call(entry.o,"Hide") end
    entry={kind=kind,parent=parent,o=make()}
    a.pieces[n]=entry
  end
  return entry.o,entry
end
local function finish(a)
  for i=a.next+1,#a.pieces do
    local c=a.pieces[i]
    call(c.o,"Hide")
    if c.kind=="button" then c.dest,c.tip,c.activate=nil,nil,nil end
  end
end
local function rect(a,p,x,y,w,h,color,alpha,layer,sub)
  layer=layer or "BACKGROUND"
  sub=sub or 0
  local tex=piece(a,layer..sub,p,function() return Skin.rect(p,color,layer,sub,alpha) end)
  Skin.fill(tex,color,alpha)
  place(tex,p,x,y,w,h)
end
local function pic(a,p,x,y,w,h,path,fallback,layer,alpha,top,bottom,sub)
  layer=layer or "ARTWORK"
  sub=sub or 0
  local tex=piece(a,"pic"..layer..sub,p,function() return p:CreateTexture(nil,layer,nil,sub) end)
  local ok,loaded=call(tex,"SetTexture",path)
  if not ok or loaded==false then
    if fallback==false then call(tex,"Hide") return end
    call(tex,"SetTexture",fallback or IC.."INV_Misc_Book_09")
  end
  call(tex,"SetTexCoord",.055,.945,top or .055,bottom or .945)
  call(tex,"SetAlpha",alpha or 1)
  place(tex,p,x,y,w,h)
  return tex
end
local function label(a,p,x,y,w,h,s,role,color,wrap,inline)
  local fs,entry=piece(a,"text",p,function() return Skin.text(p,role) end)
  if entry.smaller or entry.role~=role then Skin.font(fs,role) entry.smaller=false end
  entry.role=role
  call(fs,"SetWordWrap",false)
  Skin.ink(fs,color)
  place(fs,p,x,y,w,h)
  s=tostring(s or "—")
  call(fs,"SetText",s)
  if Skin.textWidth(fs,role)>w then
    Skin.font(fs,role,11)
    entry.smaller=true
    if wrap and Skin.textWidth(fs,role)>w then
      call(fs,"SetWordWrap",true)
      place(fs,p,x,y-11,w,h+11)
      return w
    end
    while #s>1 and Skin.textWidth(fs,role)>w do
      s=s:gsub("[\1-\127\194-\244][\128-\191]*$","")
      call(fs,"SetText",s.."…")
    end
  end
  local used=min(w,math.ceil(Skin.textWidth(fs,role)*1.18)+2)
  if inline then call(fs,"SetWidth",max(1,used)) end
  return used,fs
end
local function button(a,p,x,y,w,h,ctx,dest,tip,tipKey)
  local b,c=piece(a,"button",p,function() return read(CreateFrame,"Button",nil,p) end)
  if not c.bound then
    c.bound=true
    call(b,"SetScript","OnClick",function() Skin.tipHide() if c.dest then c.activate(c.dest) end end)
    call(b,"SetScript","OnEnter",function()
      c.over=true
      if c.scene then call(c.scene,"SetVertexColor",1,1,1) end
      local message=c.tip
      if type(message)=="function" then message=message() end
      if message then Skin.tipShow(b,{message}) end
    end)
    local function leave()
      if c.scene then call(c.scene,"SetVertexColor",.86,.86,.86) end
      if c.over then Skin.tipHide() c.over=false end
    end
    call(b,"SetScript","OnLeave",leave)
    call(b,"SetScript","OnHide",leave)
    c.leave=leave
    call(Skin.rect(b,title,"HIGHLIGHT",0,.12),"SetAllPoints",b)
  end
  -- A learned skill can change rank or be replaced under the pointer.
  -- Compare its label without calling the lazy cap reader on every paint.
  if c.over and c.tipKey~=(tipKey or tip) then c.leave() end
  c.tipKey=tipKey or tip
  c.activate,c.dest,c.tip=ctx.activate,dest,tip
  call(b,"EnableMouse",dest~=nil)
  place(b,p,x,y,w,h)
  return b,c
end
local function shortcuts(m)
  local map={jobs={}}
  for _,s in ipairs(m.shortcuts or {}) do
    local kind=s.action.kind
    if kind=="profession" then map.jobs[#map.jobs+1]=s
    elseif s.label:find("^Hearth") then map.hearth=s
    else map[kind]=s end
  end
  return map
end

function Art.tiles(parent,w,h,m,ctx)
  local a=begin(parent)
  local small=h<85
  local gap=small and 3 or 8
  local stride=(w+gap)/#m.tiles
  local here=shortcuts(m).place
  for i,t in ipairs(m.tiles) do
    local kind=t.action.kind
    local d=doors[kind]
    local x=floor((i-1)*stride)
    local bw=floor(i*stride)-x-gap
    local b,c=button(a,parent,x,0,bw,h,ctx,t.action,t.label.." · "..(t.tip or d[3]))
    if not a["edge"..i] then
      Skin.edge(b,line,"OVERLAY")
      Skin.edge(b,title,"HIGHLIGHT",1)
      a["edge"..i]=true
    end
    -- Keep the section emblem behind the scene even when the client reports
    -- a successful bind. An unavailable texture can resolve asynchronously.
    rect(a,b,1,1,bw-2,h-2,black,1,"BACKGROUND",-8)
    pic(a,b,1,1,bw-2,h-2,IC..d[2],d[5],"BACKGROUND",.55,.28,.72,-6)
    -- Keep the crop inside the painted center band, clear of the loading UI.
    local top=.22+.085*d[4]
    c.scene=pic(a,b,1,1,bw-2,h-2,d[1],false,"BACKGROUND",1,top,top+.46,1)
    local light=c.over and 1 or .86
    if c.scene then call(c.scene,"SetVertexColor",light,light,light) end
    local panel=small and 34 or 40
    -- Keep the artwork visible behind the caption. Reuse the same six
    -- regions at either size and cover the entire bottom 60% continuously.
    for n=1,6 do
      local topY=floor(h*(n+3)/10)
      local bottomY=min(h-1,floor(h*(n+4)/10))
      rect(a,b,1,topY,bw-2,bottomY-topY,black,n*.145,"BORDER")
    end
    local inset=small and 4 or 7
    local icon=small and 24 or 26
    local tx=small and inset or inset+icon+5
    pic(a,b,inset,small and 4 or h-panel+6,icon,icon,IC..d[2],d[5])
    label(a,b,tx,h-panel+1,bw-tx-inset,17,t.label,small and "small" or "chip",ivory,true)
    label(a,b,tx,h-panel+17,bw-tx-inset,15,kind=="creatures" and here and here.label or d[3],"small",dim)
  end
  finish(a)
end

function Art.banner(parent,w,h,m,ctx)
  local a=begin(parent)
  local e=m.env or {}
  local s=shortcuts(m)
  local small=h<64 or w<1084
  if not a.edge then Skin.edge(parent,line,"OVERLAY") a.edge=true end
  rect(a,parent,1,1,w-2,h-2,{.125,.10,.077})
  pic(a,parent,1,1,w-2,h-2,kalimdor,false,"BORDER",.115,.38,.48)
  for i=1,4 do
    local left,top=i%2==1,i<3
    local ink=top and dim or line
    rect(a,parent,left and 4 or w-11,top and 2 or h-3,7,1,ink,.8,"OVERLAY")
    rect(a,parent,left and 2 or w-3,top and 4 or h-11,1,7,ink,.8,"OVERLAY")
    rect(a,parent,left and 4 or w-6,top and 4 or h-6,2,2,ink,.8,"OVERLAY")
  end
  local portrait=small and 40 or 44
  local inset=small and 12 or 16
  local left=inset+portrait+10
  local middle=floor(h/2)
  local sex=e.sex==3 and "Female" or "Male"
  local race=races[e.raceId]
  local face=race and IC.."Achievement_Character_"..race.."_"..sex or IC.."INV_Misc_Book_09"
  local portraitButton=button(a,parent,inset,middle-portrait/2,portrait,portrait,ctx,s.race and s.race.action,e.raceName)
  pic(a,portraitButton,1,1,portrait-2,portrait-2,face,IC.."INV_Misc_Book_09")
  if not a.portraitEdge then Skin.edge(portraitButton,line,"OVERLAY") a.portraitEdge=true end
  local nameWidth=small and 160 or 182
  label(a,parent,left,middle-21,nameWidth,23,e.name or m.title,"title",title)
  local level=e.level and ("Level "..e.level) or "Level —"
  local px=left+label(a,parent,left,middle+1,64,16,level,"small",dim,false,true)+4
  for _,kind in ipairs({"race","class"}) do
    local item=s[kind]
    local text=item and item.label or ""
    local room=max(8,left+nameWidth-px)
    if kind=="race" then room=min(room,math.ceil((left+nameWidth-px)*.52)) end
    local b=button(a,parent,px,middle+1,room,17,ctx,item and item.action,text)
    local used=label(a,b,0,0,room,16,text,"small",dim,false,true)
    call(b,"SetWidth",max(1,used))
    px=px+used+4
  end
  local function separator(x)
    rect(a,parent,x,middle-15,1,30,line,.8,"BORDER",1)
  end
  local xp=tonumber(e.xp) or (e.mine and read(UnitXP,"player"))
  local cap=tonumber(e.xpMax) or (e.mine and read(UnitXPMax,"player"))
  local money=tonumber(e.money) or (e.mine and read(GetMoney))
  local x=left+nameWidth+inset
  -- Reserve the character facts first. Use the space left beside XP for
  -- every learned profession, shortening only the bar for a crowded row.
  local zoneW,hearthW,moneyW=small and 145 or 164,small and 154 or 175,small and 125 or 140
  local right,count=w-inset,#s.jobs
  local available=right-zoneW-hearthW-moneyW-x-48-10
  local bar=max(50,min(small and 74 or 120,available-min(count,6)*24))
  local pct=type(cap)=="number" and cap>0 and type(xp)=="number" and min(1,max(0,xp/cap))
  local capped=e.level and NS.Xp and NS.Xp.MAX_LEVEL and e.level>=NS.Xp.MAX_LEVEL
  separator(x-inset)
  label(a,parent,x,middle-16,44,17,capped and "Max" or pct and (floor(pct*100+.5).."%") or "—","chip",ivory)
  rect(a,parent,x+42,middle-11,bar,7,black,1,"BORDER",1)
  rect(a,parent,x+42,middle-11,bar*(pct or 0),7,{.86,.65,.25},pct and pct>0 and not capped and 1 or 0,"ARTWORK")
  label(a,parent,x,middle+1,bar+48,17,capped and "Level cap" or e.level and "XP to level "..(e.level+1) or "Experience","small",dim)

  -- Keep ranks alongside the icons when possible, below them in a narrow
  -- banner, and in the tooltip for two rows of tightly packed skills.
  local room=available-bar
  local stacked=room<count*65
  local twoRows=room<count*24
  local columns=twoRows and math.ceil(count/2) or count
  local stride=min(stacked and 38 or 65,floor(room/max(1,columns)))
  right=right-columns*stride
  local firstSkill=right
  local function fact(key,value,width,shortcut,ink)
    right=right-width
    local b=button(a,parent,right,middle-19,width-2,38,ctx,shortcut and shortcut.action,value)
    label(a,b,inset,1,width-inset-6,18,value,"pgBody",ink or ivory)
    label(a,b,inset,20,width-inset-6,16,key,"small",dim)
    separator(right)
  end
  fact("Money",type(money)=="number" and (money==0 and "0" or Skin.coins(money)) or "—",moneyW)
  fact("Hearth",s.hearth and s.hearth.label:gsub("^Hearth · ","") or "—",hearthW,s.hearth)
  fact("Current zone",s.place and s.place.label or "—",zoneW,s.place,blue)
  if count>0 then separator(firstSkill-4) end
  for i=1,count do
    local job=s.jobs[i]
    -- Resolve the learned rank cap only on hover. The same reader as the
    -- profession page handles both client APIs and unknown training caps.
    local function tip()
      local P=NS.CompendiumProfessions
      if e.mine and P and P.skill then
        local value,ratio=P.skill(e,job.action.id)
        if ratio then return job.label:gsub("%d+$","")..value end
      end
      return job.label
    end
    local bx=firstSkill+(i-1)%columns*stride
    local bh=twoRows and 23 or stacked and 44 or 30
    local by=twoRows and (i<=columns and middle-24 or middle+1) or middle-bh/2
    local bw=stride-1
    local icon=min(twoRows and 21 or 26,bw-2)
    local b=button(a,parent,bx,by,bw,bh,ctx,job.action,tip,job.label)
    pic(a,b,stacked and (bw-icon)/2 or 0,stacked and 1 or 2,icon,icon,IC..(jobs[job.action.id] or "INV_Misc_Book_09"))
    -- Keep the same pooled regions across size changes, including the
    -- hidden rank text, so a resize never replaces the next button.
    local rank=job.label:match("(%d+)$")
    local _,fs=label(a,b,stacked and 0 or 29,stacked and 27 or 5,stacked and bw or 33,stacked and 16 or 20,rank,"chip",ivory)
    call(fs,"SetJustifyH",stacked and "CENTER" or "LEFT")
    if twoRows then call(fs,"Hide") end
  end
  finish(a)
end
return Art
