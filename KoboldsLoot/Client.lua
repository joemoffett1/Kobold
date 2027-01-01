-- Game-facing adapter. Only explicit receipts add to a running session.
local addon, L = ...
local function call(fn, ...)
  if type(fn) == "function" then
    local result = {pcall(fn, ...)}
    if result[1] then return unpack(result, 2, 18) end
  end
end
L.call = call
local function api(obj, key)
  if type(obj) == "table" then return obj[key] end
end

local function now() return call(time) or call(GetServerTime) or 0 end
L.now = now

-- Older Shiny scans can have a price ladder without a history entry. Use
-- only the lowest listed tier from Shiny's own realm/faction selection.
local function ladder(id)
  local items=call(api(rawget(_G,"KoboldsShinyNS"),"realmItems"))
  local line=api(items,id)
  if type(line)~="string" then return end
  local day,total,low,qty=(line..","):match("^(%d+);(%d+);(%d+):(%d+),")
  if not day or tonumber(qty)<1 or tonumber(total)<tonumber(qty) then return end
  return {day=tonumber(day),low=tonumber(low),qty=tonumber(total)}
end

-- Same gross quote contract as Candle.Game.auctionPrice, including when Loot is alone.
local function quote(id,link)
  local v1 = api(api(rawget(_G,"Auctionator"),"API"),"v1")
  if link then
    local price=call(api(v1,"GetAuctionPriceByItemLink"),addon,link)
    if L.integer(price) and price>0 then return price end
  end
  local candle = api(api(rawget(_G, "KoboldsCandleNS"), "Game"), "auctionPrice")
  if type(candle) == "function" then
    local price,age=call(candle,id)
    if L.integer(price) and price>0 then return price,age end
  end
  local history = call(api(rawget(_G,"KoboldsShinyHistory"),"readings"), id)
  local last = type(history) == "table" and history[#history]
  if not last then last=ladder(id) end
  if type(last) == "table" and type(last.qty) == "number" and last.qty > 0
      and L.integer(last.low) and last.low > 0 then
    local day = math.floor((now() - 1577836800)/86400)
    return last.low, L.integer(last.day) and day >= last.day and day-last.day or nil
  end
  return call(api(v1,"GetAuctionPriceByItemID"), addon, id)
end

function L.lookup(key, forCost)
  local variant=L.db.variants[key]
  local id=variant and variant.id or key
  local name, _, quality, _, _, _, _, _, _, icon, sell, class, _, bind =
      call(api(C_Item,"GetItemInfo"), id)
  local info = {name=variant and variant.name or name or L.db.items[id],icon=icon,quality=quality,vendor=sell}
  if variant and variant.link and (not name or variant.name==name) then
    local full=call(api(C_Item,"GetItemNameByID"),variant.link) or call(api(C_Item,"GetItemInfo"),variant.link)
    if type(full)=="string" and full~="" and full~=name and #full>#variant.name then info.rollName=full end
  end
  local saved=L.db.items[id]
  if not variant and saved and saved~=name and (class==2 or class==4) and L.onlyDrop(L.db,id) then
    info.name=saved
  end
  if forCost and not info.name then
    local item=call(api(rawget(_G,"KoboldDB"),"item"),id)
    info.name=call(api(C_Item,"GetItemNameByID"),id) or api(item,"name")
    info.icon=icon or api(item,"icon")
  end
  -- Consumed supplies can leave the item cache. A listed replacement has a
  -- cost even then. Keep waiting for binding and quality before pricing sales.
  info.pending = not L.integer(quality) or bind==nil
  info.blocked = quality==0 or class==12 or (bind~=nil and bind~=0 and bind~=2 and bind~=3)
  if not info.blocked and (forCost or (not info.pending and (L.db.edits[key] or L.db.mode)=="ah")) then
    info.auction, info.age = quote(id,variant and variant.link)
  else info.skippedAH = not info.blocked end
  return info
end

-- Called synchronously from the item's Shift-left-click only. The client must
-- supply both the current chat box and a link for this exact item.
function L.link(id,exact)
  if not L.integer(id) or id == 0 then return end
  local modern = rawget(_G,"ChatFrameUtil")
  local active = api(modern,"GetActiveWindow") or rawget(_G,"ChatEdit_GetActiveWindow")
  local box = call(active)
  if type(box) ~= "table" then return end
  for _,method in ipairs({"IsShown","IsVisible","HasFocus"}) do
    if type(box[method]) == "function" then
      local yes = call(box[method],box)
      if yes ~= true and yes ~= 1 then return end
    end
  end
  local link=exact
  if not link then link=select(2,call(api(C_Item,"GetItemInfo"),id)) end
  if L.itemLink(link) ~= id then return end
  call(api(modern,"InsertLink") or rawget(_G,"ChatEdit_InsertLink"),link)
end

local function secret(value)
  return type(issecretvalue)=="function" and issecretvalue(value)
end

-- Ignore unrelated context bonuses on materials and other stackable loot.
-- The exact client link remains available even if the item cache is cold.
local function gear(id,name,link,key)
  if not key then return end
  local _,_,_,_,_,class=call(api(C_Item,"GetItemInfoInstant"),id)
  if not class then class=select(12,call(api(C_Item,"GetItemInfo"),id)) end
  if class~=2 and class~=4 then
    if class or not link:match("^|cff1eff00") and not link:match("^|cnIQ2:") then return end
  end
  return {id=id,key=key,name=name,link=link}
end

-- A one-time, read-only bag check can recover the actual client link for a
-- single old drop. Never pick between different rolls with the same label.
local needsLinks
local function recoverLinks()
  local size=api(C_Container,"GetContainerNumSlots")
  local get=api(C_Container,"GetContainerItemLink")
  if not size or not get then return end
  local matches={}
  for bag=0,NUM_BAG_SLOTS or 4 do
    for slot=1,call(size,bag) or 0 do
      local link=call(get,bag,slot)
      if not secret(link) then
        local id,name,key=L.itemLink(link)
        if key and name==L.db.items[id] then
          local v=gear(id,name,link,key)
          if v then
            if matches[id] and matches[id].key~=key then matches[id]=false
            elseif matches[id]==nil then matches[id]=v end
          end
        end
      end
    end
  end
  for _,v in pairs(matches) do if v then L.recoverGear(L.db,v) end end
end

local seenNames, seenCount = {},0
local function remember(token)
  local guid=call(UnitGUID,token)
  if secret(guid) or type(guid)~="string" then return end
  local id=tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
  if not id then return end
  if L.observeCreature then L.observeCreature(id,token) end
  if seenNames[id] then return end
  local name=call(UnitName,token)
  if not secret(name) and type(name)=="string" and name~="" and name~=UNKNOWNOBJECT then
    if seenCount==256 then seenNames,seenCount={},0 end
    seenNames[id],seenCount=name,seenCount+1
  end
end

local function creature(guid)
  if type(guid) ~= "string" then return end
  local id = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
  if not id then return end
  if seenNames[id] then return id,seenNames[id] end
  for _, token in ipairs({"target", "mouseover"}) do
    local current = call(UnitGUID,token)
    if not secret(current) and current == guid then
      if L.observeCreature then L.observeCreature(id,token) end
      local name = call(UnitName, token)
      if not secret(name) and type(name) == "string" then return id, name end
    end
  end
  local quests = call(api(rawget(_G,"KoboldDB"),"part"),"Quests")
  return id, api(call(api(quests,"npc"),id),"name")
end

-- READY may be the only readable snapshot during auto-loot. Merge it with
-- OPENED and keep up to eight recently closed snapshots for delayed chat.
local slots, formats, window = {}, nil, 0
local targetAt, emptyWindow
-- The target can change up to ~840 ms before READY in Forever captures.
local TARGET_WINDOW=1
local function clear()
  slots, window = {}, 0
  targetAt,emptyWindow=nil,nil
end
local function prune()
  local t = now()
  for i=#slots,1,-1 do
    local slot = slots[i]
    if slot.closed and (slot.used or t-slot.closed>2 or window-slot.window>8) then
      table.remove(slots,i)
    end
  end
end
local function close()
  emptyWindow=nil
  local t = now()
  for _,slot in ipairs(slots) do
    if slot.window==window then slot.closed=t end
  end
  window=window+1
  prune()
end

-- A receipt can arrive just after a portal. Keep only unambiguous evidence
-- backed by a specific, recent kill. Never carry unrelated slots across zones.
local function leaveWindow()
  targetAt=nil
  close()
  for i=#slots,1,-1 do
    local s=slots[i]
    if s.ambiguous or not s.guid or not L.tracking:credit(s.guid,now()) then
      table.remove(slots,i)
    end
  end
end
local function observe(i,id,snapshot)
  for _,slot in ipairs(slots) do
    if slot.window==window and slot.index==i and slot.id==id then
      -- Missing source data in one snapshot is normal during auto-loot.
      -- Preserve the other snapshot and never revive a consumed slot.
      slot.variant=slot.variant or snapshot.variant
      if snapshot.ambiguous or (slot.guid and snapshot.guid and
          (slot.guid~=snapshot.guid or slot.qty~=snapshot.qty)) then
        slot.ambiguous=true
      elseif not slot.guid and snapshot.guid then
        slot.guid,slot.qty,slot.npc,slot.name=snapshot.guid,snapshot.qty,snapshot.npc,snapshot.name
      end
      return
    end
  end
  snapshot.window,snapshot.index,snapshot.id=window,i,id
  slots[#slots+1]=snapshot
end

-- Line IDs identify duplicate delivery. Never deduplicate by matching text, time or corpse.
local recent, order = {}, {}
local function receive(event, text, lineID)
  if L.integer(lineID) and lineID > 0 and recent[lineID] then return end
  prune()
  local id,qty,label,share,link,key
  if event == "CHAT_MSG_MONEY" then
    id = 0
    qty, share = L.moneyLine(formats, text)
  else
    id,qty,label,link,key = L.itemLine(formats,text)
  end
  if not qty then return end
  -- A party share can arrive without any local window and need not be from the
  -- corpse being browsed. An ordinary self-loot line requires a matching slot.
  local npc,name,guid,slotGear=0,nil,nil,nil
  local variant=gear(id,label,link,key)
  if not share then
    npc,name,guid,slotGear=L.source(slots,id,qty,variant)
    if not npc then return end
    if slotGear and (not variant or #slotGear.name>#variant.name) then variant=slotGear end
  end
  local credit = guid and L.tracking:credit(guid,now())
  if L.add(L.db,npc,id,qty,credit,variant) then
    L.tracking:activity(credit and credit.run or L.tracking:current(),now())
    if label and not variant then L.db.items[id] = label end
    if name and npc > 0 then L.db.names[npc] = name end
    if L.integer(lineID) and lineID > 0 then
      recent[lineID] = true
      order[#order+1] = lineID
      if #order > 128 then recent[table.remove(order,1)] = nil end
    end
    L.refresh()
  end
end

local function readable(name)
  if not secret(name) and type(name)=="string" and name~="" then return name end
end
local function areaName()
  local name=readable(call(GetZoneText)) or readable(call(GetRealZoneText))
  local id=L.zoneMaps and L.zoneMaps[name]
  return id and L.zoneNames[id] or name
end
local function zoneID()
  local id=call(api(C_Map,"GetBestMapForUnit"),"player")
  if not secret(id) and L.integer(id) and id>0 then return id end
end
-- A best map may be a cave, a micro map or even the continent during
-- loading. Walk only as far as a zone and never use the continent title.
local function worldPlace(id)
  local name=areaName()
  local zone=id and L.zoneMaps and L.zoneMaps[name]
  if zone then return name,zone end
  for depth=1,6 do
    if not id then break end
    if L.zoneNames and L.zoneNames[id] then return L.zoneNames[id],id end
    local info=call(api(C_Map,"GetMapInfo"),id)
    if secret(info) or type(info)~="table" or secret(info.mapType) then break end
    if info.mapType==3 then return readable(info.name) or name,id end
    if not L.integer(info.mapType) or info.mapType<3 then id=nil break end
    local parent=info.parentMapID
    if secret(parent) or not L.integer(parent) or parent==0 or parent==id then id=nil break end
    id=parent
  end
  if not name and L.zoneMaps then
    local bySpot=L.zoneMaps[readable(call(GetSubZoneText))]
    if bySpot then return L.zoneNames[bySpot],bySpot end
  end
  return name,id
end

local function currentPlace()
  local t=L.tracking
  if t and t.kind=="party" then return t.zoneName,t.zoneID end
  return worldPlace(zoneID())
end
function L.zoneName() return currentPlace() or "Run" end

local function location()
  local dead=call(UnitIsDeadOrGhost,"player")
  if not secret(dead) and dead~=nil then L.tracking:death(dead==true or dead==1,now()) end
  local name, kind, _,_,_,_,_, map = call(GetInstanceInfo)
  if secret(map) then map=nil end
  if secret(kind) or not kind then
    local inside, instanceType = call(IsInInstance)
    if secret(inside) or secret(instanceType) then return end
    if inside==false then kind="none" else kind=instanceType end
  end
  if kind then
    local id=zoneID()
    -- In the open world GetInstanceInfo can return a continent.
    if kind=="none" then name,id=worldPlace(id)
    elseif secret(name) or type(name)~="string" or name=="" then
      -- The prior subzone often outlives the loading screen. A dungeon
      -- without a confirmed name must stay unnamed until the zone update.
      name=nil
    end
    L.tracking:zone(kind,map or name,name,now(),id)
  end
end

-- Keep the supply baseline and UI selection in step with *automatic* changes,
-- including when neither of the two windows has ever been constructed.
local lastRun
local function sync(afterDelete)
  local run = L.tracking:current()
  L.usage:sync()
  if L.noSupplyEvent and L.usage.run then L.usage.run.costPartial=true end
  if run and run~=lastRun then
    if run.kind=="field" then
      local spot=readable(call(GetSubZoneText))
      if spot~=run.location then run.subzone=spot end
    end
    if L.onStart then L.onStart(run,lastRun) end
  end
  lastRun = run
  if afterDelete and L.ui then L.afterDelete() else L.refresh() end
end

-- A reload can finish before GetInstanceInfo has its map. Check again on
-- the next clock tick or before accepting the first boss/loot event.
local function checkReload()
  if not L.tracking.reloadRun then return end
  location()
  if not L.tracking.reloadRun then sync() end
end

function L.deleteRun(run)
  local current=L.tracking:current()
  if not L.tracking:delete(run,now()) then return end
  if current==run then clear() end
  L.focus=L.db.runs[#L.db.runs]
  sync(true)
end

function L.control(action, name)
  local t, db, at = L.tracking,L.db,now()
  if not t then return end
  clear()
  if action=="finish" then t:finish(at)
  elseif action=="start" or not db.current then
    local area,id=currentPlace()
    t:manual(name and name~="" and name or area or "Run",at,area,id)
  elseif db.since then t:pause(at)
  else t:resume(at) end
  sync()
end

function L.costTracking(on)
  L.trackCosts(L.db,on)
  sync()
end

local function incomplete()
  L.incomplete = true
  local db = L.db
  local run = db.since and db.runs[#db.runs] or db.outside
  run.incomplete = true
  L.refresh()
end

-- The same corpse may appear in PARTY_KILL, both loot snapshots, several
-- slots and a reopened window. The tracker owns one credit for all of them.
local function creditCreature(guid,npc,name,at)
  if name then L.db.names[npc]=name end
  local existing=L.tracking:credit(guid,at)
  if existing then return existing,false end
  if not L.tracking.kind then location() end
  local credit=L.tracking:kill(guid,npc,at,areaName())
  return credit,credit~=nil
end

local function killed(guid)
  if secret(guid) then L.killRestricted=true return end
  local npc, name = creature(guid)
  if not npc then return end
  L.killSeen = true
  local _,added=creditCreature(guid,npc,name,now())
  if added then sync() end
end

function L.killStatus()
  if L.lootSeen and L.killSeen then return "Counting loot sources and kill events" end
  if L.lootSeen then return "Counting looted creatures" end
  if L.killSeen then return "Counting kill events" end
  return "Waiting for creature loot"
end

-- GetLootSourceInfo returns a variable number of GUID/quantity pairs. Every
-- readable creature counts, even when a merged stack has no single owner.
local function sources(at,ok,...)
  local slot,changed={},false
  if not ok then return slot end
  for j=1,select("#",...),2 do
    local guid,qty = select(j,...)
    if secret(guid) then
      slot.ambiguous=true
    elseif guid then
      local npc,name = creature(guid)
      if npc and npc>0 then
        L.lootSeen=true
        local credit,added=creditCreature(guid,npc,name,at)
        if L.corpseLoot(credit,false) or added then changed=true end
        if not slot.guid and not secret(qty) and L.integer(qty) then
          slot.guid,slot.qty,slot.npc,slot.name=guid,qty,npc,name
        else slot.ambiguous=true end
      else
        slot.ambiguous=true
      end
    end
  end
  if slot.ambiguous then slot.guid=nil end
  return slot,changed
end

-- Without a slot there is no GetLootSourceInfo result. A corpse under the
-- cursor or a newly selected dead target is evidence of a loot interaction.
-- A long-standing target alone could be unrelated to the window.
local function blocked(fn,...)
  local value=call(fn,...)
  return secret(value) or value==true or value==1
end

local function deadUnit(unit,fresh)
  local guid=call(UnitGUID,unit)
  local hidden=secret(guid)
  if hidden then
    if not fresh then return end
  elseif type(guid)~="string" or not guid:match("^Creature%-") then return end
  local dead=call(UnitIsDead or UnitIsDeadOrGhost,unit)
  if secret(dead) or not (dead==true or dead==1) then return end
  if blocked(UnitIsPlayer,unit) or blocked(UnitPlayerControlled,unit) or blocked(UnitIsTapDenied,unit) then return end
  if hidden then return {unidentified=true} end
  if unit=="target" and not fresh then
    local hasLoot,mine=call(CanLootUnit,guid)
    if secret(hasLoot) or secret(mine) or hasLoot~=true or mine~=true then return end
  end
  local npc,name=creature(guid)
  if npc and npc>0 then return {guid=guid,npc=npc,name=name} end
end

-- READY and OPENED can disagree during auto-loot. Hold one candidate for
-- the window, discard it on any occupied snapshot, and count only at CLOSE.
local function inspectEmpty(count,opened,fromItem)
  local at=targetAt
  targetAt=nil
  if emptyWindow==false then return end
  if count~=0 or secret(fromItem) or fromItem or blocked(IsFishingLoot) then
    emptyWindow=false
    return
  end
  if not emptyWindow then
    local age=at and (call(GetTime) or now())-at
    emptyWindow={fresh=age and age>=0 and age<=TARGET_WINDOW}
  end
  if not emptyWindow.corpse then
    emptyWindow.corpse=(emptyWindow.fresh and deadUnit("target",true)) or deadUnit("mouseover") or
      deadUnit("softinteract") or deadUnit("target",false)
  end
  if opened then emptyWindow.opened=true end
end

local function lootClosed()
  local candidate=emptyWindow and emptyWindow.opened and emptyWindow.corpse
  close()
  if not candidate then return end
  L.lootSeen=true
  if candidate.unidentified then
    L.tracking:unidentifiedKill(now(),areaName())
  else
    local credit=creditCreature(candidate.guid,candidate.npc,candidate.name,now())
    if not L.corpseLoot(credit,true) then return end
  end
  sync()
end

local function opened(event,fromItem)
  prune()
  local n = call(GetNumLootItems)
  if secret(n) then emptyWindow=false return end
  inspectEmpty(n,event=="LOOT_OPENED",fromItem)
  if not L.integer(n) then return end
  local at, changed = now(), false
  local kinds = api(rawget(_G,"Enum"),"LootSlotType")
  local money = rawget(_G,"LOOT_SLOT_MONEY") or api(kinds,"Money") or 2
  for i = 1, math.min(n,60) do
    local link,kind = call(GetLootSlotLink,i),call(GetLootSlotType,i)
    if secret(link) then link=nil end
    if secret(kind) then kind=nil end
    local id,label,key = L.itemLink(link)
    if kind==money and not id then id=0 end
    local slot,added = sources(at,pcall(GetLootSourceInfo,i))
    if added then changed=true end
    if id then
      slot.variant=gear(id,label,link,key)
      observe(i,id,slot)
    end
  end
  if changed then sync() end
end

-- Item info can arrive in bursts. One refresh per frame, also for supplies
-- and the independent popout when the main window is closed.
local frame = call(CreateFrame,"Frame")
local due = false
local function refreshSoon()
  if due then return end
  due = true
  call(frame.SetScript,frame,"OnUpdate",function(self)
    due = false
    call(self.SetScript,self,"OnUpdate",nil)
    L.refresh()
  end)
end

local function has(view,id)
  return view and (view.items[id] or view.variantIDs[id] or view.supplies[id])
end

-- Shiny increments this revision when a scan finishes or prices change.
-- Poll only its cheap public counter, never the full history on every tick.
local function shinyVersion()
  return call(api(rawget(_G,"KoboldsShinyNS"),"version"))
end
local lastPriceVersion
local function pricesChanged()
  if not ((L.ui and L.ui.frame:IsShown()) or (L.pop and L.pop.frame:IsShown())) then return end
  local revision=shinyVersion()
  if revision~=lastPriceVersion then
    lastPriceVersion=revision
    return true
  end
end

local function dispatch(event, text, ...)
  if event=="ADDON_LOADED" then
    if text~=addon then return end
    needsLinks=type(KoboldsLootDB)=="table" and KoboldsLootDB.version~=3 and KoboldsLootDB.items~=nil
    L.db = L.restore(KoboldsLootDB)
    if not L.db then return end
    KoboldsLootDB = L.db
    L.tracking, L.usage = L.tracker(L.db),L.supplies(L.db)
    lastRun = L.tracking:current()
    lastPriceVersion=shinyVersion()
    L.focus = lastRun
    formats = L.formats(_G)
    L.setupMinimap()
    return
  end
  if not L.db then return end
  local t, usage = L.tracking,L.usage
  if t.reloadRun and (event=="BOSS_KILL" or event=="ENCOUNTER_END" or event=="PARTY_KILL"
      or event=="LOOT_READY" or event=="LOOT_OPENED" or event=="CHAT_MSG_MONEY") then checkReload() end
  if event=="PLAYER_LOGIN" then
    L.setupMinimap()
  elseif event=="PLAYER_LOGOUT" then
    t:logout(now())
    usage:sync()
  elseif event=="GET_ITEM_INFO_RECEIVED" then
    if select(1,...) and ((L.ui and has(L.ui.view,text)) or (L.pop and has(L.pop.view,text))
        or (L.ui and L.ui.visibleItems and L.ui.visibleItems[text])) then refreshSoon() end
  elseif event=="PLAYER_ENTERING_WORLD" or event=="ZONE_CHANGED_NEW_AREA" then
    if event=="PLAYER_ENTERING_WORLD" then
      t:enterWorld((...)==true)
      if needsLinks then
        needsLinks=nil
        call(recoverLinks)
      end
    end
    L.setupMinimap()
    leaveWindow()
    location()
    sync()
  elseif event=="PLAYER_DEAD" or event=="PLAYER_UNGHOST" then
    t:death(event=="PLAYER_DEAD",now())
  elseif event=="PLAYER_ALIVE" then
    local dead=call(UnitIsDeadOrGhost,"player")
    if not secret(dead) and (dead==false or dead==0) then t:death(false,now()) end
  elseif event=="PLAYER_TARGET_CHANGED" then
    targetAt=call(GetTime) or now()
    remember("target")
  elseif event=="NAME_PLATE_UNIT_ADDED" then remember(text)
  elseif event=="PARTY_KILL" then
    killed((...))
  elseif event=="ENCOUNTER_END" or event=="BOSS_KILL" then
    local name=(...)
    if not secret(text) and not secret(name) and (event=="BOSS_KILL" or select(4,...)==1) then
      if t:boss(text,name,now()) then L.refresh() end
    end
  elseif event=="CHAT_MSG_SYSTEM" then
    if formats.INSTANCE_RESET_SUCCESS and t:current() and t:current().kind=="dungeon" then
      local name = formats.INSTANCE_RESET_SUCCESS(text)
      if name then t:reset(name,now()) sync() end
    end
  elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
    if not usage.run then return end
    local cast, spell = ...
    if secret(text) or secret(cast) or secret(spell) then
      usage.run.costPartial=true
      return
    end
    if usage:cast(text,cast,spell,call(GetTime) or now()) then L.refresh() end
  elseif event=="BAG_UPDATE_DELAYED" then
    if usage.run and usage:bag(call(GetTime) or now()) then L.refresh() end
  elseif event=="LOOT_READY" or event=="LOOT_OPENED" then opened(event,(...))
  elseif event=="LOOT_CLOSED" then lootClosed()
  elseif event=="CHAT_MSG_LOOT" or event=="CHAT_MSG_MONEY" then
    receive(event,text,select(10,...))
  else
    clear()
    if usage.run then usage:barrier() end
  end
end

-- Avoid applying string or arithmetic operations to restricted values. The
-- client can also throw while fetching loot data. A partial sample stays so.
local guarded = {CHAT_MSG_LOOT=true, CHAT_MSG_MONEY=true, LOOT_READY=true, LOOT_OPENED=true, LOOT_CLOSED=true,
  CHAT_MSG_SYSTEM=true, PARTY_KILL=true, BOSS_KILL=true, ENCOUNTER_END=true, UNIT_SPELLCAST_SUCCEEDED=true}
if frame then
  for _,event in ipairs({"ADDON_LOADED","PLAYER_LOGIN","PLAYER_LOGOUT","GET_ITEM_INFO_RECEIVED","LOOT_READY",
      "LOOT_OPENED","LOOT_CLOSED","CHAT_MSG_MONEY","CHAT_MSG_LOOT","MAIL_SHOW","MERCHANT_SHOW",
      "QUEST_COMPLETE","QUEST_TURNED_IN","TRADE_SKILL_SHOW","TRADE_SHOW","BANKFRAME_OPENED",
      "PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","CHAT_MSG_SYSTEM","BOSS_KILL","ENCOUNTER_END",
      "PARTY_KILL","UNIT_SPELLCAST_SUCCEEDED","BAG_UPDATE_DELAYED","PLAYER_DEAD","PLAYER_ALIVE",
      "PLAYER_UNGHOST","PLAYER_TARGET_CHANGED","NAME_PLATE_UNIT_ADDED"}) do
    local registered
    if event=="UNIT_SPELLCAST_SUCCEEDED" and type(frame.RegisterUnitEvent)=="function" then
      registered=pcall(frame.RegisterUnitEvent,frame,event,"player") and call(frame.IsEventRegistered,frame,event)
    end
    if not registered then registered=pcall(frame.RegisterEvent,frame,event) end
    if event=="PARTY_KILL" then L.killEvent=registered and call(frame.IsEventRegistered,frame,event)~=false end
    if (event=="BAG_UPDATE_DELAYED" or event=="UNIT_SPELLCAST_SUCCEEDED") and not registered then
      L.noSupplyEvent=true
    end
  end
  call(frame.SetScript,frame,"OnEvent",function(_,event,...)
    if guarded[event] then
      if not pcall(dispatch,event,...) and L.db then
        if event=="UNIT_SPELLCAST_SUCCEEDED" and L.usage.run then L.usage.run.costPartial=true
        elseif event=="PARTY_KILL" then L.killRestricted=true
        elseif event=="LOOT_READY" or event=="LOOT_OPENED" or event=="LOOT_CLOSED" then
          emptyWindow=false
          incomplete()
        elseif event=="CHAT_MSG_LOOT" or event=="CHAT_MSG_MONEY" then incomplete() end
      end
    else dispatch(event,...) end
  end)

  -- The active clock continues while the windows are closed. Do not tie the
  -- timer to item cache delivery or rebuild the ledger every second.
  local timer, stamp = call(CreateFrame,"Frame"),0
  call(timer.SetScript,timer,"OnUpdate",function(_,dt)
    stamp = stamp+dt
    if stamp<1 or not L.tracking then return end
    stamp = 0
    checkReload()
    if L.tracking:tick(now()) then sync()
    elseif pricesChanged() then L.refresh()
    elseif L.clock then L.clock() end
  end)
end
