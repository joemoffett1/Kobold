-- The directory reads the same live standings and reward index as WikiFaction.
local NS=KoboldsCandleNS
local ItemActions=NS.CompendiumItemActions
local Rep={}
NS.CompendiumReputation=Rep
local jobs={}
for _,id in ipairs({46,289,569,570,571,83,86,549,550,551}) do jobs[id]=true end
function Rep.allowed(id) return id~=nil and not jobs[tonumber(id)] end
local icons="Interface\\Icons\\"
Rep.art={
-- Faction emblems and associated items
    ['Stormpike Guard']='inv_jewelry_stormpiketrinket_05', -- item 17904
    ['Syndicate']='inv_jewelry_talisman_05', -- item 5113
    ['Ravenholdt']='inv_jewelry_talisman_01', -- item 17125
    ['Silverwing Sentinels']='inv_jewelry_talisman_10', -- item 19213
    ['Warsong Outriders']='inv_misc_rune_07', -- item 19322
    ['High Order']='inv_jewelry_necklace_32', -- item 281286
    ['Windshapers']='inv_jewelry_necklace_31', -- item 281287
    ['Darkspear Raiders']='inv_tabard_darkspearc60', -- item 276502
    ['Darkspear Trolls']='inv_misc_rune_06', -- item 272059
    ['Alliance Forces']='inv_bannerpvp_02', -- item 18606
    ['Horde Forces']='inv_bannerpvp_01', -- item 18607
    ['Frostwolf Clan']='inv_tabard_a_01frostwolfclan',
    ['Undercity']='inv_misc_tabard_forsaken',
    ['Timbermaw Hold']='achievement_reputation_timbermaw',
    ['Azeroth Commerce Authority']='inv_tabard_merchantalliancec60',
    ['Durotar Supply and Logistics']='inv_tabard_merchanthordec60',
    ['Guardians of Hyjal']='inv_misc_tabard_guardiansofhyjal',
    ['Theramore Expeditionary Force']='inv_tabard_theramorec60',
    ['Argent Dawn']='inv_misc_token_argentdawn',
    ['Darkmoon Faire']='inv_misc_token_darkmoon_01',
    ['Steamwheedle Cartel']='inv_111_goblincasinochips_steamwheedle',
    ['Alliance']='pvpcurrency-honor-alliance',
    ['Horde']='pvpcurrency-honor-horde',

  -- Local landmarks
    ['Ironforge']='achievement_zone_ironforge',
    ['Darnassus']='achievement_zone_darnassus',
    ['Orgrimmar']='spell_arcane_portalorgrimmar',
    ['Stormwind']='spell_arcane_portalstormwind',
    ['Thunder Bluff']='spell_arcane_portalthunderbluff',
    ['Kirin Tor']='spell_arcane_portaldalaran',
    ['Booty Bay']='achievement_zone_stranglethorn_01',
    ['Caer Darrow']='achievement_zone_westernplaguelands_01',
    ['Everlook']='achievement_zone_winterspring',
    ['Gadgetzan']='achievement_zone_tanaris_01',
    ['Ratchet']='achievement_zone_barrens_01',
    ['Magram Clan Centaur']='achievement_zone_desolace',
    ['Shatterspear Trolls']='achievement_zone_darkshore_01',
    ['Wildhammer Clan']='achievement_zone_hinterlands_01',
    ['The League of Arathor']='achievement_zone_arathihighlands_01',
    ["Shen'dralar"]='achievement_zone_feralas',
    ['Cenarion Scouts']='achievement_zone_silithus_01',

  -- Thematic substitutes
    ['Legacy Track']='inv_tabard_legacyc60_b_01',
    ['Gnomeregan Exiles']='inv_misc_tournaments_symbol_gnome',
    ['Thorium Brotherhood']='inv_ingot_thorium',
    ['Bloodsail Buccaneers']='inv_misc_spyglass_01',
    ['Gelkis Clan Centaur']='inv_misc_head_centaur_01',
    ['Zandalar Tribe']='inv_zulgurubtrinket',
    ['The Defilers']='achievement_bg_takexflags_ab',
    ['Wintersaber Trainers']='ability_mount_whitetiger',
    ['Cenarion Circle']='achievement_reputation_guardiansofcenarius',
    ['Ravasaur Trainers']='ability_mount_raptor',
    ['Battleground Neutral']='achievement_bg_defendxtowers_av',
    ['Hydraxian Waterlords']='inv_elemental_primal_water',
    ["Moro'gai"]='ability_warrior_warcry',
    ['Brood of Nozdormu']='inv_misc_head_dragon_bronze',
    ['Emerald Wardens']='inv_misc_head_dragon_green',
    ['Barkskin Burrow']='ability_druid_forceofnature',
    ['Nightclaw Druids']='ability_druid_catformattack',
    ["Bolder'ok Clan"]='ability_hunter_pet_wolf',
    ['Earthen Ring']='spell_nature_earthelemental_totem',
    ['PvP Rank Points']='achievement_bg_killingblow_30',
    ['Neutral Both But Alliance Can Attack']='inv_banner_01',
    ['The Watchers']='inv_glaive_1h_warfrontsnightelf_d_01',
    ['Brotherhood of the Horse']='ability_mount_ridinghorse',
    ['Powderfuse']='inv_misc_bomb_02'
}

local function icon(name)
  return icons..(Rep.art[name] or "INV_Misc_Book_09")
end
local function num(n)
  return n and (NS.Wiki and NS.Wiki.num(n) or tostring(n)) or "—"
end
local function count(n,noun)
  return num(n).." "..noun..(n==1 and "" or "s")
end
local function location(spot)
  if type(spot)=="string" then return spot end
  if type(spot)~="table" then return "—" end
  local zone=spot.zone or ""
  if tonumber(spot.x) and tonumber(spot.y) then
    return (zone~="" and (zone.."   ") or "")..string.format("%.2f, %.2f",spot.x,spot.y)
  end
  return zone~="" and zone or "—"
end
local function standing(p)
  return p and (p.standing.."   "..num(p.within).." / "..num(p.cap)) or "Unknown"
end
local trade={[2587]="H",[2586]="A"}
local function tradeLink(id)
  return trade[id] and {label="Merchant's Favor",action={kind="writs",variant=trade[id]}}
end
local function nextStanding(F,p)
  if not p or not p.value then return end
  -- The game supplies cumulative standing, including negative amounts. Walk
  -- the reference boundaries in ascending order, stopping at Exalted.
  for i=#(F.EDGE or {}),1,-1 do
    local edge=F.EDGE[i]
    if p.value<edge[2] and i<#F.EDGE then return num(edge[2]-p.value).." to "..edge[1] end
  end
end
-- The shared index is in level order. Keep the record, track and preview
-- in the same quality-first order without rearranging the legacy page.
local ordered=setmetatable({},{__mode="k"})
local function rewardsOf(data)
  if not data or not data.items then return {} end
  if ordered[data] then return ordered[data] end
  local rows={}
  for i,r in ipairs(data.items) do rows[i]=r end
  table.sort(rows,function(a,b)
    if a.standing~=b.standing then return (a.standing or 8)<(b.standing or 8) end
    if a.quality~=b.quality then return (a.quality or -1)>(b.quality or -1) end
    if a.name~=b.name then return a.name<b.name end
    if a.level~=b.level then return (a.level or -1)<(b.level or -1) end
    return a.item<b.item
  end)
  ordered[data]=rows
  return rows
end

-- Each body has one pool of visible cards. No UI objects live in navigation history.
local pools={}
local Skin=NS.Skin
local call=Skin and Skin.call
local gold={1,.86,.61}
local dim={.72,.65,.54}
local function place(o,parent,x,y,w,h)
  call(o,"ClearAllPoints")
  call(o,"SetPoint","TOPLEFT",parent,"TOPLEFT",x,-y)
  call(o,"SetSize",w,h)
  call(o,"Show")
end
local colors={{.89,.22,.18},{.93,.33,.22},{.98,.55,.19},{.96,.81,.24},
  {.27,.79,.38},{.23,.83,.54},{.27,.81,.67},{.35,.86,.91}}
local function itemInfo(id)
  return id and KoboldDB and KoboldDB.item and KoboldDB.item(id) or {}
end
local function rewardIcon(id)
  return itemInfo(id).icon or {item=id}
end
local function card(host)
  local ok,b=pcall(CreateFrame,"Button",nil,host)
  if not ok or not b then return end
  local c={b=b,name=Skin.text(b,"chip",{1,.92,.76}),info=Skin.text(b,"chip"),stats=Skin.text(b,"small",dim),
    points=Skin.text(b,"small"),goods=Skin.text(b,"small",dim),
    rim=Skin.rect(b,{.38,.30,.18},"BORDER"),rail=Skin.rect(b,{.32,.25,.17},"BACKGROUND",1),
    icon=Skin.rect(b,{1,1,1},"ARTWORK"),side=Skin.rect(b,{1,1,1},"ARTWORK"),track=Skin.rect(b,{.05,.04,.03},"BACKGROUND",2),
    fill=Skin.rect(b,dim,"ARTWORK")}
  c.bg=Skin.rect(b,{.14,.11,.09})
  call(c.bg,"SetAllPoints",b)
  call(c.goods,"SetJustifyH","RIGHT")
  call(c.points,"SetJustifyH","RIGHT")
  c.edge=Skin.edge(b,Skin.C.line)
  call(Skin.rect(b,gold,"HIGHLIGHT",0,.12),"SetAllPoints",b)
  call(b,"SetScript","OnEnter",function() Skin.tipShow(b,{c.row.label,c.row.info,c.row.stats,c.preview and "Click to preview. Click the faction name to open." or "Open faction"}) end)
  call(b,"SetScript","OnLeave",Skin.tipHide)
  call(b,"RegisterForClicks","LeftButtonUp","RightButtonUp")
  local title=CreateFrame("Button",nil,b)
  c.title=title
  call(title,"RegisterForClicks","LeftButtonUp","RightButtonUp")
  call(title,"SetScript","OnClick",function(_,mouse)
    Skin.tipHide()
    if mouse=="RightButton" and c.preview then c.preview(c.row.id) else c.activate(c.row.action) end
  end)
  call(title,"SetScript","OnEnter",function() Skin.tipShow(title,{c.row.label,"Open faction"}) end)
  call(title,"SetScript","OnLeave",Skin.tipHide)
  call(Skin.rect(title,gold,"HIGHLIGHT",0,.13),"SetAllPoints",title)
  call(b,"SetScript","OnClick",function()
    Skin.tipHide()
    if c.preview then c.preview(c.row.id) else c.activate(c.row.action) end
  end)
  return c
end
-- Both trade factions offer a direct route from the card as well as their
-- faction record. The button follows the card as the grid recycles rows.
local function tradeButton(c,pad,y,usable,r)
  if not r.trade then
    if c.trade then call(c.trade,"Hide") end
    return
  end
  if not c.trade then
    local b=CreateFrame("Button",nil,c.b)
    c.trade=b
    local pic=Skin.rect(b,{1,1,1},"ARTWORK")
    call(pic,"SetTexture",236994)
    call(pic,"SetTexCoord",.06,.94,.06,.94)
    place(pic,b,2,1,16,16)
    local title=Skin.text(b,"chip",{.44,.74,1})
    call(title,"SetText",r.trade.label.."  ›")
    place(title,b,22,0,108,18)
    call(Skin.rect(b,gold,"HIGHLIGHT",0,.13),"SetAllPoints",b)
    call(b,"SetScript","OnEnter",function()
      if c.row and c.row.trade then Skin.tipShow(b,{c.row.trade.label,c.row.label,"Crates, writs and delivery quests"}) end
    end)
    call(b,"SetScript","OnLeave",Skin.tipHide)
    call(b,"SetScript","OnClick",function()
      Skin.tipHide()
      if c.row and c.row.trade then c.activate(c.row.trade.action) end
    end)
  end
  place(c.trade,c.b,pad+usable-130,y-1,130,18)
end

local function grid(ctx,model,host,w,h)
  local rows=model.rows
  local cols=math.max(1,math.min(4,math.floor(w/202)))
  local gap=ctx.small and 6 or 8
  local pitch=ctx.small and 85 or 99
  local height=math.max(1,math.floor((h+gap)/pitch))
  local pad=ctx.small and 8 or 11
  local topPad=ctx.small and 5 or 9
  local values=topPad+(ctx.small and 24 or 27)
  local bar=values+(ctx.small and 18 or 20)
  local stats=bar+(ctx.small and 10 or 13)
  local width=math.floor((w-8)/cols)
  local pages=math.ceil(#rows/cols)
  local limit=math.max(0,pages-height)
  local pool=pools[host]
  if not pool then
    pool={}
    pools[host]=pool
    pool.grip=NS.CompendiumShell.scrollThumb(host,function() return pool.top end,function(start,dy)
      if pool.drag then pool.drag(start,dy) end
    end)
    call(host,"EnableMouseWheel",true)
    call(host,"SetScript","OnHide",function()
      pool.drag=nil
      call(host,"SetScript","OnMouseWheel",nil)
      Skin.tipHide()
    end)
  end
  local cursor
  for i,row in ipairs(rows) do
    if row.id==ctx.state.focusId then cursor=i break end
  end
  local function paint(offset)
    local top=math.max(0,math.min(offset,limit))
    pool.top=top
    ctx.state.scroll,ctx.state.repTop=top*pitch,top
    local first=top*cols+1
    local last=math.min(#rows,(top+height)*cols)
    if not cursor or cursor<first or cursor>last then cursor=first end
    ctx.state.focusId=rows[cursor].id
    if limit>0 then
      local grip=math.floor(h*height/pages)
      place(pool.grip,host,w-7,math.floor((h-grip)*top/limit),7,grip)
    else call(pool.grip,"Hide") end
    local n=math.min(#rows-top*cols,cols*height)
    for i=1,n do
      local r=rows[top*cols+i]
      local c=pool[i] or card(host)
      if not c then return end
      pool[i],c.row,c.activate,c.preview=c,r,ctx.activate,model.selectFaction
      local focused=r.id==ctx.state.focusId
      Skin.fill(c.bg,focused and {.24,.18,.11} or {.097,.082,.068})
      Skin.edgeColour(c.edge,focused and {.97,.73,.29} or {.24,.19,.14})
      local usable=width-gap-pad*2
      place(c.b,host,(i-1)%cols*width,math.floor((i-1)/cols)*pitch,width-gap,pitch-gap)
      place(c.rim,c.b,pad,topPad,22,22)
      place(c.icon,c.b,pad+1,topPad+1,20,20)
      call(c.icon,"SetTexture",r.icon)
      call(c.icon,"SetTexCoord",.07,.93,.07,.93)
      local room=usable-29
      if r.side=="H" or r.side=="A" then
        room=room-20
        place(c.side,c.b,pad+usable-16,topPad+3,16,16)
        call(c.side,"SetTexture",icon(r.side=="H" and "Horde" or "Alliance"))
      else call(c.side,"Hide") end
      place(c.name,c.b,pad+29,topPad,room,22)
      place(c.title,c.b,pad,topPad,room+29,22)
      call(c.name,"SetText",r.label)
      local short=r.label
      while #short>1 and Skin.textWidth(c.name,"chip")>room-1 do
        short=short:gsub("[\1-\127\194-\244][\128-\191]*$","")
        call(c.name,"SetText",short.."…")
      end
      place(c.info,c.b,pad,values,80,16)
      place(c.points,c.b,pad+80,values,usable-80,16)
      call(c.info,"SetText",r.standing)
      call(c.points,"SetText",r.points)
      place(c.rail,c.b,pad-1,bar-1,usable+2,10)
      place(c.track,c.b,pad,bar,usable,8)
      local colour=colors[r.rank+1] or dim
      Skin.ink(c.info,colour)
      if r.progress and r.progress>0 then
        Skin.fill(c.fill,colour)
        place(c.fill,c.b,pad,bar,math.max(1,math.floor(usable*math.min(1,r.progress))),8)
      else call(c.fill,"Hide") end
      place(c.stats,c.b,pad,stats,r.trade and usable-130 or usable/2,16)
      call(c.stats,"SetText",count(r.quests,"quest"))
      if r.trade then call(c.goods,"Hide")
      else
        place(c.goods,c.b,pad+usable/2,stats,usable/2,16)
        call(c.goods,"SetText",count(r.rewards,"reward"))
      end
      tradeButton(c,pad,stats,usable,r)
    end
    for i=n+1,#pool do
      call(pool[i].b,"Hide")
      pool[i].row,pool[i].activate,pool[i].preview=nil,nil,nil
    end
  end
  local function move(to)
    local old=cursor
    paint(to)
    if old~=cursor and model.selectFaction then model.selectFaction(rows[cursor].id) end
  end
  pool.drag=function(start,dy)
    local span=h-math.floor(h*height/pages)
    if span>0 then move(math.floor(start+dy*limit/span+.5)) end
  end
  call(host,"SetScript","OnMouseWheel",function(_,delta) move(pool.top-delta) end)
  model.onKey=function(key)
    if key=="ENTER" then return ctx.activate(rows[cursor].action) end
    local step=({UP=-cols,DOWN=cols,LEFT=-1,RIGHT=1,PAGEUP=-cols*height,PAGEDOWN=cols*height,
      HOME=-#rows,END=#rows})[key]
    if not step then return end
    cursor=math.max(1,math.min(#rows,cursor+step))
    local line=math.floor((cursor-1)/cols)
    paint(math.max(line-height+1,math.min(line,math.floor(ctx.state.scroll/pitch))))
    if model.selectFaction then model.selectFaction(rows[cursor].id) end
  end
  model.filter.navigate=model.onKey
  local top=ctx.state.repTop or math.floor((ctx.state.scroll or 0)/pitch)
  if cursor then
    local line=math.floor((cursor-1)/cols)
    top=math.max(line-height+1,math.min(line,top))
  end
  paint(top)
end

local function previewFaction(row,F,visibility)
  local lines={{label=row.standing,value=row.points~="" and row.points or nil}}
  if row.nextStanding then lines[#lines+1]={label=row.nextStanding} end
  if trade[row.id] then lines[#lines+1]=tradeLink(row.id) end
  local f=F.faction(row.id)
  if f and f.description and f.description~="" then
    -- The shared preview uses single-line rows in a 350 px column.
    local line=""
    local function flush()
      if line~="" then lines[#lines+1]={label=line,tip={row.label,f.description}} end
      line=""
    end
    for word in f.description:gmatch("%S+") do
      if #line+#word>44 then flush() end
      line=line=="" and word or line.." "..word
    end
    flush()
  end
  local d=F.details(row.id,visibility)
  local earns={}
  for _,q in ipairs(d.quests or {}) do
    if (q.amount or 0)>0 then earns[#earns+1]=q end
  end
  table.sort(earns,function(a,b)
    if a.amount==b.amount then return a.quest<b.quest end
    return a.amount>b.amount
  end)
  lines[#lines+1]={label="Earn reputation",value=num(#earns)}
  if #earns==0 then lines[#lines+1]={label="No gains recorded."} end
  for i=1,math.min(#earns,6) do
    local q=earns[i]
    lines[#lines+1]={label=q.name,value="+"..num(q.amount),delta=q.amount,action={kind="quest",id=q.quest}}
  end
  local threshold,highest
  local goods=rewardsOf(d)
  for _,it in ipairs(goods) do
    if it.standing then highest=it.standing end
    if it.standing and it.standing>row.rank then threshold=it.standing break end
  end
  local heading=row.rank<0 and "First reward" or threshold and "Next reward" or "Highest reward"
  threshold=threshold or highest
  if threshold then
    lines[#lines+1]={label=heading,value=F.ST[threshold]}
    local seen=0
    for _,it in ipairs(goods) do
      if it.standing==threshold and seen<5 then
        lines[#lines+1]={label=it.name,item=it.item,icon=rewardIcon(it.item),action={kind="item",id=it.item},
          value=it.level and it.level>0 and "Level "..it.level or nil}
        seen=seen+1
      end
    end
  else lines[#lines+1]={label="No rewards recorded"} end
  lines[#lines+1]={label="Vendors",value=num(#(d.vendors or {}))}
  if not d.vendors or #d.vendors==0 then lines[#lines+1]={label="No vendors recorded."} end
  for _,npc in ipairs(d.vendors or {}) do
    lines[#lines+1]={label=npc.name,action=npc.known and {kind="creature",id=npc.npc}}
    lines[#lines+1]={label=location(npc.spot),action=npc.spot and npc.spot.map and {kind="place",id=npc.spot.map}}
  end
  lines[#lines+1]={label="View faction record",action=row.action}
  return {title=row.label,key=row.id,icon=row.icon,lines=lines}
end

local function directory(ctx,F,e)
  local st,rows=ctx.state,{}
  local function set(key,value)
    st.choosing=nil
    st[key],st.scroll,st.repTop,st.focusId=value,0,0,nil
    ctx.refresh()
  end
  local fold=NS.Names and NS.Names.fold or string.lower
  local query=fold(st.q or "") or ""
  local list=F.hasPart() and F.listed(false) or {}
  local visibility=F.index() and F.visibility(e)
  local ranks=F.ST or {}
  local sortKeys={"Recorded first","Faction","Standing","Progress","Quests","Rewards"}
  local sort=st.sort or 1
  local function choose(field)
    return function() st.choosing=field ctx.refresh() end
  end
  for _,f in ipairs(list) do
    local name=f.name or tostring(f.id)
    local side=trade[f.id] or f.side
    local groupKey=F.groupKey and F.groupKey(f,list)
    local group=groupKey and F.group(groupKey)
    local groupName=group and F.groupName(group)
    if Rep.allowed(f.id) and (ctx.kind~="repGroup" or groupKey==tostring(ctx.id))
      and (not side or not st.side or st.side=="both" or st.side==side)
      and (query=="" or (fold(name) or ""):find(query,1,true) or
        groupName and fold(groupName)==query) then
      local p=F.mine(f.id,e)
      local q,rewards
      if visibility then q,rewards=F.counts(f.id,visibility) end
      local rank=-1
      for i=0,7 do if p and p.standing==ranks[i] then rank=i end end
      local goodsOK=not st.rewards or (st.rewards=="yes" and rewards and rewards>0) or (st.rewards=="no" and rewards==0)
      if (not st.mine or p) and goodsOK and (not st.rank or rank==st.rank) then
        rows[#rows+1]={id=f.id,label=name,side=side,icon=icon(name),action={kind="faction",id=f.id},
          nextStanding=nextStanding(F,p),trade=tradeLink(f.id),groupKey=groupKey,
          rank=rank,standing=p and p.standing or "Unknown",points=p and num(p.within).." / "..num(p.cap) or "",
          quests=q,rewards=rewards,info=standing(p),value=p and p.value,progress=p and p.cap>0 and p.within/p.cap or nil,
          stats=count(q,"quest").."     "..count(rewards,"reward")}
      end
    end
  end
  local function field(r)
    if sort==1 then return r.progress and 0 or 1 end
    if sort==2 then return r.label end
    if sort==3 then return r.rank end
    if sort==4 then return r.progress or -1 end
    if sort==5 then return r.quests or -1 end
    return r.rewards or -1
  end
  table.sort(rows,function(a,b)
    local x,y=field(a),field(b)
    if x==y then return a.label<b.label end
    if st.reverse then return x>y end
    return x<y
  end)
  -- Carry the exact filtered order across the stack, including neutral cards.
  local ids={}
  for i,row in ipairs(rows) do ids[i]=row.id end
  local variant="reps:"..table.concat(ids,",")
  for _,row in ipairs(rows) do row.action.variant=variant end
  local v={title="Reputation",subtitle=count(#rows,"faction"),rows=rows,
    filter={value=st.q,placeholder="Search factions",change=function(q) set("q",q) end},
    sides=NS.CompendiumShell.sides(st.side,function(side) set("side",side) end),
    tabs={{label="All factions",active=not st.mine,action=function() set("mine",false) end},
      {label="My standings",active=st.mine,action=function() set("mine",true) end},
      {label=st.rewards=="yes" and "With rewards" or st.rewards=="no" and "No rewards" or "All rewards",
        active=st.rewards~=nil,action=choose("rewards")},
      {label=st.rank==-1 and "Unknown" or ranks[st.rank] or "Any standing",active=st.rank~=nil,action=choose("rank")},
      {label=sortKeys[sort],tip="Change sort order",action=choose("sort")},
      {label=st.reverse and "Descending" or "Ascending",action=function() set("reverse",not st.reverse) end},
      {label="Reset",action=function()
        st.q,st.mine,st.side,st.sort,st.rank,st.reverse=nil,nil,nil,nil,nil,nil
        set("rewards",nil)
      end}},
    empty=not F.hasPart() and "Reputation data unavailable" or st.rewards and not visibility and "Loading rewards…" or st.mine and "No matching standings recorded" or "No matching factions"}
  if ctx.kind=="repGroup" and F.group then
    local group=F.group(ctx.id)
    if group then v.title="Reputation  ·  "..F.groupName(group) end
  end
  -- Reuse the shell's button pool. Keep every choice accessible even with zero matches.
  if st.choosing then
    local field=st.choosing
    local current=field=="sort" and sort or st[field]
    v.tabs={{label="Cancel",action=choose(nil)}}
    local function option(label,value)
      v.tabs[#v.tabs+1]={label=label,active=current==value,action=function() set(field,value) end}
    end
    if field=="rank" then
      option("Any standing")
      for i=0,7 do if ranks[i] then option(ranks[i],i) end end
      option("Unknown",-1)
    elseif field=="rewards" then
      option("All rewards")
      option("With rewards","yes")
      option("No rewards","no")
    else
      for i,label in ipairs(sortKeys) do option(label,i) end
    end
  end
  if #rows>0 then
    if visibility and not ctx.small then
      local current=rows[1]
      for _,r in ipairs(rows) do if r.id==st.focusId then current=r break end end
      v.detail=previewFaction(current,F,visibility)
      v.detailWidth=350/(ctx.w or 1400)
      v.customDetail=true
      v.selectFaction=function(id) st.focusId=id ctx.refresh() end
    end
    v.customKey="reputation"
    v.custom=function(host,w,h) grid(ctx,v,host,w,h) end
  end
  return v
end

local views={
  items={{label="Reward",width=4},{label="Standing",width=2},{label="Level",width=1},{label="Source",width=3}},
  quests={{label="Quest",width=4},{label="Reputation",width=1.5},{label="Requires",width=2},{label="Zone",width=2}},
  vendors={{label="Vendor",width=4},{label="Location",width=4}},
}
-- Keep the complete eight-rank ladder visible independently of list scrolling.
local ladders={}
local function rankButton(host)
  local b=CreateFrame("Button",nil,host)
  local c={b=b,title=Skin.text(b,"body"),amount=Skin.text(b,"small"),bar=Skin.rect(b,dim),
    track=Skin.rect(b,{.06,.05,.04},"BACKGROUND"),tiles={},count=Skin.text(b,"small")}
  call(Skin.rect(b,gold,"HIGHLIGHT",0,.11),"SetAllPoints",b)
  call(b,"SetScript","OnClick",function() if c.select then c.select() end end)
  call(b,"SetScript","OnEnter",function() Skin.tipShow(b,c.tip) end)
  call(b,"SetScript","OnLeave",Skin.tipHide)
  return c
end
local function rewardButton(parent)
  local b=CreateFrame("Button",nil,parent)
  local tile={b=b,icon=Skin.rect(b,{1,1,1},"ARTWORK")}
  call(tile.icon,"SetAllPoints",b)
  call(tile.icon,"SetTexCoord",.07,.93,.07,.93)
  call(Skin.rect(b,gold,"HIGHLIGHT",0,.22),"SetAllPoints",b)
  ItemActions.target(b,function()
    ItemActions.leave(b)
    if tile.row then tile.activate({kind="item",id=tile.row.item}) end
  end)
  return tile
end

local function ladder(host,w,h,ranks,active,activate,selectRank)
  local pool=ladders[host] or {}
  ladders[host]=pool
  local step=math.floor(w/8)
  for i=0,7 do
    local r=ranks[i]
    local c=pool[i] or rankButton(host)
    pool[i]=c
    place(c.b,host,i*step,0,step-4,h-4)
    place(c.title,c.b,5,1,step-12,17)
    call(c.title,"SetText",r.name)
    Skin.ink(c.title,(active==i or r.current) and gold or colors[i+1])
    place(c.amount,c.b,5,18,step-10,15)
    call(c.amount,"SetText",r.amount)
    place(c.track,c.b,4,36,step-8,6)
    if r.fraction>0 then
      Skin.fill(c.bar,colors[i+1])
      place(c.bar,c.b,4,36,math.max(1,math.floor((step-8)*r.fraction)),6)
    else call(c.bar,"Hide") end
    local room=math.floor((step-8)/26)
    local n=h>60 and math.min(room,#r.icons) or 0
    if n>0 and n<r.count and n==room then n=n-1 end
    for j=1,n do
      local t=c.tiles[j] or rewardButton(c.b)
      c.tiles[j],t.row,t.activate=t,r.icons[j],activate
      ItemActions.bind(t.b,t.row.item,{t.row.name,r.name,"Open item"},nil,r.name)
      local ico=NS.WikiPage.icon(rewardIcon(t.row.item))
      place(t.b,c.b,4+(j-1)*26,46,23,23)
      call(t.icon,"SetTexture",ico and ico.file or icons.."INV_Misc_Book_09")
    end
    for j=n+1,#c.tiles do
      local tile=c.tiles[j]
      ItemActions.bind(tile.b,nil)
      tile.row,tile.activate=nil,nil
      call(tile.b,"Hide")
    end
    if n>0 and r.count>n then
      place(c.count,c.b,4+26*n,47,step-9-26*n,20)
      call(c.count,"SetText","+"..(r.count-n))
    else call(c.count,"Hide") end
    c.select=r.count>0 and function() selectRank(i) end or nil
    c.tip={r.name,r.amount,r.first and (r.first.name.." · Filter rewards") or "No rewards"}
  end
end

local function rewardPreview(r,rank,p,e,data)
  local info=itemInfo(r.item)
  local missing=p and p.value and rank and rank.start-p.value
  local lines={{label="Open item",action={kind="item",id=r.item},item=r.item},
    {label=r.level and r.level>0 and "Level "..r.level or "Level",value=not r.level and "Unknown" or
      r.level<=0 and "No minimum" or not e.level and "Unknown" or e.level>=r.level and "Met" or "Too low"},
    {label=rank and rank.name or "Standing",value=not missing and "Unknown" or missing<=0 and "Met" or num(missing).." short"},
    {label="Base price",value=(r.cost or info.buy) and NS.WikiList.money(r.cost or info.buy) or "Unlisted"},
    {label=r.slot or r.type or "Item",value=r.ilvl and "iLvl "..r.ilvl or nil}}
  if r.armor then lines[#lines+1]={label="Armor",value=r.armor} end
  if r.dps then lines[#lines+1]={label="DPS",value=r.dps} end
  if info.description then
    local text=""
    for word in info.description:gmatch("%S+") do
      if #text+#word>34 and text~="" then lines[#lines+1]={label=text,tip=info.description} text="" end
      text=text=="" and word or text.." "..word
    end
    if text~="" then lines[#lines+1]={label=text,tip=info.description} end
  end
  if r.source then lines[#lines+1]={label=r.source,action=r.sourceLink} end
  for _,npc in ipairs(data.vendors or {}) do
    lines[#lines+1]={label=npc.name,action=npc.known and {kind="creature",id=npc.npc}}
    lines[#lines+1]={label=location(npc.spot),action=npc.spot and npc.spot.map and {kind="place",id=npc.spot.map}}
  end
  return {title=r.name,key=r.item,icon=rewardIcon(r.item),lines=lines,
    item=r.item,itemAction=lines[1].action}
end

local statuses={active="In log",done="Done",ready="Ready",never="Ineligible",open="Available",
  soon="Too low",locked="Locked",lost="Locked out",unknown="Unknown"}
local function detail(ctx,F,e)
  local id=tonumber(ctx.id)
  local f=Rep.allowed(id) and F.faction(id)
  if not f or (NS.Wiki and NS.Wiki.hidden("faction",id)) then
    return {title="Reputation",rows={},empty="Faction unavailable"}
  end
  local st=ctx.state
  local p=F.mine(id,e)
  local data=F.index() and F.details(id,F.visibility(e))
  local key=st.view or (data and data.items and #data.items==0 and #data.quests>0 and "quests" or "items")
  local v={title=f.name,rowHeight=ctx.small and 26 or 32,icon=icon(f.name),tabs={},columns=views[key],rows={},
    subtitle="Level "..(e.level or "—").."    ·    "..standing(p),
    empty=not F.hasPart() and "Reputation data unavailable" or not data and "Loading…" or
          data.missing and data.missing[key] and "Records unavailable" or "No records"}
  local side=trade[id] or f.side
  local nextRank=nextStanding(F,p)
  if side then v.subtitle=(side=="H" and "Horde" or "Alliance").."    ·    "..v.subtitle end
  if nextRank and not ctx.small then v.subtitle=v.subtitle.."    ·    "..nextRank end
  local ranks={}
  if #(F.EDGE or {})==8 then
    for i=0,7 do
      local edge=F.EDGE[8-i]
      local current=p and p.standing==edge[1]
      local amount=current and (num(p.within).." / "..num(edge[3])) or num(edge[3])
      ranks[i]={name=edge[1],current=current,start=edge[2],amount=amount,count=0,icons={},seen={},
        fraction=p and math.min(1,math.max(0,(p.value-edge[2])/edge[3])) or 0}
    end
    for _,r in ipairs(rewardsOf(data)) do
      local rank=ranks[r.standing]
      if rank then
        rank.first,rank.count=rank.first or r,rank.count+1
        if not rank.seen[r.name] then
          rank.icons[#rank.icons+1]=r
          rank.seen[r.name]=true
        end
      end
    end
    v.bandHeight=key=="items" and 76 or 49
    v.bandKey="faction-ranks"
    v.band=function(host,w,h)
      ladder(host,w,h,ranks,st.rewardRank,ctx.activate,function(i)
        st.rewardRank,st.reward,st.scroll=st.rewardRank~=i and i or nil,nil,0
        st.view="items"
        ctx.refresh()
      end)
    end
  end
  -- Keep the query and reading position of each pane in this visit.
  st.queries=st.queries or {}
  st.positions=st.positions or {}
  local function query(text)
    st.queries[key],st.scroll,st.view=text,0,key
    ctx.refresh()
  end
  local words=st.queries[key] or ""
  local fold=NS.Names and NS.Names.fold or string.lower
  local needle=fold(words) or ""
  v.cursorKey=key..":"..words..":"..tostring(key=="items" and st.rewardRank or "")
  v.filter={value=words,change=query,placeholder=key=="items" and "Reward or standing" or
    key=="quests" and "Quest, zone or giver" or "Vendor or zone"}
  local function tab(k,label)
    if data and data[k] then label=label.." "..#data[k] end
    v.tabs[#v.tabs+1]={label=label,active=key==k,action=function()
      if k~=key then
        st.positions[key],st.view,st.scroll=st.scroll,k,st.positions[k] or 0
      elseif k=="items" then
        st.rewardRank,st.reward,st.scroll=nil,nil,0
      end
      ctx.refresh()
    end}
  end
  tab("items","Rewards")
  tab("quests","Quests")
  tab("vendors","Vendors")
  local listed,byId={},{}
  for _,entry in ipairs(F.listed(false)) do
    if Rep.allowed(entry.id) then listed[#listed+1]=entry byId[entry.id]=entry end
  end
  local order=type(ctx.variant)=="string" and ctx.variant:match("^reps:([%d,]+)$")
  if order then
    listed={}
    for n in order:gmatch("%d+") do
      local entry=byId[tonumber(n)]
      if entry then listed[#listed+1]=entry end
    end
  else
    table.sort(listed,function(a,b) return a.name<b.name end)
  end
  local function page(label,other)
    if not other then return end
    v.tabs[#v.tabs+1]={label=label,tip=other.name,action={kind="faction",id=other.id,variant=ctx.variant}}
  end
  for i,entry in ipairs(listed) do
    if entry.id==id then
      page("Previous",listed[i-1])
      page("Next",listed[i+1])
      v.subtitle=v.subtitle.."    ·    Faction "..i.." of "..#listed
      break
    end
  end
  if trade[id] then
    v.tabs[#v.tabs+1]=tradeLink(id)
  end
  if words~="" or key=="items" and st.rewardRank then
    v.tabs[#v.tabs+1]={label="Reset",action=function()
      if key=="items" then st.rewardRank,st.reward=nil,nil end
      query("")
    end}
  end
  local selected
  if key=="items" then
    v.columns={{label="Reward",width=4.6},{label="Standing",width=1.6},{label="Level",width=1},{label="Cost",width=1.8}}
  end
  if key=="quests" then
    local function field(label,width,k)
      return {label=label,width=width,active=st.sortQuest==k,desc=st.descQuest,action=function()
        st.descQuest=st.sortQuest==k and not st.descQuest or st.sortQuest~=k and k=="amount"
        st.sortQuest,st.scroll=k,0
        ctx.refresh()
      end}
    end
    v.columns={field("Quest",ctx.small and 6.2 or 4.6,"name"),field("Min level",1.4,"minLevel"),field("Standing",1.2,"amount"),
        {label="Requires",width=2.3},field("Zone",2,"zoneName")}
    if not ctx.small then v.columns[#v.columns+1]=field("Starts",2.8,"giver") end
    v.columns[#v.columns+1]=field("Level",1,"level")
    v.columns[#v.columns+1]=field("Status",1.5,"status")
  end
  for _,r in ipairs(key=="items" and rewardsOf(data) or data and data[key] or {}) do
    local row={label=r.name or "Unknown"}
    if key=="items" then
      row.cells={F.ST[r.standing] or "—",r.level and r.level>0 and r.level or "—",r.cost and NS.WikiList.money(r.cost) or "—"}
      row.icon,row.item=rewardIcon(r.item),r.item
      row.colour={Skin.qualityColour(r.quality)}
      row.preview=function() st.reward=r.item ctx.refresh() end
      row.action={kind="item",id=r.item}
    elseif key=="quests" then
      row.sort=r[st.sortQuest or "minLevel"] or ((st.sortQuest=="name" or st.sortQuest=="zoneName" or st.sortQuest=="giver") and "" or 0)
      row.preview=r.giverLink
      row.cells={r.minLevel or "—",r.amount and (r.amount>0 and "+" or "")..num(r.amount) or "—",r.requires or "—",r.zoneName or "—"}
      row.cellActions={}
      if r.zoneName and r.home then row.cellActions[4]={kind="place",id=NS.WikiPlaceData.idOf(r.home)} end
      if not ctx.small then
        row.cells[#row.cells+1]=r.giver or "—"
        row.cellActions[5]=r.giverLink
      end
      -- Cached faction records can outlive quest log changes. Resolve status
      -- on this tab only, always against the actual player.
      local quest=NS.DB.quest(r.quest,e.side)
      local state=quest and NS.Rules.state(quest,e)
      local status=statuses[state] or "Unknown"
      local lv=quest and quest.level
      row.cells[#row.cells+1]=lv==-1 and "Scales" or lv or "—"
      row.cells[#row.cells+1]=status
      if st.sortQuest=="status" then row.sort=status end
      if st.sortQuest=="level" then row.sort=lv or 0 end
      row.action={kind="quest",id=r.quest}
    else
      row.cells={location(r.spot)}
      if r.spot and r.spot.map then row.cellActions={{kind="place",id=r.spot.map}} end
      row.action=r.known and {kind="creature",id=r.npc} or nil
    end
    row.tip=row.label.."   "..table.concat(row.cells,"   ")
    if (key~="items" or not st.rewardRank or r.standing==st.rewardRank)
      and (needle=="" or (fold(row.tip.." "..(r.giver or "")) or ""):find(needle,1,true)) then
      v.rows[#v.rows+1]=row
      if key=="items" and (not selected or r.item==st.reward) then selected=r end
    end
  end
  if key=="quests" then
    table.sort(v.rows,function(a,b)
      if a.sort==b.sort then return a.label<b.label end
      if st.descQuest then return a.sort>b.sort end
      return a.sort<b.sort
    end)
  end
  if needle~="" and data and #v.rows==0 and v.empty=="No records" then v.empty="No matches." end
  if selected then
    v.detail=rewardPreview(selected,ranks[selected.standing],p,e,data)
    for _,row in ipairs(v.rows) do row.selected=row.item==selected.item end
  end
  return v
end

NS.Redesign.register("Reputation",function(ctx)
  local F=NS.WikiFactionData
  if not F then return {title="Reputation",rows={},empty="Reputation data unavailable"} end
  local e=NS.env and NS.env() or {}
  if ctx.kind=="faction" then return detail(ctx,F,e) end
  return directory(ctx,F,e)
end)
