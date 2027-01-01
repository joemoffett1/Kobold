-- Native search shares Candle's stepped name index, selection and navigation.
local NS=KoboldsCandleNS
local S={}
NS.CompendiumSearch=S
local SV=NS.SearchView
local extras={
  {key="talents",title="Talents",icon="Interface\\Icons\\INV_Misc_Book_07"},
  {key="trainers",title="Trainers",icon="Interface\\Icons\\INV_Misc_Book_09"},
  {key="recipes",title="Recipes",icon="Interface\\Icons\\INV_Scroll_03"},
  {key="bosses",title="Bosses",icon="Interface\\Icons\\INV_Misc_Bone_ElfSkull_01"},
  {key="boards",title="Trade",icon="Interface\\Icons\\INV_Misc_Note_01"},
}
function S.options(scope,state)
  local opts=SV.options(scope,not (state and state.fromMap),state and state.includeSide,state and state.filters)
  opts.redesign,opts.lane=true,"compendium"
  return opts
end
-- Explicit choices only. Never persist unfinished edits or character data.
local recent={}
function S.remember(text,scope)
  text=tostring(text or ""):match("^%s*(.-)%s*$")
  local folded=SV.fold(text)
  if #folded<2 and not tonumber(folded) then return end
  for i,r in ipairs(recent) do
    if r.key==folded and r.scope==scope then table.remove(recent,i) break end
  end
  table.insert(recent,1,{query=text,key=folded,scope=scope})
  recent[7]=nil
end
function S.clearRecent() recent={} end
function S.hasRecents() return #recent>0 end
function S.recentLines()
  local lines={{kind="note",title=true,text="Recent searches"}}
  for _,r in ipairs(recent) do
    local scope=r.scope and NS.SearchKeys.scope(r.scope)
    lines[#lines+1]={kind="row",action="recent",group="recent",key=r.query.."/"..(r.scope or ""),
      text=r.query,name=r.query,query=r.query,recentScope=r.scope,detail=scope and scope.label or "All types",
      icon="Interface\\Icons\\INV_Misc_Spyglass_03"}
  end
  lines[#lines+1]={kind="note",text="Clear recent searches",action="clearRecent"}
  return lines
end
local starting,active
-- A visit owns the query and its filters, never an index, job or decoded rows.
-- The map searches the character's side until the player explicitly widens it.
function S.current()
  local here=NS.Wiki.current()
  if not here or here.kind~="search" or NS.Hub.where()~="page" then return end
  local visit=NS.Wiki.visit()
  if visit and visit.redesign then return visit.redesign,here.id end
end
function S.task()
  local state=S.current()
  return active and active.state==state and active or nil
end
function S.open(text,scope,options)
  text=NS.State.trim(text or "")
  if text=="" then return false end
  S.remember(text,scope)
  if scope=="Quest" and not tonumber(text) and not NS.SearchKeys.hasKey(text) and NS.Compendium.open("quests",nil,nil,"all") then
    local visit=NS.Wiki.visit()
    visit.redesign=visit.redesign or {}
    visit.redesign.text,visit.redesign.scroll=text,0
    NS.Redesign.refresh()
    return true
  end
  -- Wiki coalesces identical destinations. A second submission of the
  -- same query can still change the side or the menu filters in the bar.
  local state,oldScope=S.current()
  if options and state and oldScope==scope and state.query==text
      and (state.includeSide~=options.includeSide or state.filters~=options.filters) then
    state.includeSide=options.includeSide
    return S.filter(options.filters)
  end
  starting=options or {fromMap=NS.Hub.where()=="hub"}
  local opened=NS.Compendium.open("search",scope,text)
  starting=nil
  return opened
end
-- Independent cursors keep a scoped search from decoding every recipe, trainer
-- and dungeon. Share finished groups between the full page and the palette.
local scopes={Item="recipes",Spell="talents",NPC="trainers",Creature="trainers",Profession="boards",Instances="bosses"}
local indexes={}
local function add(list,id,name,detail,action,role)
  if not name or name=="" then return end
  list[#list+1]={group=list.key,id=id,name=name,f=SV.fold(name),detail=detail,action=action,role=role}
end
local steps={}
function steps.boards(list)
  add(list,"writs","Merchant's Favor","Professions",{kind="writs"})
  list[#list].alias=SV.fold("Writs and crates")
  return true
end
function steps.talents(list)
  list.classes=list.classes or NS.WikiClassData.classes()
  local c=list.classes[list.at]
  if not c then return true end
  -- Match the current class browser, including the realm's Shaman tree.
  -- Reuse the existing per-class index slice and keep legacy IDs routable.
  for _,t in ipairs(NS.CompendiumShaman.talents(c.id)) do
    if t.id and t.name and t.name~="" then
      add(list,t.id,t.name,c.name.." · "..(t.treeName or "Talents"),{kind="talent",id=t.id})
      list[#list].spell,list[#list].maxRank=t.spell,t.max_rank
    end
  end
  list.at=list.at+1
end
function steps.trainers(list)
  local crafts=list.source
  list.ids=list.ids or (crafts and crafts.trainerIds and crafts.trainerIds() or {})
  for i=list.at,math.min(list.at+31,#list.ids) do
    local id=list.ids[i]
    local header=NS.WikiData.npcHead(id)
    if header and header[1] and header[2] and header[2]~="" and not NS.WikiData.hidden("creature",id) then
      add(list,id,header[1],header[2],{kind="creature",id=id},SV.fold(header[2]))
    end
  end
  list.at=list.at+32
  return list.at>#list.ids
end
function steps.recipes(list)
  local d=list.source
  if not d then return true end
  if not d.ready then NS.WikiProfData.step() return end
  local skill=list.skill
  if not skill or list.at>#d.of[skill].recipes then
    skill=next(d.of,skill)
    if not skill then return true end
    list.skill,list.at,list.name=skill,1,NS.WikiProfData.name(skill)
  end
  local recipes=d.of[skill].recipes
  for i=list.at,math.min(list.at+63,#recipes) do
    local r=recipes[i]
    add(list,r.spell,r.name,list.name,{kind="recipe",id=r.spell})
  end
  list.at=list.at+64
end
function steps.bosses(list)
  local instance=list.source and list.source.list[list.at]
  if not instance then return true end
  for _,boss in ipairs(NS.WikiDungeon.bossRows(instance.key)) do
    if boss.id then
      add(list,boss.id,boss.name,instance.name,{kind="dungeon",id=instance.key,variant="boss:"..boss.id})
    end
  end
  list.at=list.at+1
end
local function groups(res)
  local lists={}
  if res and (res.short or res.failed or res.building or res.menu or res.toks or res.folded=="") then return lists end
  for _,g in ipairs(extras) do
    local k=g.key
    if not res or not res.scope or scopes[res.scope]==k then
      local source
      if k=="recipes" then source=NS.WikiProfData and NS.WikiProfData.data()
      elseif k=="bosses" then source=NS.WikiDungeon and NS.WikiDungeon.instances()
      elseif k=="trainers" then source=NS.WikiClassData.part("Crafts")
      elseif k=="talents" then source=NS.WikiClassData.part("Compendium") end
      if not indexes[k] or indexes[k].source~=source then indexes[k]={key=k,source=source,at=1} end
      lists[#lists+1]=indexes[k]
    end
  end
  return lists
end
function S.pending(res)
  for _,list in ipairs(groups(res)) do if not list.ready then return true end end
  return false
end
function S.prepare(res)
  -- Reserve the rest of the shared 4 ms for the UI and query. Bound the
  -- amount even if a client's profiling clock is unavailable or coarse.
  local deadline,left=SV.clock()+2,12
  for _,list in ipairs(groups(res)) do
    while not list.ready do
      list.ready=steps[list.key](list)
      if list.ready then list.classes,list.ids=nil,nil end
      left=left-1
      if left<=0 or SV.clock()>=deadline then return true end
    end
  end
  return false
end
local function copy(t)
  local out={}
  for k,v in pairs(t or {}) do out[k]=v end
  return out
end
local cached,original,previous
function S.results(res,partial)
  if not res or res.groups or res.building or res.short or res.failed or not res.folded or not res.opts or not res.opts.redesign then return res end
  local lists=groups(res)
  -- During the first paint expose the base matches immediately. Never score
  -- a half-built group or cache a partial list as a completed search.
  for _,list in ipairs(lists) do
    if not list.ready then
      if partial then
        local base=copy(res)
        base.groups=NS.HubSuggest.GROUPS
        base.preparing=SV.total(res)==0
        return base
      end
      while S.prepare(res) do end
      break
    end
  end
  if original==res and #previous==#lists then
    local same=true
    for i,list in ipairs(lists) do if previous[i]~=list then same=false break end end
    if same then cached.miss=res.miss return cached end
  end
  local out=copy(res)
  out.found,out.listed,out.groups=copy(res.found),copy(res.listed),copy(NS.HubSuggest.GROUPS)
  local q=res.folded
  local words,id=SV.words(q),tonumber(q)
  if q~="" and not res.menu and not res.toks then
    -- Every text match contains the first token, including non-adjacent
    -- multiword matches. Avoid the protected scorer on obvious misses.
    local first=words[1] or q
    for _,list in ipairs(lists) do
      for _,r in ipairs(list) do
        local score
        if r.role then
          if not id and r.role:find(first,1,true) then
            local roleScore=SV.score(r.role,q,words)
            if roleScore and not SV.score(r.f,q,words) then score=roleScore+0.5 end
          end
        elseif id then
          if id==r.id or (r.group=="talents" and id==r.spell) then score=-1 end
        elseif r.f:find(first,1,true) then score=SV.score(r.f,q,words)
        elseif r.alias and r.alias:find(first,1,true) then score=SV.score(r.alias,q,words) end
        if score then
          local g=r.group
          local row=copy(r)
          row.page,row.score=r.action.kind,score
          if r.role then row.reason=r.detail end
          out[g]=out[g] or {}
          table.insert(out[g],row)
        end
      end
    end
    for _,g in ipairs(extras) do
      local rows=out[g.key]
      if rows then
        table.sort(rows,function(a,b)
          if a.score~=b.score then return a.score<b.score end
          if a.name~=b.name then return a.name<b.name end
          return a.id<b.id
        end)
        out.groups[#out.groups+1]=g
        out.found[g.key],out.listed[g.key]=#rows,#rows
        out.additional=true
      end
    end
  end
  original,previous,cached=res,lists,out
  return out
end
local function person(r,side)
  local PD=NS.WikiPlaceData
  local npc=PD and PD.rowFor(r.id)
  if npc then return not npc.critter and PD.standing(npc,side)=="foe" and "Monster" or "NPC" end
  local db=rawget(_G,"KoboldDB")
  npc=db and db.npc and db.npc(r.id,side)
  if not npc then return "Creature" end
  return npc.side and "NPC" or "Monster"
end
function S.destination(g,r,detail,side)
  if r.action then return r.action,r.detail end
  if g=="people" then
    local label=person(r,side)
    return {kind="creature",id=r.id},r.reason or r.title or label..(detail and detail~="" and "  "..detail or "")
  end
  if g=="zones" or g=="dungeons" or g=="bgs" then
    local kind,id=SV.zonePage(r.key)
    if kind then return {kind=kind,id=id},detail end
    return nil,detail
  end
  local kind=SV.WIKI_KIND[g] or SV.WIKI_KIND_WIDE[g]
  if kind then return {kind=kind,id=r.id,variant=g=="spells" and tostring(r.id) or nil},detail end
  return nil,detail
end
local function compare(a,b)
  if a.score~=b.score then return a.score<b.score end
  if a.order~=b.order then return a.order<b.order end
  return a.pos<b.pos
end
function S.icon(group,r,fallback)
  if group=="classes" then return NS.Skin.CLASS_FILE[r.id] or fallback end
  if group=="factions" then
    local rep=NS.CompendiumReputation
    if rep and rep.art and rep.art[r.name] then return "Interface\\Icons\\"..rep.art[r.name] end
  end
  if group=="talents" or group=="recipes" then
    local pic=NS.WikiPage.icon({spell=r.spell or r.id})
    if pic and pic.file then return pic.file end
  end
  return r.icon or fallback
end
-- Packed lists are shared. Count visible IDs without filtering those tables
-- in place or counting multiple prices/sources as separate items.
local function visibleCount(rows,key,role)
  local seen,n={},0
  for _,r in ipairs(rows or {}) do
    local id=r[key]
    if id and not seen[id] and (not role or role==r.role) and not NS.WikiData.hidden(key,id) then
      n=n+1
      seen[id]=true
    end
  end
  return n>0 and n or nil
end
local function preview(row,env,small)
  local a=row.action
  local lines={{label="Open "..row.cells[1],action=a}}
  local function add(label,value)
    if value and value~="" then lines[#lines+1]={label=label,value=tostring(value)} end
  end
  local encounter=a.kind=="dungeon" and a.variant and a.variant:match("^boss:(%d+)$")
  add("ID",encounter or a.id)
  if row.level then add("Level",row.level) end
  if row.cells[2]~="" and a.kind~="quest" then lines[#lines+1]={label=row.cells[2]} end
  if a.kind=="recipe" then
    local recipe=NS.WikiProfData.recipeOf(a.id)
    for _,mat in ipairs(recipe and recipe.mats or {}) do
      local it=NS.WikiProfData.item(mat.item)
      lines[#lines+1]={label=(mat.count or 1).." x "..(it and it.name or "Item "..mat.item),
        action={kind="item",id=mat.item},icon={item=mat.item}}
    end
  elseif a.kind=="creature" then
    -- Read only the selected NPC's measured facts. The full creature page
    -- also starts reverse lookups which are expensive during arrow navigation.
    local kind=NS.WikiData.cp("kind",a.id)
    add("Type",kind and kind.type)
    add("Family",kind and kind.family)
    local hp
    for _,c in ipairs(NS.WikiData.cp("combat",a.id) or {}) do
      for _,v in ipairs(type(c.health)=="table" and c.health or {}) do
        if not hp or v>hp then hp=v end
      end
    end
    add("Highest HP seen",hp)
    local cp=NS.WikiData.cp
    add("Drops",visibleCount(cp("dropsBy","kill",a.id),"item"))
    add("Sells",visibleCount(cp("sellsBy",a.id),"item"))
    local lessons=NS.WikiClassData.teaches(a.id)
    if #lessons>0 then add("Teaches",#lessons) end
    add("Quests",visibleCount(cp("questsOf","npc",a.id),"quest","starts"))
    local spot=SV.placeOf(a.id,env)
    if spot.zone then
      local kind,id=SV.zonePage(spot.zoneKey)
      lines[#lines+1]={label=spot.zone,action=kind and {kind=kind,id=id} or nil}
      if spot.x and spot.y then add("Location",string.format("%.1f, %.1f",spot.x,spot.y)) end
    end
  elseif a.kind=="item" then
    local head=NS.WikiItem.head(a.id)
    if head then
      add("Quality",NS.WikiItem.QUALITY[head.quality])
      add("Item level",head.itemLevel)
    end
    local numbers=NS.WikiData.cp("itemNumbers",a.id)
    if numbers then
      add("Armor",numbers.armor)
      add("DPS",numbers.dps and string.format("%.1f",numbers.dps))
    end
    local data=NS.CompendiumItemsData
    local fixed=data and data.fixed[a.id]
    if fixed then
      for _,stat in ipairs(NS.CompendiumItems.stats) do add(stat[2],fixed[stat[1]]) end
    end
    if data and data.rolls[a.id] then add("Variable stats","By suffix") end
    local sources,n=SV.itemSources(a.id,env,4)
    if #sources>0 then add("Sources",#sources+(n or 0)) end
    for _,name in ipairs(sources) do lines[#lines+1]={label=name} end
  elseif a.kind=="quest" then
    local q=SV.questRow(a.id,env,true)
    if q.zone then
      local kind,id
      if q.zoneKey then kind,id=SV.zonePage(q.zoneKey) end
      lines[#lines+1]={label="Zone",value=q.zone,action=kind and {kind=kind,id=id} or nil}
    end
    add("Side",q.otherSide)
    -- Only the selected row asks for objectives and rewards. Reuse the
    -- quest reader so hidden objectives, item choices and faction rules agree.
    local Q=NS.WikiQuest
    if Q and Q.npcRow and Q.npcDetails then
      local record=Q.npcRow(a.id,env)
      for _,l in ipairs(Q.npcDetails(record,env)) do
        if l.label~="" and l.label~="Level" and (l.label~="Coin" or record.money~=0) then
          local item=l.link and l.link.kind=="item" and l.link.id
          local label,value=l.label,l.value
          if small and value then label,value=label.." · "..value,nil end
          lines[#lines+1]={label=label,value=value,action=l.link,item=item,icon=item and {item=item},
            tip={l.label,tostring(l.value or "")}}
        end
      end
    end
  elseif a.kind=="dungeon" and NS.WikiDungeon then
    local D=NS.WikiDungeon
    local bosses=D.bossRows(a.id)
    if encounter then
      for _,b in ipairs(bosses) do
        if tostring(b.id)==encounter then
          -- Use explicit encounter ties only. Name matching scans the world.
          local npc=NS.WikiMap.tiedNpc(b.ids or b.id)
          local drops=npc and NS.WikiData.cp("dropsBy","kill",npc)
          local _,chest=D.bossChestDrops(b)
          local kind=npc and NS.WikiData.cp("kind",npc)
          add("Level",b.level or kind and NS.Wiki.levels(kind.lv_lo,kind.lv_hi))
          add("Drops",visibleCount(D.withChest(drops,chest),"item"))
          local casts=npc and D.castsOf(npc)
          if casts and #casts>0 then add("Spells",#casts) end
          break
        end
      end
    else
      local rec=D.instances().byKey[a.id]
      if rec then
        local _,players=D.lockout(rec.map,rec.kind)
        add("Players",players)
      end
    end
    if #bosses>0 then lines[#lines+1]={label="Bosses",value=#bosses} end
    for _,b in ipairs(bosses) do
      if b.id and b.name then
        local variant="boss:"..b.id
        lines[#lines+1]={label=b.name,value=b.level,selected=a.variant==variant,
          action={kind="dungeon",id=a.id,variant=variant}}
      end
    end
  elseif a.kind=="place" and NS.WikiPlaceData and tonumber(a.id) then
    local P=NS.WikiPlaceData
    local map=tonumber(a.id)
    local towns=P.towns(map)
    if #towns>0 then lines[#lines+1]={label="Places",value=#towns} end
    for _,town in ipairs(towns) do
      lines[#lines+1]={label=town.name,action={kind="place",id=map,variant=town.name}}
    end
    for _,door in ipairs(P.doors(map) or {}) do
      local kind,id=SV.zonePage(door.key)
      lines[#lines+1]={label=door.name,value=door.kind,action=kind and {kind=kind,id=id} or nil}
    end
  elseif a.kind=="spell" or a.kind=="talent" then
    local id=a.kind=="spell" and a.id or row.spell
    local facts=id and NS.Wiki.spellFacts(id)
    add("Max rank",row.maxRank)
    if a.kind=="spell" then
      local _,member=NS.WikiClassData.ability(id)
      if member and not row.level then add("From level",member.level) end
      local f=facts or {}
      add("Cast",NS.WikiClass.cast(f) or member and NS.WikiClass.cast({castMs=member.cast_ms}))
      add("Cost",NS.WikiClass.cost(f))
      add("Range",NS.WikiClass.range(f))
    end
    if facts and facts.text and facts.text~="" and not facts.text:find("$",1,true) then
      lines[#lines+1]={label=facts.text,tip={facts.text},spell=id}
    end
  end
  return {title=row.label,icon=row.icon,key=row.key,lines=lines,cast=a.kind=="spell"}
end
-- The window and the page filter both drive the same pooled list. The
-- caller only forwards keys from its focused field, never from the game.
function S.key(key,text,box)
  local task=S.task()
  if not task or not task.res or text~=task.q then return end
  local p=NS.WikiView.built.redesign
  local model=p.model
  if not model or model.navigationState~=task.state then return end
  local rows=model.rows
  local at=p.cursor or p.view.first
  if not rows[at] then return end
  if key=="ENTER" then
    if not p.cursor or not (task.keyboard or rows[at].selected) then return end
    box:ClearFocus()
    NS.Redesign.activate(rows[at].action)
    return true
  end
  if key=="UP" then at=at-1
  elseif key=="DOWN" then at=at+(p.cursor and 1 or 0)
  elseif key=="HOME" then at=1
  elseif key=="END" then at=#rows
  elseif key=="PAGEUP" then at=at-p.view.visible
  elseif key=="PAGEDOWN" then at=at+p.view.visible
  else return end
  at=math.max(1,math.min(at,#rows))
  local step=(key=="UP" or key=="END" or key=="PAGEUP") and -1 or 1
  while rows[at] and not rows[at].action do at=at+step end
  if not rows[at] then return end
  task.keyboard=true
  p:Remember(at)
  p:ScrollTo(math.max(at-p.view.visible,math.min(at-1,p.view.first-1))*p.rowHeight,true)
  if model.onCursor then model.onCursor(rows[at]) end
  return true
end

function S.filter(filters,text)
  local state,scope=S.current()
  if not state then return end
  if text and text~=state.query then
    return S.open(text,scope,{fromMap=state.fromMap,includeSide=state.includeSide,filters=filters})
  end
  if filters and not state.filters then state.beforeFilter=state.scroll end
  state.scroll=not filters and state.beforeFilter or 0
  state.filters,state.pick,state.shellCursor,state.group=filters,nil,nil,nil
  NS.HubBar.showQuery(state.query,scope,state)
  active=nil
  NS.Redesign.refresh()
  return true
end

-- Keep menu filters independent of quoted tokens. Removing one token never
-- serializes the other tokens, so player-entered names keep their spelling.
local function filterTabs(model,res,state)
  local filters=state.filters or {}
  local function menu(key,title)
    local index=#model.tabs+1
    model.tabs[index]={label=filters[key] or title,active=filters[key]~=nil,action=function()
      local options={}
      if key=="typed" then
        local q=res.phrase or res.text
        for _,tok in ipairs(res.toks) do
          local label,words=NS.SearchKeys.chipText(tok)
          local cleaned=NS.State.trim(NS.State.trim(q:sub(1,tok.first-1)).." "..NS.State.trim(q:sub(tok.last+1)))
          options[#options+1]={text="Remove "..label.." "..words,pick=function() return S.filter(state.filters,cleaned) end}
        end
      else
        local function choice(value)
          options[#options+1]={text=value or title,cur=value==filters[key],pick=function()
            local nextFilters=copy(filters)
            nextFilters[key]=value
            return S.filter((nextFilters.zone or nextFilters.level) and nextFilters or nil)
          end}
        end
        choice()
        local values=key=="zone" and NS.SearchKeys.values("zone")
          or {"1-10","11-20","16-20","21-30","31-40","41-50","51-60","61-70"}
        for _,v in ipairs(values) do choice(v) end
      end
      local anchor=NS.WikiView.built.redesign.tabs[index].button
      return NS.HubBar.menuOpen({menu="filters",text=title,options=options,anchor=anchor})
    end}
  end
  menu("zone","All zones")
  menu("level","Any level")
  if res.toks then menu("typed","Typed filters ("..#res.toks..")") end
  if state.filters then model.tabs[#model.tabs+1]={label="Clear filters",action=function() S.filter(nil) end} end
end

function S.model(res,env,ctx)
  local state=ctx.state
  local model={title="Search",icon="Interface\\Icons\\INV_Misc_Spyglass_03",rows={},tabs={},
    rowHeight=ctx.small and 22 or 25,detailWidth=.34,
    columns={{label="Name",width=4.45},{label="Kind",width=1.6},{label="Details",width=3.4},{label="Lvl",width=1}},
    filter={value=state.query or "",placeholder="Name or ID",change=function(text)
      state.query,state.group,state.scroll,state.limit=text,nil,0,nil
      state.pick,state.shellCursor,state.sort,state.reverse=nil,nil,nil,nil
      if S.current()==state then NS.HubBar.showQuery(text,ctx.id,state) end
      ctx.refresh()
    end}}
  if not res then model.empty="Searching..." return model end
  if res.failed then model.empty="Search data unavailable." return model end
  if res.short then
    model.empty="Type at least two letters or an ID."
    if state.query=="" and #recent>0 then
      model.columns={{label="Recent searches",width=3},{label="Scope",width=1}}
      for _,l in ipairs(S.recentLines()) do
        if l.query then
          model.rows[#model.rows+1]={label=l.query,icon=l.icon,cells={l.detail},action=function() S.open(l.query,l.recentScope) end}
        end
      end
      model.tabs={{label="Clear recent",action=function() S.clearRecent() ctx.refresh() end}}
    end
    return model
  end
  model.cursorKey="search/"..(state.query or "").."/"..(state.group or "")
  model.title=res.text or state.query or "Search"
  local function pick(row)
    if row.key and row.key~=state.pick then
      state.pick=row.key
      ctx.refresh()
    end
  end
  model.onCursor=pick
  for i,c in ipairs(model.columns) do
    c.active=state.sort==i
    c.desc=c.active and state.reverse
    c.action=function()
      if state.sort~=i then state.sort,state.reverse=i,false
      elseif not state.reverse then state.reverse=true
      else state.sort,state.reverse=nil,nil end
      state.scroll,state.shellCursor,state.pick=0,nil,nil
      ctx.refresh()
    end
  end
  local total=0
  local function tab(label,key,count)
    model.tabs[#model.tabs+1]={label=label,count=count,active=state.group==key,action=function()
      state.group,state.scroll,state.limit=key,0,nil
      state.pick,state.shellCursor=nil,nil
      ctx.refresh()
    end}
  end
  local countAll,kinds=0,0
  for _,g in ipairs(res.groups or {}) do
    local n=res.listed[g.key] or 0
    if n>0 then countAll,kinds=countAll+n,kinds+1 end
  end
  tab("All",nil,countAll)
  if countAll==0 then
    model.columns={{label="Suggestions",width=4},{label="Matches",width=1}}
    for _,line in ipairs(SV.missLines(res,env)) do
      local row={label=line.text,cells={line.right or ""}}
      if line.kind=="miss" then model.subtitle=line.text
      else
        if line.kind=="alt" or line.action=="typed.clear" then
          row.action=function() return S.open(line.query,ctx.id,state) end
        elseif line.action=="filters.clear" then
          row.action=function()
            if ctx.id then return S.open(state.query,nil,{fromMap=state.fromMap}) end
            return S.filter(nil)
          end
        elseif line.action=="list.notInGame" then row.action=function() NS.Settings.open(line.action) end
        elseif line.action=="side" then row.action=function()
          state.includeSide=not state.includeSide or nil
          return S.filter(state.filters)
        end end
        model.rows[#model.rows+1]=row
      end
    end
    filterTabs(model,res,state)
    return model
  end
  if (res.listed.quests or 0)>0 and not NS.SearchKeys.hasKey(model.title) and not tonumber(model.title) then
    model.tabs[#model.tabs+1]={label="All quests",action=function() return S.open(model.title,"Quest") end}
  end
  local limit=state.limit or 100
  for order,g in ipairs(res.groups or {}) do
    local k=g.key
    local count=res.listed[k] or 0
    if count>0 then
      tab(({people="Creatures",dungeons="Instances",bgs="PvP"})[k] or g.title,k,count)
      if not state.group or state.group==k then
        total=total+count
        for i=1,math.min(limit,count) do
          local r=SV.rowAt(res,k,i)
          if r then
            local name,detail,what,level=r.name,r.detail,r.page or SV.WIKI_KIND[k] or r.kind,r.req or r.lo
            if k=="quests" then
              local q=SV.questRow(r.id,env,res.includeSide)
              name,detail,level=q.name,q.zone,q.level
            elseif k=="people" then what,detail=person(r,env.side),r.title
            elseif k=="trainers" then what="NPC"
            elseif k=="items" then detail=NS.SearchKeys.SLOT[r.slot] or NS.SearchKeys.kindName(3,r.id,r.rk) or "Item"
            elseif k=="bosses" then what="Boss"
            elseif k=="boards" then what="Board"
            elseif k=="dungeons" or k=="zones" or k=="bgs" then
              local zone=SV.zoneRow(r,env)
              what,level=zone.word,zone.lo
            end
            local a=k=="people" and {kind="creature",id=r.id} or S.destination(k,r)
            local id=r.id or r.key
            if name and a then
              local row={label=name,icon=S.icon(k,r,g.icon),action=a,score=r.score or 4,order=order,pos=i,
                key=k.."/"..id.."/"..(a.variant or ""),level=tonumber(level),maxRank=r.maxRank,
                item=k=="items" and id or nil,spell=k=="spells" and id or r.spell,
                cells={what and what:gsub("^%l",string.upper) or g.title,tostring(detail or ""),level and tostring(level) or ""}}
              row.tip={name.."  #"..id,row.cells[1].."  "..row.cells[2],"Right-click to preview"}
              row.preview=function() pick(row) end
              model.rows[#model.rows+1]=row
            end
          end
        end
      end
    end
  end
  table.sort(model.rows,function(a,b)
    local i=state.sort
    if i then
      local function value(row)
        if i==4 then return row.level end
        return string.lower(i==1 and row.label or row.cells[i-1])
      end
      local x,y=value(a),value(b)
      if (x==nil or x=="")~=(y==nil or y=="") then return x~=nil and x~="" end
      if x~=y then return state.reverse and x>y or not state.reverse and x<y end
    end
    return compare(a,b)
  end)
  for i=#model.rows,limit+1,-1 do model.rows[i]=nil end
  if total>limit then model.rows[#model.rows+1]={label="Show more results",action=function() state.limit=limit+100 ctx.refresh() end} end
  -- Opening a result remembers its key in the shell before navigation.
  -- A left-click skips the preview callback, so restore that key first.
  local target=state.shellCursor and state.shellQuery==model.cursorKey and state.shellTarget or state.pick
  local selected=model.rows[1]
  for _,r in ipairs(model.rows) do if r.key and r.key==target then selected=r break end end
  if selected and selected.key then
    state.pick=selected.key
    selected.selected=true
    model.detail=preview(selected,env,ctx.small)
  end
  model.subtitle=total..(total==1 and " result" or " results").." · "..kinds..(kinds==1 and " kind" or " kinds")..
    (total>0 and " · Right-click to preview" or "")
  model.empty="No matches. Try another name or ID."
  filterTabs(model,res,state)
  return model
end
local function begin(ctx,q)
  local env=NS.env and NS.env() or {}
  local task={state=ctx.state,q=q,env=env,visibility=SV.suggestKey(env)}
  active=task
  local function slice()
    if not SV.ready(env.side) then SV.step(env.side)
    else
      task.job=task.job or SV.start(q,env,S.options(ctx.id,ctx.state))
      if task.job.res.building then task.job=nil
      elseif task.job.done or task.job:step() then
        local raw=task.job.res
        if S.prepare(raw) then return end
        if not raw.short and not S.results(raw).additional and SV.fixWanted(raw) then
          task.fix=task.fix or SV.fixStart(raw,env,"compendium")
          if not task.fix:step() then return end
        end
        return S.results(task.job.res)
      end
    end
  end
  local function step()
    if task~=active then return end
    if NS.Wiki.visit()~=task.visit or not NS.WikiView.shown() then active=nil return end
    local ok,res=pcall(slice)
    if not ok then
      if NS.caught then NS.caught("Compendium search",res) end
      res={failed=true}
    end
    if res then
      task.res,task.job=res,nil
      ctx.refresh()
      return
    end
    NS.after(0,step)
  end
  task.visit=NS.Wiki.visit()
  NS.after(0,step)
end
NS.Redesign.register("Search",function(ctx)
  local state=ctx.state
  local q=state.query or ctx.variant or ""
  if not state.query then
    if starting then
      state.fromMap,state.includeSide,state.filters=starting.fromMap,starting.includeSide,starting.filters
      state.drill=starting.drill
    end
    NS.HubBar.showQuery(q,ctx.id,state)
  end
  state.query=q
  if q=="" then active=nil return S.model({short=true},{},ctx) end
  if not active or active.state~=state or active.q~=q then begin(ctx,q) end
  return S.model(active.res,active.env,ctx)
end)

-- The dropdown and the full page have separate search jobs. Retire a
-- loaded result when the log or visibility settings change under it.
function S.refreshVisibility()
  if not active or not S.task() or not NS.WikiView.shown() then return end
  if active.visibility~=SV.suggestKey(NS.env()) then
    active=nil
    NS.Redesign.refresh()
  end
end
