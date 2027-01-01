-- Exact acquisition records shared by the native finder and class sets.
-- Only the selected piece reads character progress. GearSources interns the
-- same holder on many items, so never write per-item facts into those tables.
local N=KoboldsCandleNS
local D,WD=N.CompendiumItemsData,N.WikiData
local S={}
N.CompendiumSources=S

local function rankSide(id)
  return N.CompendiumRankSide and N.CompendiumRankSide[id]
end
local factions={H="Horde",A="Alliance"}
local empty={}
local function part(name)
  local db=rawget(_G,"KoboldDB")
  return db and db.part and db.part(name)
end
local function sideOf(side)
  if side=="A" or side=="H" then return side end
  return N.env and (N.env() or {}).side
end
local function quest(id,side)
  local q=N.DB and N.DB.quest(id,side)
  if q and (not side or not factions[q.side] or q.side==side) and not WD.hidden("quest",id) then return q end
end
local function npc(id,side)
  local db=N.DB
  return db and db.npc and db.npc(id,side) or WD.cp("creature",id)
end
local function location(rec)
  if not rec then return end
  local map=rec.map or (rec.seen and rec.seen[1])
  if not map and rec.spawns then
    for k in pairs(rec.spawns) do if not map or k<map then map=k end end
  end
  if not map and rec.unmapped then
    local area=next(rec.unmapped)
    if area then map="d"..area end
  end
  if not map then return end
  local key,zone=N.WikiPlaceData.keyOf(N.Model.dungeonMaps()[map] or map)
  if key and zone and not WD.hidden("place",key) then
    local x,y=N.Model.spotOn(rec,map)
    if not x and rec.map==map and N.Model.goodSpot({rec.x,rec.y}) then x,y=rec.x,rec.y end
    return key,zone.name,x,y
  end
end
local function itemName(id)
  return N.WikiItem.name(id) or ("Item #"..id)
end

function S.upgrade(id,side)
  local path=D and D.upgrades and D.upgrades[id]
  if not path then return end
  side=sideOf(side)
  local u=path[side]
  if not u then return end
  local q=quest(u.quest,side)
  if not q then return end
  local who=npc(u.npc,side)
  local key,zone,x,y=location(who)
  if not key then
    local place=N.WikiQuest.zoneOf(q,{side=side})
    if place then key,zone=place.key,place.name end
  end
  -- Anthion hands out the third step in the Plaguelands. The reward is
  -- turned in to the faction contact in the capital, as on the other steps.
  local starts=q.starts and q.starts.npc
  local giver
  if starts and #starts==1 and starts[1]~=u.npc and not WD.hidden("creature",starts[1]) then
    local from=npc(starts[1],side)
    local arrive,area,gx,gy=location(from)
    giver={id=starts[1],name=from and from.name or WD.creatureName(starts[1]),
      zone=arrive,zoneName=area,x=gx,y=gy}
  end
  return {kind="Quest",dropType="Quest",holder="quest",id=q.id,name=q.name,side=side,minLevel=u.gate,
    role=u.choice and "choice" or "reward",level=q.level,upgrade=u,bundle=u.bundle,
    npc=u.npc,npcName=who and who.name or WD.creatureName(u.npc),zone=key,zoneName=zone,x=x,y=y,giver=giver}
end

-- A tier 0 turn-in is useful after a drop, but does not award the base
-- piece. Keep the link separate from the list of acquisition sources.
local objectives={}
local function upgradeObjective(id,side)
  if not factions[side] or not D or not D.upgrades then return end
  local items=part("Items")
  local item=items and items.item(id)
  if not item or not item.set or item.set<181 or item.set>189 then return end
  local byId=objectives[side]
  if not byId then
    byId={}
    for _,path in pairs(D.upgrades) do
      local u=path[side]
      if u then
        for _,piece in ipairs(u.needs) do
          if byId[piece]==nil then byId[piece]=u.quest
          elseif byId[piece]~=u.quest then byId[piece]=false end
        end
      end
    end
    objectives[side]=byId
  end
  return byId[id] and quest(byId[id],side)
end

-- Build boss membership on first use of each instance. The maps and the
-- Compendium pack can arrive late, changing which encounters are known.
local venues,bosses
local function instance(key)
  if not key or not N.WikiDungeon then return end
  local instances=N.WikiDungeon.instances()
  if instances~=venues then venues,bosses=instances,{} end
  local zone=instances.byKey[key]
  if not zone then return end
  if not bosses[key] then
    local group={}
    for _,row in ipairs(N.WikiDungeon.bossRows(key)) do
      for _,id in ipairs(N.WikiDungeon.membersOf(row)) do group[id]=row.id end
      -- The encounter registry names Rend (3063). His mount Gyth has its
      -- own creature and drop IDs, including Pauldrons of Elements.
      if row.id==3063 then group[10339]=row.id end
    end
    bosses[key]=group
  end
  return zone.kind=="raid" and "Raid" or "Dungeon",bosses[key]
end
local function classify(w,world)
  if w.kind=="Vendor" then return rankSide(w.id) and "PvP vendor" or "Vendor" end
  if w.kind=="Quest" or w.kind=="Crafted" then return w.kind end
  if w.kind~="Drop" then return "Unknown" end
  if w.holder=="item" or w.holder=="object" then return "Container" end
  if w.how~="kill" then return "Unknown" end
  if world then return "World drop" end
  local kind,group=instance(w.zone)
  if kind then return kind..(group[w.id] and " boss" or " trash") end
  return w.zone and "World drop" or "Unknown"
end
S.classify=classify
local function copy(w)
  local row={}
  for k,v in pairs(w) do row[k]=v end
  return row
end

-- Only shared, item-independent facts go into this weak cache. Selling a
-- ranked item does not make every item sold by the same NPC require a rank.
local intern=setmetatable({},{__mode="k"})
local random=setmetatable({},{__mode="k"})
local function classifyOnce(w,world)
  local cache=world and w.kind=="Drop" and w.how=="kill" and random or intern
  local r=cache[w]
  if r then return r end
  r=copy(w)
  r.dropType=classify(w,world)
  if w.kind=="Vendor" then
    r.side=rankSide(w.id) or w.side
    if not r.side then
      local who=npc(w.id)
      r.side=who and who.side
    end
  end
  cache[w]=r
  return r
end
local priority={Quest=1,Crafted=2,["Dungeon boss"]=3,["Raid boss"]=3,["PvP vendor"]=4,
  ["Dungeon trash"]=5,["Raid trash"]=5,["World drop"]=6,Container=7,Vendor=8,Unknown=9}
local function score(w)
  return w.upgrade and 0 or priority[w.dropType] or 9
end
local function first(rows)
  local at,best=1,10
  for i,r in ipairs(rows) do
    local rank=score(r)
    if rank<best then best,at=rank,i end
  end
  if at>1 then table.insert(rows,1,table.remove(rows,at)) end
  return rows
end

function S.gear(id,sources,side)
  side=side or sideOf()
  local upgrade=S.upgrade(id,side)
  sources=sources or empty
  if #sources==0 then return upgrade and {upgrade} or sources end
  -- Use the same level-band reader as item detail and dungeon loot. The
  -- pool alone cannot name a creature when no kill record is available.
  local world
  local out=upgrade and {upgrade} or {}
  local other
  for _,w in ipairs(sources) do
    if not (upgrade and w.kind=="Quest" and w.id==upgrade.id) then
      if world==nil and w.how=="kill" then world=WD.cp("worldDrop",id)~=nil end
      local r=classifyOnce(w,world)
      if side and factions[r.side] and r.side~=side then
        if w.kind=="Vendor" then
          other=other or {}
          other[#other+1]=r
        end
      else out[#out+1]=r end
    end
  end
  -- An opposite-faction purchase is useful when browsing that faction's
  -- exclusive equipment, but must never displace a source on your side.
  return first(#out==0 and other or out)
end
function S.best(id,sources,side)
  return S.gear(id,sources,side)[1]
end

-- Class records are built once per catalogue/faction. Resolve real recipe
-- outputs, drops and quest choices by ID. Similar names confer no source.
function S.list(id,side)
  side=sideOf(side)
  local rows={}
  if WD.hidden("item",id) then return rows end
  local index,world,craft,items=WD.readyMade(),part("World"),part("Crafts"),part("Items")
  local pooled
  local function add(w)
    if not w.id or WD.hidden(w.holder,w.id) then return end
    if pooled==nil and w.how=="kill" then pooled=WD.cp("worldDrop",id)~=nil end
    w.dropType=w.dropType or classify(w,pooled)
    w.name=w.name or (w.holder.." #"..w.id)
    w.label,w.value=w.name,w.dropType
    w.action={kind=w.holder,id=w.id}
    if w.holder=="object" then
      w.action=w.zone and {kind="place",id=N.WikiPlaceData.idOf(w.zone)} or nil
    end
    local words={w.name,w.dropType,w.zoneName or "",w.npcName or "",w.kind}
    if w.hall then words[#words+1]=w.hall end
    if w.rank then words[#words+1]="rank "..w.rank end
    if w.upgrade then
      words[#words+1]="quest upgrade"
      words[#words+1]=itemName(w.bundle)
      if w.giver then
        words[#words+1]=w.giver.name
        words[#words+1]=w.giver.zoneName
      end
      for _,piece in ipairs(w.upgrade.needs) do words[#words+1]=itemName(piece) end
    end
    w.search=table.concat(words," "):lower()
    rows[#rows+1]=w
  end
  local upgrade=S.upgrade(id,side)
  if upgrade then add(upgrade) end
  for _,r in ipairs(index and index.questsOf and index.questsOf("item",id) or empty) do
    if (r.role=="choice" or r.role=="reward") and (not upgrade or r.quest~=upgrade.id) then
      local q=quest(r.quest,side)
      if q then
        local env={side=side}
        local place=N.Model.dungeonOf(q.id,env) or N.WikiQuest.zoneOf(q,env)
        add({kind="Quest",holder="quest",id=q.id,name=q.name,role=r.role,
          zone=place and place.key,zoneName=place and place.name,minLevel=q.minLevel,side=q.side})
      end
    end
  end
  local recipes=index and index.recipesOf and index.recipesOf(id)
  for _,spell in ipairs(recipes and recipes.makes or empty) do
    local recipe=craft and craft.recipe and craft.recipe(spell)
    if recipe and recipe.item==id and not WD.craftHidden(spell,craft) then
      local profession=N.WikiProfData.name(recipe.skill_line)
      local name=(craft.spell(spell) or {}).name
      add({kind="Crafted",holder="recipe",id=spell,name=profession or name,recipe=name,skill=recipe.skill_line})
    end
  end
  for _,r in ipairs(world and world.drops and world.drops(id) or empty) do
    local how=r.how
    local holder=how=="item" and "item" or how=="object" and "object" or "creature"
    if how=="spell" then how,holder=WD.gatherOf(r.spell,r.id) end
    local rec
    if holder=="creature" and how~="fish" then rec=npc(r.id,side)
    elseif holder=="object" and N.DB.object then rec=N.DB.object(r.id,side)
    elseif holder=="item" and items then rec=items.item(r.id) end
    if rec then
      local key,zone=location(rec)
      add({kind="Drop",holder=holder,id=r.id,name=rec.name,how=how,zone=key,zoneName=zone,
        spell=r.spell,evidence=r.label})
    end
  end
  local item=items and items.item(id)
  for _,r in ipairs(craft and craft.sellers and craft.sellers(id) or empty) do
    local who=npc(r.npc,side)
    local sourceSide=rankSide(r.npc) or (who and who.side)
    if not (side and factions[sourceSide] and side~=sourceSide) then
      local key,zone,x,y=location(who)
      add({kind="Vendor",holder="creature",id=r.npc,name=who and who.name or WD.creatureName(r.npc),
        side=sourceSide,zone=key,zoneName=zone,x=x,y=y,evidence=r.label,limited=r.limited,
        hall=r.npc==12792 and "Hall of Legends" or nil,
        rank=N.CompendiumRankItems and N.CompendiumRankItems[id],
        price=item and (item.buy or 0)>0 and item.buy or nil,stack=item and item.buy_count})
    end
  end
  return first(rows)
end

local function count(id,bank)
  local api=rawget(_G,"C_Item")
  local read=api and api.GetItemCount
  if read then
    local ok,n=pcall(read,id,bank)
    if ok and type(n)=="number" and n>=0 then return n end
  end
  read=rawget(_G,"GetItemCount")
  if read then
    local ok,n=pcall(read,id,bank)
    if ok and type(n)=="number" and n>=0 then return n end
  end
end
-- A numeric ID remains usable while its tooltip or link is still loading.
-- An absent link alone does not prove the equipment slot is empty.
function S.equippedId(slot)
  local idOf=rawget(_G,"GetInventoryItemID")
  local known=false
  if type(idOf)=="function" then
    local ok,id=pcall(idOf,"player",slot)
    if ok and type(id)=="number" and id>0 then return id,true end
    known=ok and (id==nil or id==0)
  end
  local linkOf=rawget(_G,"GetInventoryItemLink")
  if type(linkOf)=="function" then
    local ok,link=pcall(linkOf,"player",slot)
    local id=ok and type(link)=="string" and tonumber(link:match("item:(%d+)"))
    if id and id>0 then return id,true end
  end
  return nil,known
end
local function equipped(id)
  local check=rawget(_G,"IsEquippedItem")
  if check then
    local ok,yes=pcall(check,id)
    if ok and (yes==true or yes==1) then return true end
  end
  local slots=N.CompendiumItems and N.CompendiumItems.slots
  local head=slots and N.WikiItem.head(id)
  for _,slot in ipairs(head and slots[head.slot] or empty) do
    if S.equippedId(slot)==id then return true end
  end
end
function S.owned(id)
  local n=count(id,true)
  if (n and n>0) or equipped(id) then return true end
  if n==0 then return false end
end
local function turnIn(id,need)
  -- A count can already include the worn piece. Never add it again or
  -- imply it is available to hand over while the player is wearing it.
  if need==1 and equipped(id) then return "Equipped" end
  return "Turn in "..(count(id,false) or "?").."/"..need
end

local function progress(env,id)
  local done=N.Rules.isDone(env,id)
  if done then return "Complete" end
  if N.Rules.inLog(env,id) then return "In log" end
  if done==false then return "Incomplete" end
  return "Unknown"
end
local function zoneLink(w)
  if not w.zone then return end
  local kind,group=instance(w.zone)
  if kind then
    local encounter=w.dropType==kind.." boss" and group[w.id]
    return {kind="dungeon",id=w.zone,variant=encounter and "boss:"..encounter or nil}
  end
  return {kind="place",id=N.WikiPlaceData.idOf(w.zone)}
end
function S.lines(id,side)
  local env=N.env and N.env() or {}
  side=sideOf(side)
  local sources=S.list(id,side)
  local lines={}
  local function add(label,value,action,item,tip)
    lines[#lines+1]={label=label,value=value,action=action,item=item,tip=tip}
    return lines[#lines]
  end
  local function heading(label,value)
    lines[#lines+1]={label=label,value=value,section=true}
  end
  local function showPlace(w)
    if not w.zoneName then return end
    local spot=w.x and w.y and string.format("%.1f, %.1f",w.x,w.y)
    if w.hall then
      add(w.hall,w.zoneName,zoneLink(w))
      if spot then add("Entrance",spot,zoneLink(w)) end
    else add(w.zoneName,spot,zoneLink(w)) end
  end
  local function contact(w,id,name,role)
    local row=add(name,role,{kind="creature",id=id})
    local map=w.zone and tonumber(w.zone:match("^m(%d+)$"))
    if map and w.x and w.y and not instance(w.zone) and N.WikiPlaceData.onLand(map,w.x,w.y) then
      row.spot={map=map,x=w.x,y=w.y,label=w.hall and "Entrance" or ""}
    end
  end
  if #sources==0 then
    heading("Source")
    add("No confirmed source for this piece.")
  end
  for _,w in ipairs(sources) do
    if w.kind=="Quest" then
      local u=w.upgrade
      heading(u and "Quest upgrade" or "Quest reward",w.minLevel and "Level "..w.minLevel.."+")
      add(w.name,progress(env,w.id),w.action)
      if u then
        local q=quest(w.id,side)
        local function priorQuest(before,label)
          local prior=quest(before,side)
          if prior then add(label..prior.name,progress(env,before),{kind="quest",id=before})
          else add("Prerequisite unknown") end
        end
        for _,before in ipairs(q and q.preAll or empty) do priorQuest(before,"After ") end
        local any=q and q.preAny or empty
        for _,before in ipairs(any) do priorQuest(before,#any>1 and "One of " or "After ") end
        if w.giver and w.giver.name then
          contact(w.giver,w.giver.id,w.giver.name,"Start")
          showPlace(w.giver)
        end
        if w.npcName then contact(w,u.npc,w.npcName,w.giver and "Turn in" or nil) end
        showPlace(w)
        for _,piece in ipairs(u.needs) do
          add(itemName(piece),turnIn(piece,u.amounts[piece]),{kind="item",id=piece},piece)
        end
        if u.cost and u.cost>0 then add("Turn-in cost",N.Wiki.money(u.cost)) end
        add((u.choice and "Choose " or "Receive ")..itemName(w.bundle),nil,{kind="item",id=w.bundle},w.bundle)
      else showPlace(w) end
    elseif w.kind=="Vendor" then
      heading("Sold by",w.dropType)
      contact(w,w.id,w.name)
      showPlace(w)
      if w.rank then
        local rank=(not w.side or w.side==env.side) and N.WikiPvp.read().rank
        local gate=(factions[w.side] or "PvP").." rank "..w.rank
        add("Requires "..gate,rank and "Your rank "..rank or "Rank unknown",nil,nil,
          {"Item requirement",gate,"Vendor access may differ."})
      end
      local price=w.price and N.Wiki.money(w.price) or "Unknown"
      if w.price and (w.stack or 1)>1 then price=price.." / "..w.stack end
      add("Base price",price,nil,nil,{"Before discounts","Other costs may apply."})
      if w.evidence=="open-old" then add("Live availability unconfirmed")
      elseif w.limited then add("Limited stock")
      elseif not w.rank then add("Purchase requirements unknown") end
    elseif w.kind=="Crafted" then
      heading("Crafted")
      local prof=N.CompendiumProfessions
      local learned=prof and prof.learned and prof.learned(env,w.id)
      local known=learned and "Learned" or learned==false and "Unlearned" or "Unknown"
      add(w.recipe or itemName(id),known,w.action)
      if w.skill then add(w.name,"Profession",{kind="profession",id=w.skill}) end
    else
      heading(w.dropType=="Container" and "Found in" or "Dropped by",w.dropType)
      add(w.name,nil,w.action,w.holder=="item" and w.id or nil)
      showPlace(w)
      if w.evidence=="open-old" then add("Live availability unconfirmed") end
    end
  end
  local nextQuest=upgradeObjective(id,side)
  if nextQuest then
    local status=progress(env,nextQuest.id)
    heading(status=="Complete" and "Upgrade quest" or "Keep for upgrade")
    add(nextQuest.name,status,{kind="quest",id=nextQuest.id})
  end
  return lines
end
