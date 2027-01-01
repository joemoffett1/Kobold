-- Run boundaries are independent of the visible windows. All times are wall
-- seconds, except elapsed and cleared, which exclude pauses and return grace.
local _, L = ...
local Tracker = {}
Tracker.__index = Tracker

-- DungeonEncounter.csv in kobold-db, normal difficulty. Wing end bosses count
-- for split instances. Only mark a clear on a known match. Leaving always works.
local final = {
  [2755]=33, [2760]=34, [2747]=36, [592]=43, [2778]=47, [2910]=48, [554]=70, [2772]=90,
  [3584]=109, [2785]=129, [2779]=189, [447]=189, [448]=189, [450]=189, [600]=209,
  [275]=229, [3069]=229, [2790]=230, [2801]=289, [478]=329, [484]=329, [429]=349,
  [2735]=389, [346]=429, [361]=429, [368]=429,
}

-- A boss can generate a credited death, loot and two encounter notifications.
-- Keep one timeline entry. Encounter notifications alone never award a kill.
-- Normal-map joins from DungeonEncounter and the workshop's NPC index. No
-- assumptions about a full roster for multi-wing or alternate difficulties.
local aliases={[2767]=2910,[2891]=2910,[2940]=2772,[493]=3584,[2959]=3584}
local bossIDs = {
  [33]={[3914]=2748,[3886]=2749,[4279]=2752,[4274]=2753,[3927]=2754,[4275]=2755},
  [34]={[1696]=2756,[1666]=2757,[1717]=2758,[1663]=2759,[1716]=2760},
  [36]={[639]=2747},
  [43]={[3671]=585,[3669]=586,[3653]=587,[3670]=588,[3674]=589,[3673]=590,[5775]=591,[3654]=592},
  [47]={[6168]=2773,[4424]=2774,[4428]=2775,[4420]=2776,[4422]=2777,[4421]=2778},
  [48]={[4829]=2910},
  [70]={[2748]=554},
  [90]={[7800]=2772},
  [109]={[5709]=3584},
  [129]={[7358]=2785},
  [189]={[6487]=447,[3975]=448,[3977]=450},
  [209]={[7795]=593,[7273]=594,[8127]=595,[7272]=596,[7271]=597,[7796]=598,[7275]=599,[7267]=600},
  [229]={[9568]=275,[10363]=3069},
  [230]={[9019]=2790},
  [289]={[1853]=2801},
  [329]={[10813]=478,[10440]=484},
  [349]={[12201]=429},
  [389]={[11517]=2732,[11520]=2733,[11518]=2734,[11519]=2735},
  [429]={[11492]=346,[11486]=361,[11501]=368},
}

-- The encounter directory can classify extra sources. Only the explicit
-- bossIDs above let a credited kill create a timeline entry by itself.
local encounterMobs = {}
for _,entry in pairs(L.encounters or {}) do
  local map,npc=entry[1],entry[2]
  encounterMobs[map]=encounterMobs[map] or {}
  encounterMobs[map][npc]=true
end

local function encounterNPC(map,id)
  for npc,encounter in pairs(bossIDs[map] or {}) do
    if encounter==id then return npc end
  end
  local entry=L.encounters and L.encounters[id]
  if entry and entry[1]==map then return entry[2] end
end

function L.bossNPC(run,entry)
  if L.integer(entry.npc) and entry.npc>0 then return entry.npc end
  return encounterNPC(run.map,aliases[entry.id] or entry.id)
end

function L.sourceKind(run,npc)
  if not npc or npc==0 or not run.kind then return "other" end
  if run.kind~="dungeon" and not (run.kind=="manual" and run.map) then return "world" end
  local map=run.map
  if (bossIDs[map] and bossIDs[map][npc]) or (encounterMobs[map] and encounterMobs[map][npc]) then
    return "boss"
  end
  if run.bosses then
    for _,entry in ipairs(run.bosses) do
      if entry.npc==npc then return "boss" end
    end
  end
  return "trash"
end

-- Old field runs sometimes have just a minimap label. Resolve it for the
-- view without rewriting saved records. Manual titles are never map data.
function L.outdoorMap(run)
  if run.kind~="field" and (run.kind~="manual" or run.map) then return end
  if L.zoneNames and L.zoneNames[run.zoneID] then return run.zoneID end
  local place=run.location or (run.kind=="field" and not run.renamed and run.name)
  return L.zoneMaps and L.zoneMaps[place] or run.zoneID
end

function L.runLocation(run)
  local zone=L.zoneNames and L.zoneNames[L.outdoorMap(run)]
  if zone then return zone end
  if type(run.location)=="string" and run.location~="" then return run.location end
  -- Older dungeon records preserve their original instance name on rename.
  if run.kind=="dungeon" then
    local name=run.dungeonName or run.name
    if type(name)=="string" and name~="" and name~="Run" then return name end
  end
end

function L.runTitle(run)
  if run.kind=="field" and not run.renamed and (not run.location or run.name==run.location) then
    return L.runLocation(run) or run.name
  end
  return run.name
end

function L.landmark(run)
  if run.kind~="field" then return end
  local spot=run.subzone or run.location or (not run.renamed and run.name)
  if spot and spot~="" and spot~="Run" and L.runLocation(run) and spot~=L.runLocation(run) then return spot end
end

function L.tracker(db)
  local o = db.options
  o.dungeon, o.field, o.costs = o.dungeon~=false, o.field~=false, o.costs==true
  if o.grace~=60 and o.grace~=300 then o.grace=120 end
  if o.idle~=120 and o.idle~=600 then o.idle=300 end
  if not L.integer(o.lootRows) or o.lootRows<1 or o.lootRows>5 then o.lootRows=3 end
  return setmetatable({db=db, credits={}, order={}, cursor=1},Tracker)
end

function Tracker:current()
  local db = self.db
  return db.current and db.runs[#db.runs]
end

function Tracker:finish(now, reason)
  local run = self:current()
  if not run then return end
  run.reason, run.ended = reason or "Finished manually", self.left or now
  self.left, self.activityAt, self.outsideSince, self.reloadRun = nil,nil,nil,nil
  L.finish(self.db,now)
end

-- Confirmations hold the exact run, never a list position. The archive and
-- outside-run records deliberately cannot be removed through this path.
function Tracker:delete(run,now)
  for i,record in ipairs(self.db.runs) do
    if record==run then
      if self:current()==run then self:finish(now) end
      table.remove(self.db.runs,i)
      -- Keep duplicate suppression, but detach any late receipts.
      for _,credit in pairs(self.credits) do
        if credit.run==run then credit.run=nil end
      end
      return true
    end
  end
end

function Tracker:manual(name, now, area, zoneID)
  self:finish(now,"New run")
  local run=L.start(self.db,name,now,"manual")
  -- Preserve the start area. Crossing a zone never renames a manual route.
  if self.kind=="party" then
    run.map,run.location=self.map,self.zoneName or area
  else
    run.location=area or self.zoneName
  end
  run.zoneID=zoneID or self.zoneID
  return run
end

function Tracker:pause(now)
  self.left, self.outsideSince, self.reloadRun = nil,nil,nil
  L.pause(self.db,now)
end

function Tracker:resume(now)
  if self.left and self.kind~="party" then return end
  self.left, self.outsideSince, self.activityAt, self.reloadRun = nil,nil,now,nil
  L.resume(self.db,now)
end

-- PLAYER_LOGOUT fires for both logout and /reload. Stop the clock in either
-- case. Only the next world entry can tell us which one actually happened.
function Tracker:logout(now)
  local run=self:current()
  self.db.liveDungeon=run and run.kind=="dungeon" and self.db.since and run.started or nil
  if self.left then self:finish(self.left,"Left dungeon") else self:pause(now) end
end

function Tracker:enterWorld(reloading)
  local run,started=self:current(),self.db.liveDungeon
  self.db.liveDungeon=nil
  self.reloadRun=reloading and started and run and run.kind=="dungeon" and run.started==started and run or nil
end

-- Leaving as a ghost is not a completed run. Some clients report the
-- resurrection immediately before the instance change on corpse recovery.
function Tracker:death(dead, now)
  if dead==false and self.dead and self.left then self.outsideSince=now end
  self.dead=dead
end

function Tracker:tick(now)
  local db, run = self.db, self:current()
  if not run then return end
  if self.left and not self.dead and now-self.outsideSince>=db.options.grace then
    self:finish(self.left,"Left dungeon")
    return true
  elseif run.kind=="field" and db.since and self.activityAt and now-self.activityAt>=db.options.idle then
    self:finish(self.activityAt,"Idle")
    return true
  end
end

function Tracker:zone(kind, map, name, now, zoneID)
  if not kind then return end -- a loading screen with missing instance data
  if self.reloadRun then
    -- Instance type can arrive before the map ID. Wait for a usable zone
    -- rather than matching a translated name against a numeric ID.
    if kind=="party" and type(self.reloadRun.map)=="number" and (type(map)~="number" or map==0) then return end
    if kind=="party" and self:current()==self.reloadRun and self.reloadRun.map==map then
      self:resume(now)
    end
    self.reloadRun=nil
  end
  self:tick(now)
  local changed = self.kind~=kind or self.map~=map
  self.kind, self.map, self.zoneName, self.zoneID = kind,map,name,zoneID
  local db, run = self.db, self:current()
  if run and (run.kind=="manual" or not db.since and not self.left) then return end
  if kind=="party" then
    if run and run.kind=="dungeon" and run.map==map then
      if map and map~=0 then
        -- A map ID can arrive before its name on the loading screen.
        if name and not L.runLocation(run) then
          run.location=name
          if not run.dungeonName then run.name=name end
        end
        run.zoneID=run.zoneID or zoneID
      end
      if self.left then self:resume(now) end
      return
    end
    if not changed then return end
    self:finish(now,"Entered dungeon")
    if db.options.dungeon then
      local dungeon = L.start(db,name or "Run",now,"dungeon")
      dungeon.map, dungeon.location, dungeon.zoneID = map, name, zoneID
    end
  elseif run and run.kind=="dungeon" and not self.left then
    L.pause(db,now)
    self.left,self.outsideSince = now,now
  elseif run and run.kind=="field" and kind~="none" then
    self:finish(now,"Entered instance")
  elseif run and run.kind=="field" and name and not L.runLocation(run) and run.name=="Run" and not run.renamed then
    -- The first corpse can arrive while only the continent is available.
    run.name,run.location,run.zoneID=name,name,zoneID
  end
end

function Tracker:reset(name, now)
  local run = self:current()
  if run and run.kind=="dungeon" and L.runLocation(run)==name then
    self:finish(now,"Instance reset")
    if self.kind=="party" then
      self.kind = nil
      self:zone("party",self.map,name,now,self.zoneID)
    end
  end
end

function Tracker:boss(id, name, now)
  local run = self:current()
  if not run or run.kind~="dungeon" or not self.db.since or not L.integer(id) or id==0 then return end
  id=aliases[id] or id
  local npc=encounterNPC(run.map,id)
  if npc and name then self.db.names[npc]=name end
  run.bosses=run.bosses or {}
  for _,entry in ipairs(run.bosses) do
    if entry.id==id then
      if name and not entry.name then
        entry.name=name
        if run.finalID==id then run.boss=name end
        return true
      end
      return
    end
  end
  local elapsed=L.elapsed(self.db,now)
  run.bosses[#run.bosses+1]={id=id,npc=npc,name=name,at=elapsed}
  if not run.cleared and final[id] and final[id]==run.map then
    run.cleared,run.boss,run.finalID=elapsed,name,id
  end
  return true
end

function Tracker:activity(run, now)
  if run==self:current() and self.db.since then self.activityAt=now end
end

-- Bounded ring shared by duplicate kill notifications and delayed receipts.
-- Only a GUID equality can tie a receipt back to a kill, even after a new run.
function Tracker:credit(guid, now)
  local credit = self.credits[guid]
  if credit and now-credit.at<=300 then return credit end
end

local function beginKill(self,now,area)
  self:tick(now)
  if self.left and not self.dead then self:finish(self.left,"Left dungeon") end
  local db = self.db
  if not db.current and self.kind=="none" and db.options.field and not self.dead then
    local zone=self.zoneName or area
    local run=L.start(db,zone or "Run",now,"field")
    run.location,run.zoneID=zone,self.zoneID
  end
end

function Tracker:unidentifiedKill(now,area)
  beginKill(self,now,area)
  self:activity(L.unidentifiedKill(self.db),now)
end

function Tracker:kill(guid, npc, now, area)
  if not guid or not L.integer(npc) or npc==0 or self:credit(guid,now) then return end
  beginKill(self,now,area)
  local db=self.db
  local credit = L.kill(db,npc)
  self:activity(credit.run,now)
  local matches=bossIDs[credit.run.map]
  if matches and matches[npc] then self:boss(matches[npc],db.names[npc],now) end
  credit.at = now
  local old = self.order[self.cursor]
  if old and self.credits[old.guid]==old then self.credits[old.guid]=nil end
  credit.guid = guid
  self.order[self.cursor], self.credits[guid] = credit,credit
  self.cursor = self.cursor%512+1
  return credit
end
