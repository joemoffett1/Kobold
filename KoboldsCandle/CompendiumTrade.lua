-- Keep the real order builders responsible for quotes, recipes, contacts and
-- quest history. Preview side and selection belong only to this Wiki visit.
local NS = KoboldsCandleNS
local function itemInfo(id)
  return id and KoboldDB and KoboldDB.item and KoboldDB.item(id) or {}
end
local function art(id)
  return itemInfo(id).icon or {item=id}
end
local positive,warning,muted={.61,.86,.4},{1,.77,.44},{.65,.6,.54}
local function money(v)
  return v and NS.WikiList.money(v) or "?"
end
local function shorten(text,n)
  if #text<=n then return text end
  return text:sub(1,n-1):gsub("[%z\1-\127\194-\244][\128-\191]*$","").."…"
end

local tiers={"Apprentice","Journeyman","Expert","Artisan"}
local trades={"Alchemy","Blacksmithing","Engineering","Leatherworking","Tailoring"}
local icons={136240,136241,136243,136247,136249}
local function filterBand(host,w,h,crates,s,change,progress,contact)
  local skin=NS.Skin
  local call=skin.call
  local pool=host.tradeFilters or {}
  host.tradeFilters=pool
  local n,x=0,0
  local function place(b,p,left,top,width,height)
    call(b,"ClearAllPoints")
    call(b,"SetPoint","TOPLEFT",p,"TOPLEFT",left,-top)
    call(b,"SetSize",width,height)
    call(b,"Show")
  end
  local function button(field,label,width,texture)
    n=n+1
    local c=pool[n]
    if not c then
      local b=CreateFrame("Button",nil,host)
      c={b=b,bg=skin.rect(b,skin.C.line),pic=skin.rect(b,{1,1,1},"ARTWORK"),text=skin.text(b,"chip"),
         edge=skin.edge(b,skin.C.line)}
      pool[n]=c
      call(c.bg,"SetAllPoints",b)
      call(skin.rect(b,skin.C.gold,"HIGHLIGHT",0,.14),"SetAllPoints",b)
      call(c.text,"SetJustifyH","CENTER")
      call(b,"SetScript","OnEnter",function() skin.tipShow(b,{c.tip}) end)
      call(b,"SetScript","OnLeave",skin.tipHide)
    end
    local tally=progress[label]
    c.tip=tally and (label.." · "..(tally.done or "?").." / "..tally.total.." completed") or label
    if tally and tally.done and tally.done>0 and tally.total>0 then
      c.bar=c.bar or skin.rect(c.b,skin.C.gold,"OVERLAY")
      place(c.bar,c.b,1,h-9,math.max(1,math.floor((width-2)*tally.done/tally.total)),2)
    elseif c.bar then call(c.bar,"Hide") end
    local active=s[field]==label
    call(c.b,"SetScript","OnClick",function()
      skin.tipHide()
      change(field,not active and label or nil)
    end)
    place(c.b,host,x,0,width,h-5)
    skin.fill(c.bg,active and {.24,.17,.09} or {.083,.067,.053})
    skin.edgeColour(c.edge,active and skin.C.gold or {.27,.21,.14})
    if texture then
      place(c.pic,c.b,3,2,21,21)
      call(c.pic,"SetTexture",texture)
      call(c.pic,"SetTexCoord",.07,.93,.07,.93)
    else call(c.pic,"Hide") end
    if texture and width<60 then call(c.text,"Hide") else
      local left=texture and 26 or 0
      place(c.text,c.b,left,0,width-left,h-5)
      call(c.text,"SetText",label)
      skin.ink(c.text,active and skin.C.gold or {.88,.81,.69})
    end
    x=x+width+4
  end
  if not crates then
    for i,label in ipairs(trades) do button("profession",label,w>1100 and 136 or 32,icons[i]) end
  else
    button("supply","Raw",86)
    button("supply","Crafted",86)
  end
  x=x+10
  for i=crates and 1 or 2,4 do button("tier",tiers[i],112) end
  pool.title=pool.title or skin.text(host,"chip",skin.C.gold)
  call(pool.title,"SetJustifyH","RIGHT")
  local tally=progress.Completed
  local note=crates and contact and contact.name and ("Deliver to "..contact.name) or ""
  call(pool.title,"SetText",tally and ((tally.done or "?").." / "..tally.total.." completed") or note)
  if w-x>=118 then place(pool.title,host,x,0,w-x-8,h-5) else call(pool.title,"Hide") end
  for i=n+1,#pool do
    call(pool[i].b,"SetScript","OnClick",nil)
    call(pool[i].b,"Hide")
    pool[i].tip=nil
  end
end

local function learnSkill(recipe)
  if not recipe then return end
  if recipe.learnAt and recipe.learnFrom~="client" then return recipe.learnAt end
  if recipe.tSkill or recipe.riRank then return recipe.tSkill or recipe.riRank end
  local c=KoboldDB and KoboldDB.part and KoboldDB.part("Crafts")
  local path=recipe.spell and c and c.shinyLearning and c.shinyLearning(recipe.spell)
  return path and path.skill
end
local function ingredients(r,crates,profession)
  local names={}
  local recipe=r.recipes and r.recipes[1] and r.recipes[1].recipe
  if profession then
    for _,craft in ipairs(r.recipes or {}) do
      if craft.name==profession then recipe=craft.recipe break end
    end
  end
  local crafts=recipe and NS.WikiFaction.craftCount and NS.WikiFaction.craftCount(recipe,r.count)
  for _,part in ipairs(crates and r.options or recipe and recipe.materials or {}) do
    local name=part.name or itemInfo(part.item).name or ("Item "..part.item)
    names[#names+1]=(part.count*(crafts or 1)).." × "..name
  end
  local perCraft=recipe and not crafts and #names>0 and "Per craft · " or ""
  return perCraft..table.concat(names,crates and " or " or ", "),recipe
end

local function preview(box,side,chooseFill)
  if not box then return end
  local lines = {}
  for _, group in ipairs(box.groups or {}) do
    if group.title then lines[#lines+1] = {label=group.title,section=true} end
    for _, pair in ipairs(group.rows or {}) do
      local label, value = tostring(pair[1] or ""), tostring(pair[2] or "Unknown")
      local action=pair[3]
      -- Native delivery visits replace only the destination, not character progress.
      if action and action.kind=="quest" then
        action={kind="quest",id=action.id,variant="delivery:"..side}
      end
      if value=="—" then value="Unknown" end
      if label=="—" then label="No quote" end
      if pair.choice then
        local id=pair.choice.key
        lines[#lines+1]={label=label,action=function() chooseFill(id) end,tip="Price this fill"}
        lines[#lines+1]={label=value,action=action,tip=value}
      elseif #value>14 or #label>15 then
        lines[#lines+1]={label=label}
        lines[#lines+1]={label=value,action=action,tip=value}
      else
        local tip=label=="Favor / gold" and "Favor per gold spent before the coin reward."
          or label=="Per Favor" and "Cost per Favor after the coin reward."
        lines[#lines+1]={label=label,value=value,action=action,tip=tip}
      end
    end
  end
  for _,line in ipairs(lines) do
    if type(line.action)=="table" and line.action.kind=="item" then
      line.item,line.icon=line.action.id,art(line.action.id)
    end
  end
  return {title=box.title,lines=lines}
end

-- Keep the World pack's cached order intact. Only sort a private list once
-- per crate, then resolve names just for the cells the player will see.
local dropCache=setmetatable({},{__mode="k"})
local function crateDrops(id)
  local world=KoboldDB and KoboldDB.part and KoboldDB.part("World")
  if not (world and world.drops and NS.WikiData) then return end
  local source=world.drops(id)
  if not source then return end
  local list=dropCache[source]
  if not list then
    list={}
    for _,d in ipairs(source) do
      if d.how=="kill" and not NS.WikiData.hidden("creature",d.id) then list[#list+1]=d end
    end
    table.sort(list,function(a,b)
      if a.chance==b.chance then return a.id<b.id end
      return (a.chance or -1)>(b.chance or -1)
    end)
    dropCache[source]=list
  end
  return list
end
local function sourceName(d)
  return NS.WikiData.creatureName(d.id) or ("Creature "..d.id)
end

-- Board changes share the side, but not search, sort or reading position.
local boardFields={"scope","query","order","desc","scroll","profession","supply","tier",
  "mode","shellQuery","shellCursor","shellTarget","shellDetail","shellDetailTop","shellHeight"}
local function sortRows(rows,s)
  if not s.order then return end
  table.sort(rows,function(a,b)
    local x,y=a[s.order],b[s.order]
    if x==y then
      if a.label==b.label then return a.key<b.key end
      return a.label<b.label
    end
    if x==nil or x=="" then return false end
    if y==nil or y=="" then return true end
    if s.desc then return x>y end
    return x<y
  end)
end

local function heading(side,env,count)
  local fd=NS.WikiFactionData
  local id=side=="A" and 2586 or 2587
  local name=fd and fd.name and fd.name(id) or (side=="A" and "Alliance" or "Horde")
  local rank=fd and fd.mine and fd.mine(id,env)
  local progress=rank and ("   ·   "..rank.standing.."  "..rank.within.." / "..rank.cap) or ""
  return name..progress.."   ·   "..count
end

local function deliveries(ctx,m,column,query,env)
  -- The visit's own builder runs the contacts lookup in slices on cold data.
  local list=ctx.model.sections and ctx.model.sections[1]
  m.filter.placeholder="Delivery, objective, contact or ID"
  m.band,m.bandHeight=nil,nil
  m.columns={column("Quest",4,"label"),column("ID",1.3,"key"),column("Category",2,"category"),
    column("Objective",5,"objective"),column("Deliver to",2.3,"customer"),column("Rewards",3.4,"reward")}
  if not list or list.kind=="loading" or not list.rows then
    m.empty=list and list.kind=="loading" and "Loading delivery quests…" or "Delivery quests unavailable."
    return m
  end
  m.empty=list.empty
  for _,r in ipairs(list.rows) do
    local search=table.concat({r.name,r.quest,r.category,r.objective,r.customer,r.rewards,r.searchText or ""}," ")
    if search:lower():find(query,1,true) then
      m.rows[#m.rows+1]={key=r.quest,label=r.name,category=r.category,objective=r.objective,
        reward=r.rep or r.favor or r.money,customer=r.customer,action=list.link(r),tip=list.tip(r),
        cells={r.quest,r.category,r.objective,r.customer,r.rewards}}
    end
  end
  m.subtitle=heading(ctx.state.side,env,#m.rows.." of "..#list.rows.." deliveries")
  sortRows(m.rows,ctx.state)
  return m
end

-- Each mode uses the same rows, links and selection. On compact windows a
-- selected order keeps the essential columns, with the rest in the detail.
local function orderColumns(m,ctx,crates,priced,column)
  local compact=ctx.small and m.detail
  local wide=not ctx.small and not m.detail
  local priceView=m.mode=="prices" or m.mode=="fills"
  local columns,render={},{}
  local function add(label,width,field,cell,tip)
    local c=field and column(label,width,field) or {label=label,width=width}
    if tip then c.tip=tip end
    columns[#columns+1]=c
    if cell then render[#render+1]=cell end
  end
  local function bags(r) return r.bags,nil,r.ready and positive or r.have==nil and muted end
  local function status(r) return r.status,nil,r.complete and positive or r.logged and warning end
  local function customer(r) return shorten(r.customer,26),r.npc and {kind="creature",id=r.npc} end
  local function reward(r) return r.reward,nil,positive end
  local function materials(r)
    local cap=compact and 26 or crates and 38 or ctx.small and 49 or m.detail and 44 or 56
    return r.materials~="" and shorten(r.materials,cap) or "—"
  end
  local function quote(field)
    return function(r) return money(r[field]),nil,r[field] and warning or muted end
  end
  add(crates and "Crate" or "Order",compact and 4.5 or 5.3,"sortName")
  if priceView then
    if not compact then
      add("Req",1.2,"level",function(r) return r.level end,"Sort by level required to use the order item.")
    end
    if crates then
      add(m.mode=="fills" and "Fill" or "Best fill",4.6,"fillName",function(r)
        local item=r.fillItem
        return r.fillName or "No full quote",item and {kind="item",id=item}
      end)
    elseif wide then
      add("Skill",1.25,"threshold",function(r) return r.skill end)
    end
    if not compact then add("Bags",1.55,"have",bags,"Bag count / quantity required for this stack.") end
    if not compact then add(crates and "Crate price" or "Writ price",2.25,"orderPrice",quote("orderPrice")) end
    if crates and wide then add("Avg unit",2.15,"unitPrice",quote("unitPrice")) end
    if not compact then add(crates and "Fill cost" or "Goods cost",2.2,"goodsPrice",quote("goodsPrice")) end
    add("Total",2.25,"total",quote("total"))
    if crates then
      if wide then add("Coin",1.55,"coin",quote("coin")) end
      if not compact then add("Favor",1.35,"amount",reward) end
      add("Favor / g",2,"rate",function(r) return r.rate and ("%.2f"):format(r.rate) or "?" end,
        "Sort by Favor per gold spent before the coin reward.")
    else
      if not compact then add("Rep",1.25,"amount",reward) end
      if wide then add("Customer",3.25,"customer",customer) end
      add("Status",2,"status",status)
    end
  else
    if not crates and not compact then add("Skill",1.2,"threshold",function(r) return r.skill end) end
    if not compact or crates then add(crates and "Choose one fill" or "Materials",crates and 5 or 5.5,nil,materials) end
    if not crates then add("Customer",3,"customer",customer) end
    if wide and not crates then
      add("Zone",2.5,"zone",function(r) return r.zone,r.map and {kind="place",id=r.map} end)
    end
    if crates and not compact then
      add("Top drop",3.8,"drop",function(r) return shorten(r.drop or "—",ctx.small and 21 or 26),r.dropLink end)
      add("Chance",1.6,"chance",function(r) return NS.Wiki.pct(r.chance) end)
      add("Coin",1.4,"coin",function(r) return r.coin and NS.Wiki.money(r.coin) end)
      add("Level",1.2,"level",function(r) return r.level end)
    end
    add("Status",1.95,"status",status)
    add(crates and "Favor" or "Rep",1.3,"amount",reward)
    if wide and not crates then
      add("Reward",2.2,nil,function(r)
        local q=NS.DB and NS.DB.quest and NS.DB.quest(r.key,m.sides.selected)
        local rewards=q and q.reward and q.reward.items
        local id=rewards and rewards[1] and rewards[1][1]
        if id then
          return (itemInfo(id).name or "Reward")..(#rewards>1 and " +"..(#rewards-1) or ""),
            {kind="item",id=id,questReward=true}
        end
      end)
    end
    add("Bags",1.55,"have",bags,crates and "Empty crates in bags." or "Goods in bags / quantity to deliver.")
  end
  if priced or priceView then
    add(crates and "Per Favor" or "Per rep",2.1,"price",quote("price"),
      crates and "Sort by net cost per Favor after the coin reward." or "Sort by cost per reputation point.")
  end
  m.columns=columns
  for _,row in ipairs(m.rows) do
    row.cells,row.cellActions,row.cellColours={},{},{}
    for i,build in ipairs(render) do
      local value,action,colour=build(row)
      row.cells[i],row.cellActions[i],row.cellColours[i]=value or "—",action,colour
    end
  end
end

local function trade(ctx)
  local s,env=ctx.state,NS.env() or {}
  if not s.board then
    local picks=NS.Wiki.picks()
    s.board=picks.tradeTab or (ctx.kind~="crate" and (picks.writ or picks.status)) and "writs" or "crates"
    s.side=(ctx.variant=="H" or ctx.variant=="A") and ctx.variant or picks.tradeSide or env.side or "A"
    s.crate=ctx.kind=="crate" and ctx.id or picks.crate
    s.writ,s.fill=picks.writ,picks.fill
    s.scope="All"
  end
  local crates,quests=s.board=="crates",s.board=="quests"
  local key=crates and "crate" or "writ"
  local function change(field,value)
    if field=="query" and value~=s.query then
      if not quests then s[key]=nil end
      if crates then s.fill=nil end
    end
    if field=="mode" then s.order,s.desc=nil,nil end
    s[field]=value
    if field~="side" and field~="board" then s.scroll=0 end
    if (field=="board" or field=="side") and NS.Wiki.pickSet then
      if NS.Wiki.pickSet({tradeTab=s.board,tradeSide=s.side}) then return end
    end
    ctx.refresh()
  end
  local function board(name,reset)
    return function()
      if name==s.board and not reset then return end
      s.boards=s.boards or {}
      local saved=s.board~=name and s.boards[name] or nil
      local previous={}
      for _,field in ipairs(boardFields) do previous[field],s[field]=s[field],saved and saved[field] end
      s.boards[s.board]=previous
      s.scope=s.scope or "All"
      change("board",name)
    end
  end
  local tabs={
    {label="Crates",active=crates,action=board("crates")},
    {label="Writs",active=s.board=="writs",action=board("writs")},
    {label="Deliveries",active=quests,action=board("quests")},
  }
  -- The contact follows the preview. Bags, completion and auction data
  -- always use the logged-in character, even on the opposite faction.
  local hub=s.side=="H" and 256386 or 256390
  local contact=NS.DB and NS.DB.npc and NS.DB.npc(hub,s.side)
  if contact then
    tabs[#tabs+1]={label="Trade hub",tip=contact.name,action={kind="creature",id=hub}}
    tabs[#tabs+1]={label="Reputation",action={kind="faction",id=s.side=="H" and 2587 or 2586}}
  end
  local progressByLabel={}
  local m={
    title="Merchant's Favor",icon=236994,tabs=tabs,
    sides={selected=s.side,exclusive=true,H=function() change("side","H") end,A=function() change("side","A") end},
    filter={value=s.query or "",placeholder=crates and "Crate or material" or "Order, trade or customer",
      change=function(q) change("query",q) end},
    bandKey="trade-filters",bandHeight=31,rowHeight=ctx.small and 28 or 38,
    band=function(host,w,h) filterBand(host,w,h,crates,s,change,progressByLabel,contact) end,
    rows={},empty="No matching orders.",
  }
  local function column(label,width,field)
    return {label=label,width=width,active=s.order==field,desc=s.desc,tip="Sort by "..label,
      action=function()
        s.desc=s.order==field and not s.desc
        change("order",field)
      end}
  end
  local query=string.lower(s.query or ""):match("^%s*(.-)%s*$")
  local reset={label="Reset",action=function()
    if crates then s.crate,s.fill=nil,nil elseif not quests then s.writ=nil end
    board(s.board,true)()
  end}
  if quests then
    tabs[#tabs+1]=reset
    return deliveries(ctx,m,column,query,env)
  end
  local input={picks={tradeSide=s.side,[key]=s[key],fill=s.fill,profession=s.profession}}
  local data=NS.WikiFaction[s.board](input,s.side)
  local list=data.sections and data.sections[1]
  if not list then m.empty=data.lead or "Order data unavailable." return m end
  for _,t in ipairs(data.progress or data.infobox and data.infobox.progress or {}) do progressByLabel[t.label]=t end

  -- Start on prices only if the player has complete quotes. Keep a deliberate
  -- mode choice through filters, fresh auction data, Back and window resizing.
  local priced=false
  for _,r in ipairs(list.rows) do
    if r.perFavor or r.perRep then priced=true break end
  end
  s.mode=s.mode or (priced and "prices" or "materials")
  m.mode=s.mode
  local allFills=crates and s.mode=="fills"
  local function mode(id,label,tip)
    tabs[#tabs+1]={label=label,active=id==s.mode,tip=tip,action=function()
      if id~=s.mode then change("mode",id) end
    end}
  end
  mode("materials",crates and "Sources" or "Materials",crates and "See accepted fills and crate drops." or "View material requirements and delivery contacts.")
  mode("prices",crates and "Best fill" or "Prices",crates and "Cheapest complete quote per crate." or "Compare writ and finished goods prices.")
  if crates then mode("fills","All fills","Compare each complete stack separately.") end
  local function scope(label,tip)
    local tab={label=label,active=s.scope==label,tip=tip,action=function()
      change("scope",s.scope==label and "All" or label)
    end}
    tabs[#tabs+1]=tab
    return tab
  end
  scope("All")
  local heldTab=scope("Held",crates and "Empty crates in your bags" or "Writs in your bags")
  local doneTab
  if not crates then
    scope("In log")
    doneTab=scope("Completed")
    scope("Remaining")
  end
  scope("Priced")
  local noQuote=scope("No quote","Orders without a complete price. A missing price never counts as zero.")
  tabs[#tabs+1]=reset
  m.cursorKey=table.concat({s.board,s.mode,s.scope,s.profession or "",s.supply or "",s.tier or "",query},":")
  local held,done,unknown,bagsUnknown,missing,fillCount=0,0,false,false,0,0
  local bags={env=env}
  local function clearDetail()
    s[key]=nil
    if crates then s.fill=nil end
    ctx.refresh()
  end
  for _,r in ipairs(list.rows) do
    local count=NS.HubShelf.bagCount(bags,r.item)
    local have=count and count>0
    if count==nil then bagsUnknown=true end
    local complete=not crates and r.done
    local log=not crates and env.log and env.log[r.quest]
    if have then held=held+1 end
    if complete then done=done+1 end
    if complete==nil then unknown=true end
    local id=crates and r.item or r.quest
    local supplies,recipe=ingredients(r,crates,s.profession)
    local tags=table.concat({r.name,supplies,r.profession or "",r.customer or "",r.zone or "",r.tier or "",
      r.accepted or "",r.searchText or ""}," ")
    local tier=crates and tiers[r.source.tier] or r.tier
    local matches=(not s.tier or tier==s.tier) and (not s.profession or r.professions[s.profession])
        and (not s.supply or r.class==s.supply) and tags:lower():find(query,1,true)
    local level=crates and r.source.level or itemInfo(r.item).required_level
    local status=log=="ready" and "Ready" or log=="failed" and "Failed" or log and "In log"
      or complete and have and "Done +" or complete and "Done" or have and "Held"
      or (count==nil or complete==nil) and "Unknown" or not crates and "Remaining" or "—"
    local reward=crates and r.favor or r.rep
    local item=crates and r.item or r.wants
    local skill=learnSkill(recipe)
    local link=recipe and recipe.spell and {kind="recipe",id=recipe.spell}
    local group=crates and r.class and (r.class.."  ·  "..#r.options.." fills") or
      (r.profession and tier and r.profession.." · "..tier)
    local quantity=not crates and r.count and r.count>1 and (r.count.." × ") or ""
    local options=r.options or {}
    local default=r.best or options[1]
    local function add(fill)
      local selected=s[key]==id and (not allFills or (s.fill or default.item)==fill.item)
      local price=crates and fill and fill.perFavor or not crates and r.perRep or nil
      if not price then missing=missing+1 end
      if not matches or not (s.scope=="All" or s.scope=="Held" and have or s.scope=="Completed" and complete
        or s.scope=="Remaining" and complete==false or s.scope=="In log" and log
        or s.scope=="Priced" and price or s.scope=="No quote" and not price) then return end
      local material=crates and fill and fill.item or not crates and r.wants or nil
      local need=crates and fill and fill.count or not crates and r.count or nil
      if crates and s.mode=="materials" then material,need=nil,nil end
      local carried=material and NS.HubShelf.bagCount(bags,material)
      local inventory=need and ((carried or "?").."/"..need) or tostring(count or "?")
      local ready=need and carried and carried>=need
      local total=crates and fill and fill.total or not crates and r.total or nil
      local rate=crates and reward and total and total>0 and reward*10000/total or nil
      local row={key=allFills and (id..":"..fill.item) or id,label=quantity..r.name,sub=group,
        sortName=r.name,item=item,icon=art(item),selected=selected,complete=complete,logged=log,
        amount=reward,threshold=skill,zone=r.zone or "",level=level,
        price=price,orderPrice=r.cratePrice or r.writPrice,total=total,rate=rate,coin=r.coin,
        goodsPrice=fill and fill.cost or r.itemPrice,
        unitPrice=fill and fill.cost and math.floor(fill.cost/fill.count+.5),
        fillName=fill and fill.label,fillItem=fill and fill.item,
        bags=inventory,have=need and carried or not need and count or nil,ready=ready,
        npc=r.source and r.source.npc,map=r.source and r.source.map,craft=r.profession,tier=r.rank,
        status=status,materials=supplies,skill=skill or "—",customer=r.customer or "—",reward=reward and "+"..reward or "—",
        tip={quantity..r.name,(r.profession or r.class or "").."   "..(tier or ""),supplies,r.customer or "",r.zone or "",
          level and ("Requires level "..level) or "",
          (crates and "Crates in bags: " or "Writs in bags: ")..(count or "?"),
          need and ((fill and fill.name or "Goods").." in bags: "..inventory) or "",
          complete==nil and "Quest history incomplete" or "",
          complete and have and "Order held and previously handed in" or "",
          not price and "No complete auction quote" or "",
          link and "Right-click to view recipe" or "Click to view order"},
        preview=link,action=function()
          if selected then return clearDetail() end
          s[key]=id
          if crates then s.fill=allFills and fill.item or nil end
          ctx.refresh()
        end}
      m.rows[#m.rows+1]=row
      if selected then
        m.detail=preview(data.infobox,s.side,function(chosen) s.fill=chosen ctx.refresh() end)
        if m.detail then
          m.detail.key,m.detail.close=key..":"..id,clearDetail
          if item then m.detail.item,m.detail.itemAction=item,{kind="item",id=item} end
          if r.count and not crates then
            table.insert(m.detail.lines,1,{label="Goods in bags",value=inventory,colour=ready and positive or warning})
          end
          if link then
            table.insert(m.detail.lines,1,{label="View recipe",tip=r.name,action=link,icon=art(item),item=item})
          end
        end
      end
      if crates then
        if r.cheapest then row.tip[#row.tip+1]=r.cheapest.." · "..money(r.fillCost) end
        local drops=crateDrops(id)
        if drops and drops[1] then
          row.drop,row.chance=sourceName(drops[1]),drops[1].chance
          row.dropLink={kind="creature",id=drops[1].id}
          if selected and m.detail then
            local lines=m.detail.lines
            lines[#lines+1]={label="Creature drops",value=#drops,section=true}
            for _,d in ipairs(drops) do
              local name=sourceName(d)
              lines[#lines+1]={label=name,value=NS.Wiki.pct(d.chance) or "Unknown",
                action={kind="creature",id=d.id},tip={name,d.label or "Drop rate unknown"}}
            end
          end
        end
      end
    end
    if allFills then
      fillCount=fillCount+#options
      for _,fill in ipairs(options) do add(fill) end
    else add(r.best) end
  end
  if m.detail then
    tabs[#tabs+1]={label=crates and "All crates" or "Progress",action=clearDetail}
    for _,choice in ipairs(data.ribbon and data.ribbon.options or {}) do
      if choice[1]=="ledger" then
        tabs[#tabs+1]={label=choice[2],action=function() data.ribbon.onPick("ledger") end}
      end
    end
  end
  orderColumns(m,ctx,crates,priced,column)
  local total=progressByLabel.Completed and progressByLabel.Completed.total or #list.rows
  tabs[crates and 1 or 2].count=total
  local function progress(n,partial)
    if not partial then return n end
    return n>0 and n.."+" or "?"
  end
  heldTab.count=progress(held,bagsUnknown)
  noQuote.count=missing
  if doneTab then doneTab.count=progress(done,unknown) end
  if s.scope=="Held" and bagsUnknown then
    m.empty="Bag counts unavailable for some orders. Choose All to see requirements."
  elseif (s.scope=="Completed" or s.scope=="Remaining") and unknown then
    m.empty="Quest history incomplete. Choose All to see requirements."
  elseif s.scope=="Priced" and not priced then
    m.empty="No complete auction quotes. Choose All to see requirements."
  elseif s.scope=="In log" and not env.log then
    m.empty="Quest log unavailable. Choose All to see requirements."
  end
  local shown=allFills and fillCount or total
  m.subtitle=heading(s.side,env,#m.rows.." of "..shown..(allFills and " fills" or crates and " crates" or " writs"))
  if s.order then sortRows(m.rows,s)
  elseif not crates then
    table.sort(m.rows,function(a,b)
      if a.craft~=b.craft then return (a.craft or "")<(b.craft or "") end
      if a.tier~=b.tier then return (a.tier or 0)<(b.tier or 0) end
      if a.threshold~=b.threshold then return (a.threshold or math.huge)<(b.threshold or math.huge) end
      if a.sortName~=b.sortName then return a.sortName<b.sortName end
      return a.key<b.key
    end)
  end
  return m
end

NS.Redesign.register("Trade",trade)
