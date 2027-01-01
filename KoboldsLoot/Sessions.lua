-- Per-character aggregates. Item 0 is coin in copper. No combat or loot-window
-- identifiers are saved. Only the adapter holds short-lived kill credits.
local _, L = ...
local function integer(n)
  return type(n) == "number" and n >= 0 and n < math.huge and n == math.floor(n)
end
L.integer = integer

local function prepare(run)
  run.rows = run.rows or {}
  run.kills = run.unidentified or 0
  for npc, row in pairs(run.rows) do
    row.kills, row.hits, row.counts = row.kills or 0, row.hits or {}, row.counts or {}
    -- Old saves may contain loot with no recorded kills or corpse IDs.
    -- Preserve its value, but never charge it to the next observed kill.
    if npc~=0 and row.kills==0 and next(row.items) then
      row.untracked={}
      for id,qty in pairs(row.items) do row.untracked[id]=qty end
      row.incomplete=nil
    end
    run.kills = run.kills + row.kills
  end
  if run.kills==0 then run.incomplete=nil end
end

function L.restore(db)
  if type(db) ~= "table" then db = {} end
  if db.version and db.version ~= 1 and db.version ~= 2 and db.version ~= 3 then return end
  db.version = 3
  for _, k in ipairs({"runs", "edits", "names", "items", "variants", "outside", "options", "costEdits"}) do
    if type(db[k]) ~= "table" then db[k] = {} end
  end
  db.mode = db.mode == "vendor" and "vendor" or "ah"
  for _, run in ipairs(db.runs) do
    prepare(run)
    run.kind=run.kind or "manual"
  end
  if db.past then prepare(db.past) end
  prepare(db.outside)
  if not db.runs[#db.runs] then db.current = nil end
  db.since = nil -- start paused until the client confirms a same-dungeon UI reload
  return db
end

-- Prior saves kept just the most recent label for a base item ID. It
-- describes a particular drop only if exactly one copy exists anywhere.
function L.onlyDrop(db,id)
  local row,owner
  local function visit(run)
    if not run then return true end
    for _,source in pairs(run.rows) do
      local qty=source.items[id]
      if qty then
        if row or qty~=1 then return false end
        row,owner=source,run
      end
    end
    return true
  end
  if not visit(db.outside) or not visit(db.past) then return end
  for _,run in ipairs(db.runs) do if not visit(run) then return end end
  return row,owner
end

function L.recoverGear(db,variant)
  local id,key=variant.id,variant.key
  if db.variants[key] or db.items[id]~=variant.name then return end
  local row,run=L.onlyDrop(db,id)
  if not row then return end
  local function rekey(t)
    if t and t[id] then t[key],t[id]=t[id],nil end
  end
  rekey(row.items)
  rekey(row.hits)
  rekey(row.counts)
  rekey(row.untracked)
  rekey(run.counts)
  rekey(db.edits)
  db.variants[key]=variant
end

local function increment(map, id, qty)
  map[id] = (map[id] or 0) + qty
end

local function sourceRow(run, source)
  local row = run.rows[source]
  if not row then
    row = { items={}, counts={}, kills=0, hits={} }
    run.rows[source] = row
  end
  return row
end

-- Keep empty kills, item-bearing kills and per-item session counts on rollover.
-- Several sources of an item in one run count only once overall.
local function archive(db, run)
  local past = db.past or { name="Earlier", rows={}, counts={}, elapsed=0, kills=0 }
  db.past = past
  past.runs = (past.runs or 0) + 1
  past.elapsed = past.elapsed + run.elapsed
  past.kills = past.kills + run.kills
  if run.unidentified then past.unidentified=(past.unidentified or 0)+run.unidentified end
  past.incomplete = past.incomplete or run.incomplete
  if run.supplies then
    past.supplies = past.supplies or {}
    past.tracked = (past.tracked or 0) + 1
    past.costPartial = past.costPartial or run.costPartial
    for id,qty in pairs(run.supplies) do increment(past.supplies,id,qty) end
  end
  local seen = {}
  for npc, row in pairs(run.rows) do
    local target = sourceRow(past,npc)
    target.kills = target.kills + row.kills
    if row.emptyLoot then target.emptyLoot=(target.emptyLoot or 0)+row.emptyLoot end
    target.incomplete = target.incomplete or row.incomplete or run.incomplete
    target.runs = (target.runs or 0) + 1
    if row.untracked then
      target.untracked=target.untracked or {}
      for id,qty in pairs(row.untracked) do increment(target.untracked,id,qty) end
    end
    for id, qty in pairs(row.items) do
      increment(target.items,id,qty)
      increment(target.hits,id,row.hits[id] or 0)
      increment(target.counts,id,1)
      if not seen[id] then increment(past.counts,id,1) end
      seen[id] = true
    end
  end
end

function L.start(db, name, now, kind)
  if db.current then return end
  if #db.runs >= 100 then archive(db, table.remove(db.runs,1)) end
  local run = {name=name, started=now, elapsed=0, rows={}, kills=0, kind=kind or "manual"}
  if db.options.costs then run.supplies = {} end
  db.runs[#db.runs+1] = run
  db.current, db.since = true, now
  return run
end

function L.elapsed(db, now)
  if not db.current then return 0 end
  return db.runs[#db.runs].elapsed + math.max(0, now - (db.since or now))
end

function L.pause(db, now)
  if db.current then db.runs[#db.runs].elapsed = L.elapsed(db, now) end
  db.since = nil
end

function L.resume(db, now)
  if db.current and not db.since then db.since = now end
end

function L.finish(db, now)
  L.pause(db, now)
  db.current = nil
end

function L.trackCosts(db, on)
  on = on == true
  if on==db.options.costs then return end
  db.options.costs = on
  local run = db.current and db.runs[#db.runs]
  if run then
    run.costPartial = true
    if on then run.supplies = run.supplies or {} end
  end
end

function L.setUsage(run, id, qty)
  if not run or run.runs or not run.supplies or not integer(id) or id==0
      or not integer(qty) or qty>999999 then return false end
  run.supplies[id] = qty>0 and qty or nil
  return true
end

function L.consume(db, id)
  if not db.since or not db.options.costs then return end
  local run = db.runs[#db.runs]
  return L.setUsage(run,id,(run.supplies[id] or 0)+1)
end

function L.kills(db, npc)
  local function n(run)
    if not run then return 0 end
    if not npc then return run.kills end
    return run.rows[npc] and run.rows[npc].kills or 0
  end
  local kills = n(db.outside) + n(db.past)
  for _,run in ipairs(db.runs) do kills = kills+n(run) end
  return kills
end

function L.kill(db, npc)
  if not integer(npc) or npc==0 then return end
  local run = db.since and db.runs[#db.runs] or db.outside
  local row = sourceRow(run,npc)
  run.kills, row.kills = run.kills+1, row.kills+1
  return {run=run, npc=npc, seen={}}
end

-- A confirmed empty window can have no readable creature ID. Keep those
-- kills separate from monster rates and from source 0 (unassigned income).
function L.unidentifiedKill(db)
  local run=db.since and db.runs[#db.runs] or db.outside
  run.unidentified=(run.unidentified or 0)+1
  run.kills=run.kills+1
  return run
end

-- A later slot on the same corpse supersedes an empty window. Reopening
-- an already looted body cannot turn a real drop into an empty kill.
function L.corpseLoot(credit,empty)
  if not credit or not credit.run or credit.hadSlots then return end
  local row=credit.run.rows[credit.npc]
  if not empty then
    credit.hadSlots=true
    if not credit.emptyLoot then return end
    row.emptyLoot=row.emptyLoot-1
    credit.emptyLoot=nil
  elseif not credit.emptyLoot and not next(credit.seen) then
    credit.emptyLoot=true
    row.emptyLoot=(row.emptyLoot or 0)+1
  else return end
  return true
end

function L.add(db, source, id, qty, credit, variant)
  if not integer(source) or not integer(id) or not integer(qty) or qty==0 then return end
  if credit and (credit.npc~=source or not credit.run) then return end
  local run = credit and credit.run or db.since and db.runs[#db.runs]
  if not run then return end
  if variant and variant.id==id then
    id=variant.key
    db.variants[id]=db.variants[id] or variant
  end
  local row = sourceRow(run,source)
  increment(row.items,id,qty)
  if not credit then
    if source~=0 then
      row.untracked=row.untracked or {}
      increment(row.untracked,id,qty)
    end
  elseif not credit.seen[id] then
    increment(row.hits,id,1)
    credit.seen[id] = true
  end
  return true
end

local function round(n)
  if n<0 then return -math.floor(-n+.5) end
  return math.floor(n+.5)
end

function L.hourly(value, seconds)
  if value and seconds>0 then return round(value*3600/seconds) end
end

-- A net figure needs a priced sale and a complete supply record. Keep
-- partial arithmetic in summaries for older callers, but never display it.
function L.netReturn(value,cost,partialLoot,partialUsage)
  if value and cost and not partialLoot and not partialUsage then return value-cost end
end

local function empty()
  return { pieces=0, unique=0, coin=0, missing=0, value=0, items={}, auctions=0,
    kills=0, emptyLoot=0, unidentified=0, runs=0, outside=0, unratedPieces=0, unratedValue=0 }
end

local function averages(bucket)
  if bucket.incomplete or bucket.kills==0 then return end
  bucket.perKill = (bucket.pieces-bucket.unratedPieces)/bucket.kills
  bucket.valuePerKill = round((bucket.value-bucket.unratedValue)/bucket.kills)
  for _, item in pairs(bucket.items) do
    if item.qty>item.unrated then
      item.perKill, item.rate = (item.qty-item.unrated)/bucket.kills, item.hits/bucket.kills
    end
  end
end

local kindNames={boss="Bosses",trash="Trash",world="World",other="Other"}
local kindOrder={boss=1,trash=2,world=3,other=4}

local function groupOrder(a,b)
  if a.value~=b.value then return a.value>b.value end
  if a.name~=b.name then return a.name<b.name end
  return a.key<b.key
end

-- nil selects lifetime, including receipts linked to kills outside runs.
-- Index 0 selects archived runs. Resolve each item's current value only once.
-- Passing options enables item.origins[npc]. Filter by kind and/or npc before
-- merging, then optionally group by "type", "monster" or "location". Time and
-- supplies belong to the selected runs. No net is inferred for a filtered view.
function L.summary(db, selected, lookup, options)
  local all, quotes = empty(), {}
  local mode=options and options.group
  local grouped=(mode=="type" or mode=="location") and {}
  local byKind,byNPC=options and options.kind,options and options.npc
  local filtered=byKind or byNPC
  if options then all.groups={} end
  all.sources, all.elapsed, all.timedValue, all.variantIDs = {}, 0, 0, {}
  all.supplies, all.cost, all.missingCosts, all.tracked = {}, 0, 0, 0
  local function infoFor(id, forCost)
    if not quotes[id] or (forCost and quotes[id].skippedAH) then
      quotes[id] = lookup(id,forCost) or {}
    end
    return quotes[id]
  end
  local function count(bucket, id, qty, sessions, hits, unrated, origin)
    if unrated>0 then bucket.untracked=true end
    if id == 0 then
      bucket.coin, bucket.value = bucket.coin + qty, bucket.value + qty
      bucket.unratedValue = bucket.unratedValue + unrated
      return
    end
    local row = bucket.items[id]
    if not row then
      local info = infoFor(id)
      local rule = db.edits[id] or db.mode
      local each, basis = L.unit(info, rule)
      local variant=db.variants[id]
      if variant then all.variantIDs[variant.id]=true end
      row = { id=variant and variant.id or id, key=id, link=variant and variant.link,
        qty=0, sessions=0, hits=0, unrated=0, each=each, basis=basis, age=info.age,
        name=info.rollName or variant and variant.name or info.name or ("Item " .. id), icon=info.icon, quality=info.quality }
      bucket.items[id] = row
      bucket.unique = bucket.unique + 1
      if basis == "AH" then bucket.auctions = bucket.auctions + 1 end
    end
    if origin then
      row.origins=row.origins or {}
      increment(row.origins,origin,qty)
    end
    bucket.pieces = bucket.pieces + qty
    bucket.unratedPieces = bucket.unratedPieces + unrated
    row.unrated = row.unrated + unrated
    row.qty, row.sessions = row.qty + qty, row.sessions + sessions
    row.hits = row.hits + (hits or 0)
    if row.each then
      row.value = row.qty * row.each
      bucket.value = bucket.value + qty * row.each
      bucket.unratedValue = bucket.unratedValue + unrated * row.each
    else bucket.missing = bucket.missing + qty end
  end
  local function addKills(bucket,run,src,outside)
    bucket.kills=bucket.kills+src.kills
    bucket.emptyLoot=bucket.emptyLoot+(src.emptyLoot or 0)
    if outside then bucket.outside=bucket.outside+src.kills end
    bucket.incomplete=bucket.incomplete or src.incomplete or run.incomplete
  end
  local function section(run,kind,src,outside,seen)
    local key,name=kind,kindNames[kind]
    if mode=="location" then
      key=L.runLocation and L.runLocation(run) or "Unknown location"
      name=key
    end
    local group=grouped[key]
    if not group then
      group=empty()
      group.key,group.name=key,name
      grouped[key]=group
      all.groups[#all.groups+1]=group
    end
    addKills(group,run,src,outside)
    -- All sources contributing this stack in one run share a single session.
    if not seen[group] then
      if not outside then group.runs=group.runs+(run.runs or 1) end
      seen[group]={}
    end
    return group
  end
  -- Resolve the original source before combining identical drops. One NPC
  -- may occur as a boss in a dungeon and as a world mob on another route.
  local function includeSource(run,npc,src,outside,seen)
    if byNPC and byNPC~=npc then return end
    local kind=L.sourceKind and L.sourceKind(run,npc) or "other"
    if byKind and byKind~=kind then return end
    local bucket=all.sources[npc]
    if not bucket then
      bucket=empty()
      all.sources[npc]=bucket
      bucket.id,bucket.key,bucket.kind=npc,npc,kind
      bucket.name=npc==0 and "Unknown source" or db.names[npc] or ("Creature "..npc)
      if mode=="monster" then all.groups[#all.groups+1]=bucket end
    elseif bucket.kind~=kind then bucket.kind="mixed" end
    addKills(bucket,run,src,outside)
    addKills(all,run,src,outside)
    if not outside then bucket.runs=bucket.runs+(src.runs or 1) end
    local group=grouped and section(run,kind,src,outside,seen)
    for id,qty in pairs(src.items) do
      local unrated=src.untracked and src.untracked[id] or 0
      local visits=outside and 0 or src.counts[id] or 1
      count(bucket,id,qty,visits,src.hits[id],unrated,options and npc)
      local sessions=byNPC and visits or (run.counts and run.counts[id]) or 1
      count(all,id,qty,(outside or seen[id]) and 0 or sessions,src.hits[id],unrated,options and npc)
      seen[id]=true
      if group then
        count(group,id,qty,(outside or seen[group][id]) and 0 or sessions,src.hits[id],unrated,npc)
        seen[group][id]=true
      end
    end
  end
  local function include(run, outside)
    local before = all.value
    if not outside then
      all.runs = all.runs + (run.runs or 1)
      all.elapsed = all.elapsed + run.elapsed
      if run.supplies then
        all.tracked = all.tracked + (run.tracked or 1)
        all.costPartial = all.costPartial or run.costPartial
        for id,qty in pairs(run.supplies) do
          local item = all.supplies[id]
          if not item then
            local info = infoFor(id,true)
            local each, basis = L.costUnit(info,db.costEdits[id])
            item = {id=id, name=info.name or ("Item "..id), icon=info.icon, quality=info.quality,
              each=each, basis=basis, age=info.age, qty=0, sessions=0}
            all.supplies[id] = item
          end
          item.qty = item.qty+qty
          if item.each then
            item.value = item.qty*item.each
            all.cost = all.cost+qty*item.each
          else all.missingCosts = all.missingCosts+qty end
        end
      end
    end
    -- Unknown empty corpses belong to the run, never to a particular source.
    if not filtered then
      local unknown=run.unidentified or 0
      all.kills=all.kills+unknown
      all.unidentified=all.unidentified+unknown
      all.emptyLoot=all.emptyLoot+unknown
      all.incomplete=all.incomplete or run.incomplete
      if outside then all.outside=all.outside+unknown end
    end
    local seen={}
    for npc,src in pairs(run.rows) do includeSource(run,npc,src,outside,seen) end
    if not outside then all.timedValue = all.timedValue + all.value-before end
  end
  if not selected then include(db.outside,true) end
  if db.past and (not selected or selected[0]) then include(db.past) end
  for i, run in ipairs(db.runs) do
    if not selected or selected[i] then include(run) end
  end
  if all.tracked>0 then
    all.costPartial = all.costPartial or all.tracked<all.runs
    if not filtered and all.missingCosts==0 then all.net = all.timedValue-all.cost end
  end
  averages(all)
  for _,bucket in pairs(all.sources) do averages(bucket) end
  if grouped then
    for _,group in ipairs(all.groups) do averages(group) end
  end
  if mode=="type" then
    table.sort(all.groups,function(a,b) return kindOrder[a.key]<kindOrder[b.key] end)
  elseif mode then
    table.sort(all.groups,groupOrder)
  end
  return all
end
