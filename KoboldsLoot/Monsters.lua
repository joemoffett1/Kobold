-- Static species facts are separate from this character's kill history. The
-- game draws the portraits. No target, map scan or active unit is required.
local _,L=...
local K,C=L.K,L.K.c
local kinds={"Beast","Dragonkin","Demon","Elemental","Giant","Undead","Humanoid",
  "Critter","Mechanical",nil,"Totem","Non-combat Pet"}
local ranks={[0]="Normal","Elite","Rare elite","Boss","Rare"}
local classifications={normal=0,elite=1,rareelite=2,worldboss=3,rare=4}
local marks={132328,134153,136217,135861,132275,136142,134166,319458,134063,134400,136024,319458}
local cache={}

local function part(name)
  local db=rawget(_G,"KoboldDB")
  if type(db)=="table" then return L.call(db.part,name) end
end

local function validLevel(n)
  return L.integer(n) and n>0 and n<100 and n or nil
end

local function rankColor(rank)
  return rank==3 and C.gold or (rank==1 or rank==2) and C.metal or rank==4 and K.quality(3) or C.edge
end

function L.monster(id)
  if not id or id==0 then return end
  if cache[id] then return cache[id] end
  local s=L.creatureRecords[id] or ""
  local face,kind,rank,lo,hi=s:match("^(%d+):(%d+):(%d+):(%d+):(%d+)$")
  face,kind,rank=tonumber(face),tonumber(kind),tonumber(rank)
  lo,hi=validLevel(tonumber(lo)),validLevel(tonumber(hi))
  local family=kinds[kind]
  if not lo or not ranks[rank] or not family then
    local q,c=part("Quests"),part("Compendium")
    local npc=q and L.call(q.npc,id)
    local info=c and L.call(c.kind,id)
    if not lo then
      lo=validLevel(npc and npc.minLevel) or validLevel(info and info.lv_lo)
      hi=validLevel(npc and npc.maxLevel) or validLevel(info and info.lv_hi)
    end
    if not ranks[rank] and npc then rank=npc.rank end
    if not family and info and info.type and not info.type_mark then family=info.type end
  end
  local level=lo and tostring(lo) or "?"
  if hi and lo and hi>lo then level=level.."-"..hi end
  local mark=rank==3 and 137025 or marks[kind] or 134400
  local info={display=face and face>0 and face or nil,level=level,kind=family,rank=ranks[rank],
    edge=rankColor(rank),mark=mark}
  cache[id]=info
  return info
end

-- Expand only missing ranges from readable targets or nameplates. Keep
-- these sightings in this session, separate from saved kills and loot.
function L.observeCreature(id,unit)
  local record=L.creatureRecords[id]
  if record and not record:match(":0:0$") and not record:match(":9:%d+:%d+$") then return end
  local data=L.monster(id)
  if not data then return end
  local oldLevel,oldRank=data.level,data.rank
  if data.level=="?" or data.seenLow then
    local n=L.call(UnitLevel,unit)
    if not L.call(issecretvalue,n) and validLevel(n) then
      data.seenLow=math.min(data.seenLow or n,n)
      data.seenHigh=math.max(data.seenHigh or n,n)
      data.level=tostring(data.seenLow)..(data.seenHigh>data.seenLow and "-"..data.seenHigh or "")
    end
  end
  if not data.rank then
    local raw=L.call(UnitClassification,unit)
    local rank=not L.call(issecretvalue,raw) and classifications[raw]
    if rank then data.rank,data.edge=ranks[rank],rankColor(rank) end
  end
  if data.level==oldLevel and data.rank==oldRank then return end
  local u,p=L.ui,L.pop
  if u and u.frame:IsShown() and u.view and u.view.sources[id] then L.paint() end
  if p and p.frame:IsShown() and p.mode=="monster" and p.source==id then L.paintPop() end
end

function L.monsterLabel(id)
  local data=L.monster(id)
  if not data then return "" end
  return (data.level=="?" and "Level unknown" or "Level "..data.level)..(data.seenLow and " (observed)" or "")..
    (data.rank and data.rank~="Normal" and "  ·  "..data.rank or "")..
    (data.kind and "  ·  "..data.kind or "")
end

function L.emptyLabel(src)
  local label=K.count(src.emptyLoot,"empty corpse")
  if src.unidentified>0 then label=label.."  ·  "..K.num(src.unidentified).." unidentified" end
  return label
end

function L.monsterTip(src)
  if not src then return "" end
  local amount=src.missing>0 and " (partial)" or ""
  return src.name..(src.id~=0 and "\n"..L.monsterLabel(src.id) or "")..
    "\n"..K.count(src.kills,"kill").."   ·   "..K.count(src.pieces,"item")..
    (src.emptyLoot>0 and "\n"..L.emptyLabel(src) or "")..
    "\nValue per kill   "..K.cash(src.valuePerKill)..amount..
    "\nCoin   "..K.cash(src.coin).."\nTotal   "..K.cash(src.value)..amount..
    (src.incomplete and "\nIncomplete kill sample" or src.untracked and "\nAverages exclude loot without a kill" or "")
end

function K.round(parent,t)
  if t.lootMask or not t.AddMaskTexture then return end
  local mask=L.call(parent.CreateMaskTexture,parent)
  if mask and mask.SetTexture and pcall(mask.SetTexture,mask,130924,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE") then
    mask:SetAllPoints(t)
    if pcall(t.AddMaskTexture,t,mask) then t.lootMask=mask end
  end
end

local function paint(t,id,data)
  t:SetTexCoord(0,1,0,1)
  local portrait=rawget(_G,"SetPortraitTextureFromCreatureDisplayID")
  if data.display and type(portrait)=="function" then
    local ok,accepted=pcall(portrait,t,data.display)
    if ok and accepted~=false then return end
  end
  -- Use the exact journal entry from Candle when available. Its images
  -- have a wide crop. Type icons use a square crop.
  local ns=rawget(_G,"KoboldsCandleNS")
  local guide=ns and ns.CompendiumEncounterArt
  local spec=guide and L.call(guide.icon,id)
  if spec and spec.wide and spec.file and t:SetTexture(spec.file)~=false then
    t:SetTexCoord(.2984,.7016,.0645,.871)
  else
    t:SetTexture(data.mark)
    t:SetTexCoord(.07,.93,.07,.93)
  end
end

function K.portrait(parent,id,x,y,size)
  local data=L.monster(id)
  if not data then return 0 end
  local rim=K.block(parent,"faceRim",x,y,size,size,data.edge,1,5)
  local inset=size>=42 and 2 or 1
  local inside=K.block(parent,"faceInside",x+inset,y+inset,size-inset*2,size-inset*2,C.well,1,6)
  local t=parent.lootParts.face
  if not t then
    t=parent:CreateTexture(nil,"ARTWORK")
    parent.lootParts.face=t
    K.round(parent,rim)
    K.round(parent,inside)
    K.round(parent,t)
  end
  K.at(t,parent,x+inset,y+inset,size-inset*2,size-inset*2)
  if t.lootNpc~=id then
    t:SetTexture(nil)
    paint(t,id,data)
    t.lootNpc=id
  end
  t:Show()
  -- Small native emblems leave the monster's face and the level text visible.
  local mark=math.max(13,math.floor(size*.45+.5))
  local dx,dy=x+size-mark+2,y+size-mark+1
  if parent.lootParts.bossMark then parent.lootParts.bossMark:Hide() end
  if parent.lootParts.eliteMark then parent.lootParts.eliteMark:Hide() end
  if data.rank=="Boss" then
    K.image(parent,"bossMark",dx,dy,mark,mark,137025,0,1,0,1,"OVERLAY",2)
  elseif data.rank=="Elite" or data.rank=="Rare elite" then
    local e=parent.lootParts.eliteMark
    if not e then
      e=parent:CreateTexture(nil,"OVERLAY",nil,2)
      parent.lootParts.eliteMark=e
      local ok,accepted=pcall(e.SetAtlas,e,"nameplates-icon-elite-gold")
      if not ok or accepted==false then
        e:SetTexture(137015)
        e:SetTexCoord(1,.67,.02,.42)
      end
    end
    K.at(e,parent,dx,dy,mark,mark)
    e:Show()
  end
  return size+10
end
