-- Deadmines route study. Locations are projected from Kobold DB at export.
-- Corridor hints are our own estimates on the native 1002 x 668 floor art.
-- Do not infer a walk, a patrol, or an exact pull from straight-line distance.
local N=KoboldsCandleNS
local D,W=N.WikiDungeon,N.Wiki
local R={}
N.CompendiumGuideRoute=R

-- The mine has a side tunnel, not a required detour through Miner Johnson.
-- The same approach reaches the ship's four stops. Only trace the shared
-- path to the deck: the cabin and upper deck overlap on the painted map.
R.paths={
  [1]={
    {to=1,245,116,251,150,267,159,249,186,245,220,253,256,270,275,300,286,298,320,288,344,300,370,352,402,387,406},
    {to=2,387,406,438,403,465,398,484,427,468,444,445,463,436,498,439,573,514,579},
    {to=3,optional=true,465,398,482,374,485,349,510,338,528,337},
    {to=4,514,579,584,581,638,605,657,597,648,574,611,547,610,484,576,471,558,443,560,408,590,382},
  },
  [2]={
    {to=4,111,599,79,586,58,557,60,524,83,499,119,508},
    {to=6,119,508,120,423,133,401,209,394,232,384,253,349,330,327,405,324,428,268,416,218,426,175,475,138,509,135,540,153},
    {to=5,540,153,560,178,593,165,632,172,656,194,674,230,668,270,640,275},
  },
}
local route={
  [0]={"Entrance","The first tunnel","Follow the mine south to the first door. Watch the patrol before pulling miners."},
  [1]={"Entrance","Rhahk'Zor","Interrupt Flamestrike. Draw the Watchmen around the bend into the cleared tunnel."},
  [2]={"Rhahk'Zor","Sneed","Take the south fork. Clear space for Terrify, then pick up Sneed as he jumps out."},
  [3]={"Side tunnel","Miner Johnson","Optional rare. Check the north fork, then return to the junction and head south for Sneed."},
  [4]={"Mast Room","Gilnid","Follow the tunnel east and through the Foundry. Watch for Engineers and their summoned golems."},
  [5]={"The ship","Captain Greenskin","Clear the deck and face the Captain away from the group for Cleave."},
  [6]={"Ironclad Cove","Mr. Smite","Watch the gangway. Keep the tank healthy before Smite Stomp can stun the group."},
  [7]={"The ship","Cookie","Find Cookie on the ship. Interrupt Cookie's Cooking to prevent a heal."},
  [8]={"The ship","Edwin VanCleef","Let the tank enter the cabin first. Gather the Blackguards and watch for reinforcements."},
}
-- Route order follows the rooms, while portrait numbers keep the journal's
-- encounter order. The optional tunnel rejoins the main path before Sneed.
local legs={
  [0]={nil,1},[1]={0,2},[2]={1,4},[3]={1,2},[4]={2,6},[6]={4,5},[5]={6,7},[7]={5,8},[8]={7},
}
local steps={
  [0]={
    {"Inside","The portal marks the instance entrance. Follow the tunnel south toward the first door."},
    {"Miners","Pull small groups into a cleared part of the tunnel. A fleeing Miner can bring a patrol back."},
    {"Patrols","Wait for an Evoker or Overseer to reach you before moving deeper into the mine."},
  },
  [1]={
    {"Miners","Pull a few at a time. Slow or stun runners before they bring another group into the fight."},
    {"Patrols","Draw the Evoker or Overseer back into the cleared tunnel. Interrupt Flamestrike or move out of the fire."},
    {"At the door","Give Rhahk'Zor room to walk toward you. Move around the bend to draw any shooting Watchmen closer."},
  },
  [2]={
    {"At the fork","Wait for the patrol to pass the junction. Bring it back through the open door before moving on."},
    {"Optional","The blue branch leads north to Miner Johnson. Take the south passage to continue to the Mast Room."},
    {"Mast Room","Pull Woodcarvers away from the Shredder. Leave enough cleared space for anyone fleeing from Terrify."},
  },
  [3]={
    {"At the fork","Check the north branch before taking the main passage south. Miner Johnson is an optional rare."},
    {"Side tunnel","Keep the fight close to the junction. Stop fleeing Miners before they reach a fresh group."},
    {"Return","Head back to the fork and take the south passage to Sneed in the Mast Room."},
  },
  [4]={
    {"Mast Room","Follow the passage east to the Foundry. Switch to Floor 2 for Gilnid's room."},
    {"Engineers","Interrupt the golem summon or let the tank pick up the extra target before the next group."},
    {"Foundry","Move out of Melt Ore near the Craftsmen. Keep an interrupt ready for Gilnid's Molten Metal."},
  },
  [5]={
    {"On deck","Take the gangway onto the ship. Stay together when a Squallshaper freezes nearby players."},
    {"Pirates","Allow space for a summoned companion. Clear the surrounding targets before engaging the Captain."},
    {"Captain","Turn Greenskin away from the group so Cleave hits only the tank. Remove the harpoon poison if possible."},
  },
  [6]={
    {"Foundry","Leave Gilnid's room by the north passage. Follow the dock toward the ship in Ironclad Cove."},
    {"Gangway","Clear Shipbuilders near the approach. Watch for Blackguards coming out of stealth."},
    {"Mr. Smite","Keep the tank healthy before Smite Stomp. The stun can leave the group unable to act."},
  },
  [7]={
    {"On deck","Several decks share this part of the map. Check the ship for Cookie before heading to the cabin."},
    {"Splash","Stay at range if you can. Acid Splash deals repeated Nature damage to nearby players."},
    {"Cooking","Save an interrupt for Cookie's Cooking. The short cast restores health."},
  },
  [8]={
    {"On deck","Clear Pirates on the way to the cabin. Regroup after a Squallshaper's Frost Nova before moving on."},
    {"Cabin","Let the tank enter first. Watch for hidden Blackguards even if the doorway looks clear."},
    {"New arrivals","Stay close to the healer. Bring reinforcements to the tank and deal with them before returning to VanCleef."},
  },
}
-- Name and effect stay with the game's exact spell ID. A hint only gives
-- actionable context for this instance and is never exported to other casts.
local advice={
  [113]="Interrupt to keep the target mobile.",
  [122]="Wait for rooted allies before moving on.",
  [2138]="Fire damage. Keep your health up.",
  [3391]="Extra swings can land quickly. Keep the tank healed.",
  [3603]="Expect slower casts. Start heals early.",
  [3605]="Interrupt the summon or pick up the golem.",
  [4979]="Switch targets during the 10 sec Fire immunity.",
  [5115]="Pull away from allies before the attack speed buff.",
  [5141]="Pick up Sneed when he leaves the Shredder.",
  [5159]="Move away from the blast to avoid the slow.",
  [5172]="Watch for a second target.",
  [5174]="Interrupt the heal.",
  [5200]="Bring the new Blackguards to the tank.",
  [5208]="Remove the poison if possible.",
  [5213]="Interrupt to prevent the burn and slow.",
  [5532]="Face away from allies to avoid a second hit.",
  [6016]="Armor reduced by 50% for 20 sec. Watch the tank.",
  [6304]="The tank is stunned for 3 sec. Have a heal ready.",
  [6306]="Keep your distance from Cookie.",
  [6408]="Watch the group’s flank for a hidden attacker.",
  [6432]="Top up the tank before the group stun.",
  [6435]="Keep a heal ready through the stun.",
  [6466]="Cover stunned allies until they can move.",
  [6660]="Break line of sight to draw the shooter closer.",
  [6685]="Use cover to avoid the armor reduction.",
  [6713]="Use a spell to hold threat while disarmed.",
  [7399]="Clear nearby packs before a player flees.",
  [9053]="Interrupt the 3 sec cast or move behind cover.",
  [11829]="Interrupt the 3 sec cast or move out of the fire.",
  [12544]="The armor can slow melee attackers.",
  [1785]="Stay by the tank as you approach the cabin.",
}
local order={598,1729,634,1725,4416,641,4417,4418,1731,622,3947,657,1732,636}
local priority={[1729]=11829,[4417]=6685,[4418]=113,[641]=5532,[1732]=122,[636]=1785,[642]=7399}
-- Group the approach by room. These are enemies to prepare for, not claims
-- about specific patrols or which targets the player has to fight.
local approach={
  [0]={598,1729,634,4416},[1]={598,1729,634,1725,4416},[2]={598,1729,634,641},
  [3]={598,634},[4]={4416,1731,622,3947},[5]={657,1732},[6]={3947,636},
  [7]={657,1732},[8]={636,657,1732},
}
local caution={
  [598]="Stop fleeing Miners",[1729]="Interrupt the cast",[634]="Pull away from allies",
  [1725]="Break line of sight",[4416]="Watch the tank's armor",[641]="Face away from allies",
  [4417]="Take cover",[4418]="Interrupt the root",[1731]="Step out of range",
  [622]="Interrupt the summon",[3947]="Clear the way to the ship",[657]="Watch for a second target",
  [1732]="Wait for rooted players",[636]="Protect the healer",
}
local places={
  [1]="First door",[2]="Mast Room",[3]="Optional rare",[4]="Goblin Foundry",[5]="The ship",
  [6]="Ironclad Cove",[7]="The ship",[8]="The ship",
}
local function advise(casts,id)
  for i,cast in ipairs(casts) do
    cast.hint=advice[cast.spell] or cast.effect
    if cast.hint and cast.hint~=cast.effect then cast.tip[#cast.tip+1]=cast.hint end
    if cast.spell==priority[id] then casts[i],casts[1]=casts[1],cast end
  end
  return casts
end
local function range(lo,hi)
  if not lo then return "?" end
  return W.num(lo)..(hi and hi~=lo and ("-"..W.num(hi)) or "")
end
local function profile(r,locations,casts)
  local id=r.id
  local kind=N.WikiData.cp("kind",id) or {}
  local combat=N.WikiData.cp("combat",id)
  local low,high
  for _,row in ipairs(combat or {}) do
    for _,health in ipairs(row.health or {}) do
      if health>0 then low,high=math.min(low or health,health),math.max(high or health,health) end
    end
  end
  local measured=N.WikiCreature.measured({combat=combat})
  local melee=D.melee(id,measured)
  local floors,seen={},{}
  for _,pt in ipairs(locations) do
    if not seen[pt[1]] then floors[#floors+1]=pt[1] seen[pt[1]]=true end
  end
  local rank=N.WikiCreature.RANK_WORD[r.rank] or (r.rank==0 and "Normal" or "?")
  local level=range(kind.lv_lo or r.minLevel,kind.lv_hi or r.maxLevel)
  local meta=rank.." "..(kind.type or "creature"):lower().."  ·  "..range(low,high).." HP"
  local note=#locations..(#locations==1 and " location" or " locations")
  local m={id=id,label=r.name,locations=locations,floors=seen,floorLabel=table.concat(floors,", "),
    points=#locations,rank=rank,level=level,meta=meta,note=note,
    perHit=melee and melee:gsub(" a hit$",""):gsub(" to ","-") or "?",spells=advise(casts({id}),id),
    icon=N.CompendiumEncounterArt.icon(id,nil,r.name),watch=N.CompendiumStopsData.watch[id],caution=caution[id],
    action={kind="creature",id=id,tab="Abilities"},drops={kind="creature",id=id,tab="Drops"}}
  local words={m.label,tostring(id)}
  for _,spell in ipairs(m.spells) do words[#words+1]=spell.label end
  m.search=table.concat(words," "):lower()
  m.tip={r.name,m.meta,"Level "..level.."  ·  "..note.." in this instance",melee or "Melee damage unknown"}
  return m
end

-- On a shared floor prefer the current route stop, then a measured position.
-- Never transfer a map pin across floors or infer a walk from the nearest NPC.
local function locate(m,which,orderByID,chosen)
  local best,score=nil,-1
  for _,pt in ipairs(m.locations) do
    if not which or pt[1]==which then
      local stop=orderByID[pt[4]]
      local n=(not pt[5] and 4 or 0)+(stop==chosen and 2 or 0)+(stop and stop.order>0 and 1 or 0)
      if n>score then best,score=pt,n end
    end
  end
  return best
end
local function roster(ctx,v,p,locations,casts,floor)
  local state=ctx.state
  local byID,byStop,all={},{},{}
  for _,row in pairs(v.byOrder) do byStop[row.boss.id]=row end
  local lookup={}
  for _,row in ipairs(v.monsters or {}) do lookup[row.id]=row end
  local function add(id)
    if lookup[id] and locations[id] then
      local monster=profile(lookup[id],locations[id],casts)
      byID[id]=monster
      all[#all+1]=monster
    end
  end
  for _,id in ipairs(order) do add(id) end
  for _,m in ipairs(v.monsters or {}) do if not byID[m.id] then add(m.id) end end
  local function matches(m)
    return (not state.trashFloor or m.floors[state.trashFloor])
      and (not state.trashRank or m.rank==state.trashRank)
      and m.search:find((state.trashQuery or ""):lower(),1,true)
  end
  local function clear()
    state.trashRank,state.trashFloor,state.trashQuery,state.trashTop=nil,nil,nil,0
  end
  local function select(m,wanted)
    if not state.guideTrash and state.trashFloor and state.trashFloor~=floor then state.trashFloor=nil end
    state.guideTrash=true
    state.trashReveal=true
    if m and not matches(m) then clear() end
    state.monster=m and m.id
    if not m then
      if state.trashFloor and floor~=state.trashFloor then
        state.floorZoom=nil
        local target=v.byOrder[state.trashFloor==1 and 1 or 4]
        state.encounter=target.boss.id
        if v.map then W.pick("mapChoice",{floor=state.trashFloor,id=state.encounter}) else ctx.refresh() end
      else ctx.refresh() end
      return
    end
    local pt=locate(m,wanted or state.trashFloor or floor,byStop,v.chosen) or locate(m,nil,byStop,v.chosen)
    if not pt then ctx.refresh() return end
    local stop=byStop[pt[4]]
    if not stop or stop.order==0 then stop=v.byOrder[1] end
    -- A recorded Craftsman by the Foundry can be geometrically closest to
    -- the optional north fork on floor one. Anchor it to the main route.
    if pt[1]==1 and m.id==1731 then stop=v.byOrder[2] end
    if stop then
      if state.encounter~=stop.boss.id then state.previewScroll=0 end
      state.encounter=stop.boss.id
    end
    if floor~=pt[1] then
      state.floorZoom=nil
      if v.map then W.pick("mapChoice",{floor=pt[1],id=state.encounter}) else ctx.refresh() end
    else
      if state.floorZoom then state.floorZoom.cx,state.floorZoom.cy=pt[2],pt[3] end
      ctx.refresh()
    end
  end
  local function nearest(wanted)
    local first,localChoice,current
    for _,m in ipairs(all) do
      if matches(m) then
        first=first or m
        if m.floors[wanted] then
          localChoice=localChoice or m
          if m.id==state.monster then return m end
          local pt=locate(m,wanted,byStop,v.chosen)
          if not current and pt and pt[4]==v.chosen.boss.id then current=m end
        end
      end
    end
    return current or localChoice or first
  end
  local function filter(key,value)
    state[key],state.trashTop=value,0
    if key=="trashFloor" and value then state.floorZoom=nil end
    select(nearest(state.trashFloor or floor))
  end
  local t={rows={},filter=filter,all=all,byID=byID}
  v.trash=t
  for _,m in ipairs(all) do m.preview=function() select(m) end end
  t.open=function()
    if state.guideTrash then
      state.guideTrash,state.monster=nil,nil
      ctx.refresh()
    else
      if state.trashFloor and state.trashFloor~=floor then state.trashFloor=nil end
      local pick=byID[state.lastEnemy]
      if not pick or not matches(pick) or not pick.floors[floor] then pick=nearest(floor) end
      select(pick)
    end
  end
  t.clear=function() clear() select(nearest(floor)) end
  if state.guideTrash then
    t.active=true
    p.all=true
    p.monsters=t.rows
    for _,m in ipairs(all) do
      if matches(m) then
        t.rows[#t.rows+1]=m
        if m.id==state.monster and m.floors[floor] then
          m.selected=true
          t.index,t.picked,p.picked=#t.rows,m,m
          state.lastEnemy=m.id
          t.points={}
          t.estimated=0
          for _,pt in ipairs(m.locations) do
            if pt[1]==floor then
              t.points[#t.points+1]=pt
              if pt[5] then t.estimated=t.estimated+1 end
            end
          end
        end
      end
    end
    for i,tb in ipairs(v.floors) do
      local change=tb.action
      tb.action=function()
        if state.trashFloor then state.trashFloor=i end
        local picked=nearest(i)
        if picked and picked.floors[i] then select(picked,i)
        else
          -- Explicitly switching floors can invalidate an enemy or spell
          -- query. Keep the text, clear its pins and scope the empty list.
          state.trashFloor=i
          change()
        end
      end
    end
  else
    p.approach={}
    for _,id in ipairs(approach[v.chosen.order] or {}) do
      if byID[id] then p.approach[#p.approach+1]=byID[id] end
    end
    -- The nearby roster is local to this leg. Its destination always uses
    -- the exact enemy in the complete route table, irrespective of filters.
    for _,m in ipairs(p.monsters) do
      local enemy=byID[m.id]
      if enemy then
        m.profile=enemy
        m.preview=function() select(enemy) end
      end
    end
  end
  p.showAll=t.open
end

local function equipment(b,p,makeGear)
  p.gear={}
  local function add(row,source)
    local item=makeGear(row,source)
    if item then
      p.gear[#p.gear+1]=item
      if item.itemNote then p.oldRates=true end
    end
  end
  if b.helper==642 and not W.hidden("creature",642) then
    -- The Shredder is a separate holder. Its drops must open on it, not
    -- on Sneed, even though both phases share one encounter in the guide.
    for _,row in ipairs(N.WikiData.cp("dropsBy","kill",b.helper) or {}) do
      if row.item and not W.hidden("item",row.item) then
        local r={item=row.item,how="kill",source=row.source,label=row.label,chance=row.chance}
        N.WikiData.resolveDrop(row.item,b.helper,r,row)
        add(r,{npc=b.helper,name="Shredder"})
      end
    end
    local m=N.WikiCreature.measured({combat=N.WikiData.cp("combat",b.helper)})
    local hit=D.melee(b.helper,m)
    p.phase={name="Sneed's Shredder",health=m.healthBox,perHit=hit and hit:gsub(" to ","-"),
      action={kind="creature",id=b.helper,tab="Drops"}}
  end
  for _,row in ipairs(b.drops or {}) do add(row,b) end
  table.sort(p.gear,function(a,b)
    if a.holder~=b.holder then return a.holder<b.holder end
    if a.chance~=b.chance then return (a.chance or -1)>(b.chance or -1) end
    return a.item<b.item
  end)
end

function R.decorate(ctx,v,p,casts,makeGear)
  if D.keyOf(ctx.id)~="m291" or #v.rows~=8 then return end
  if v.map and (v.map.art.fallback or v.map.art.art~="deadmines") then return end
  local door=N.CompendiumStopsData.doors.m291
  if not (door and door.locations) then return end
  local row=v.chosen
  local data=route[row.order]
  if not data then return end
  -- The native map may be unavailable on a client. Keep the roster, links
  -- and recorded enemy floors even without drawing the route or its pins.
  local floor=v.map and v.map.floor or (row.order>=4 and 2 or 1)
  local function jump(index)
    local target=v.byOrder[index]
    if target then return {label=target.boss.name,action=target.preview} end
  end
  local i=row.order
  v.route={from=data[1],to=data[2],note=data[3],steps=steps[i],order=i,
    previous=jump(legs[i][1]),next=jump(legs[i][2])}
  p.previous=v.route.previous and v.route.previous.action
  p.next=v.route.next and v.route.next.action
  p.previousTip=v.route.previous and {"Previous stop",v.route.previous.label}
  p.nextTip=v.route.next and {"Next stop",v.route.next.label}
  if places[i] then
    p.subtitle="Boss "..i.." of "..#v.rows.."  ·  "..places[i].."  ·  Floor "..floor
    if not ctx.state.guideTrash then equipment(row.boss,p,makeGear) end
  end
  if p.numbers[3] and p.numbers[3][1]=="Damage" then p.numbers[3][1]="Per hit" end
  advise(p.spells,row.boss.npc)
  if row.boss.helper==642 then
    local both=advise(casts({642,643}),642)
    if #both>0 then p.spells=both end
  end
  if v.monsters and #v.monsters>0 then roster(ctx,v,p,door.locations,casts,floor) end
end
