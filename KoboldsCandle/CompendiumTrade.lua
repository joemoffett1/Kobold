-- Keep the real order builders responsible for quotes, recipes, contacts and
-- quest history. Preview side and selection belong only to this Wiki visit.
local NS = KoboldsCandleNS
local function itemInfo(id)
  return id and KoboldDB and KoboldDB.item and KoboldDB.item(id) or {}
end
local function art(id)
  return itemInfo(id).icon or {item=id}
end
local function shorten(text,n)
  if #text<=n then return text end
  return text:sub(1,n-1):gsub("[%z\1-\127\194-\244][\128-\191]*$","").."…"
end

local tiers={"Apprentice","Journeyman","Expert","Artisan"}
local trades={"Alchemy","Blacksmithing","Engineering","Leatherworking","Tailoring"}
local icons={136240,136241,136243,136247,136249}
local filters={}
local function filterBand(host,w,h,crates,s,change)
  local skin=NS.Skin
  local call=skin.call
  local pool=filters[host] or {}
  filters[host]=pool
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
    c.tip=label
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
  call(pool.title,"SetText","Writs and crates")
  if w-x>=118 then place(pool.title,host,x,0,w-x-8,h-5) else call(pool.title,"Hide") end
  for i=n+1,#pool do call(pool[i].b,"Hide") end
end

local function ingredients(r,crates,profession)
  local names={}
  local recipe=r.recipes and r.recipes[1] and r.recipes[1].recipe
  if profession then
    for _,craft in ipairs(r.recipes or {}) do
      if craft.name==profession then recipe=craft.recipe break end
    end
  end
  for _,part in ipairs(crates and r.options or recipe and recipe.materials or {}) do
    local name=part.name or itemInfo(part.item).name or ("Item "..part.item)
    names[#names+1]=part.count.." × "..name
  end
  return table.concat(names,crates and " or " or ", "),recipe
end

local function preview(box,side,chooseFill)
  if not box then return end
  local lines = {}
  for _, group in ipairs(box.groups or {}) do
    if group.title then lines[#lines+1] = {label=group.title} end
    for _, pair in ipairs(group.rows or {}) do
      local label, value = tostring(pair[1] or ""), tostring(pair[2] or "Unknown")
      local action=pair[3]
      -- Native delivery visits replace only the destination, not character progress.
      if action and action.kind=="quest" then
        action={kind="quest",id=action.id,variant="delivery:"..side}
      end
      if value=="—" then value="Unknown" end
      if label=="—" then label="No quote" end
      if label=="Quest" then value=value:gsub("^Craftsman's Writ: ","") end
      if pair.choice then
        local id=pair.choice.key
        lines[#lines+1]={label=label,action=function() chooseFill(id) end,tip="Price this fill"}
        lines[#lines+1]={label=value,action=action,tip=value}
      elseif #value>14 or #label>15 then
        lines[#lines+1]={label=label}
        lines[#lines+1]={label=value,action=action,tip=value}
      else
        lines[#lines+1]={label=label,value=value,action=action}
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

local function trade(ctx)
  local s, env = ctx.state, NS.env() or {}
  if not s.board then
    local picks=NS.Wiki.picks()
    s.board=ctx.kind=="crate" and "crates" or picks.tradeTab=="crates" and "crates" or "writs"
    s.side=(ctx.variant=="H" or ctx.variant=="A") and ctx.variant or picks.tradeSide or env.side or "A"
    s.crate=ctx.kind=="crate" and ctx.id or picks.crate
    s.writ=picks.writ
    s.scope="All"
  end
  local crates=s.board=="crates"
  local key=crates and "crate" or "writ"
  local function change(field,value)
    s[field]=value
    s.scroll=0
    ctx.refresh()
  end
  local function board(name)
    return function()
      s.scope,s.query,s.profession,s.supply,s.tier="All","",nil,nil,nil
      s.order,s.desc=nil,nil
      change("board",name)
    end
  end
  local tabs={
    {label="Writs",active=not crates,action=board("writs")},
    {label="Crates",active=crates,action=board("crates")},
  }
  -- Same trade contacts as WikiFactionData.deliveries. A preview follows
  -- the chosen faction while counts always come from the logged-in player.
  local hub=s.side=="H" and 256386 or 256390
  local contact=NS.DB and NS.DB.npc and NS.DB.npc(hub,s.side)
  if contact then
    tabs[#tabs+1]={label="Trade hub",tip=contact.name,action={kind="creature",id=hub}}
    tabs[#tabs+1]={label="Reputation",action={kind="faction",id=s.side=="H" and 2587 or 2586}}
  end
  local split=#tabs
  local function scope(label)
    local tab={label=label,active=s.scope==label,action=function()
      change("scope",s.scope==label and "All" or label)
    end}
    tabs[#tabs+1]=tab
    return tab
  end
  scope("All")
  local heldTab=scope("Held")
  local doneTab=not crates and scope("Completed")
  scope("Priced")
  tabs[#tabs+1]={label="Reset",action=function()
    s.writ,s.crate,s.fill=nil,nil,nil
    board(s.board)()
  end}
  local m={
    title="Writs and crates",icon="Interface\\Icons\\INV_Scroll_03",tabs=tabs,compactHeader=split,
    sides={selected=s.side,exclusive=true,H=function() change("side","H") end,A=function() change("side","A") end},
    filter={value=s.query or "",placeholder=crates and "Crate or material" or "Order, trade or customer",
      change=function(q) change("query",q) end},
    bandKey="trade-filters",bandHeight=31,rowHeight=ctx.small and 20 or 22,
    band=function(host,w,h) filterBand(host,w,h,crates,s,change) end,
    rows={},empty="No matching orders.",
  }
  local input={picks={tradeSide=s.side,[key]=s[key],fill=s.fill}}
  local data=NS.WikiFaction[s.board](input,s.side)
  local list=data.sections and data.sections[1]
  if not list then m.empty=data.lead or "Order data unavailable." return m end
  local held,done,unknown,bagsUnknown=0,0,false,false
  local query=string.lower(s.query or ""):match("^%s*(.-)%s*$")
  local bags={env=env}
  for _,r in ipairs(list.rows) do
    local count=NS.HubShelf.bagCount(bags,r.item)
    local have=count and count>0
    if count==nil then bagsUnknown=true end
    local complete=not crates and r.done
    if have then held=held+1 end
    if complete then done=done+1 end
    if complete==nil then unknown=true end
    local id=crates and r.item or r.quest
    local supplies,recipe=ingredients(r,crates,s.profession)
    local tags=table.concat({r.name,supplies,r.profession or "",r.customer or "",r.zone or "",r.tier or "",
      r.accepted or "",r.searchText or ""}," ")
    local tier=crates and tiers[r.source.tier] or r.tier
    local matches=(not s.tier or tier==s.tier) and (not s.profession or r.professions[s.profession])
        and (not s.supply or r.class==s.supply)
    if matches and (s.scope=="All" or s.scope=="Held" and have or s.scope=="Completed" and complete
        or s.scope=="Priced" and (r.perFavor or r.perRep)) and tags:lower():find(query,1,true) then
      local status=complete and have and "Done +" or complete and "Done" or have and "Held" or (count==nil or complete==nil) and "Unknown" or "—"
      local reward=crates and r.favor or r.rep
      local selected=s[key]==id
      local item=crates and r.item or r.wants
      local skill=recipe and (recipe.learnAt or recipe.tSkill or recipe.riRank or recipe.minRank or recipe.yellow)
      local link=recipe and recipe.spell and {kind="recipe",id=recipe.spell}
      local value=reward and "+"..reward or "—"
      local group=crates and tier or (r.profession and tier and r.profession.." · "..tier)
      local quantity=not crates and r.count and r.count>1 and (r.count.." × ") or ""
      local row={key=id,label=quantity..r.name,sortName=r.name,group=group,item=item,icon=art(item),selected=selected,
        amount=reward,threshold=skill,zone=r.zone or "",level=crates and r.source.level or nil,
        npc=r.source and r.source.npc,map=r.source and r.source.map,
        craft=r.profession,tier=r.rank,
        status=status,materials=supplies,skill=skill or "—",customer=r.customer or "—",reward=value,
        tip={quantity..r.name,(r.profession or r.class or "").."   "..(tier or ""),supplies,r.customer or "",r.zone or "",
          count==nil and "Bag counts unavailable" or "In bags: "..count,
          complete==nil and "Quest history incomplete" or "",
          complete and have and "Order held and previously handed in" or "",
          link and "Right-click to view recipe" or "Click to view order"},
        preview=link,action=function() s[key],s.fill=not selected and id or nil,nil ctx.refresh() end}
      m.rows[#m.rows+1]=row
      if selected then
        m.detail=preview(data.infobox,s.side,function(fill) s.fill=fill ctx.refresh() end)
        if m.detail and link then
          table.insert(m.detail.lines,1,{label="View recipe",tip=r.name,action=link,icon=art(item)})
        end
      end
      if crates then
        row.coin=r.coin
        local drops=crateDrops(id)
        if drops and drops[1] then
          row.drop,row.chance=sourceName(drops[1]),drops[1].chance
          row.dropLink={kind="creature",id=drops[1].id}
          if selected and m.detail then
            local lines=m.detail.lines
            lines[#lines+1]={label="Creature drops",value=#drops}
            for _,d in ipairs(drops) do
              local name=sourceName(d)
              lines[#lines+1]={label=name,value=NS.Wiki.pct(d.chance) or "Unknown",
                action={kind="creature",id=d.id},tip={name,d.label or "Drop rate unknown"}}
            end
          end
        end
      end
    end
  end
  local compact=ctx.small and m.detail
  local function column(label,width,field)
    return {label=label,width=width,active=s.order==field,desc=s.desc,tip="Sort by "..label,
      action=function()
        s.desc=s.order==field and not s.desc
        change("order",field)
      end}
  end
  local columns={column(crates and "Crate" or "Order",4.4,"sortName")}
  if not crates and not compact then columns[#columns+1]=column("Skill",1.2,"threshold") end
  if not compact or crates then columns[#columns+1]={label=crates and "Choose one fill" or "Materials",width=crates and 5 or 5.5} end
  if not crates then columns[#columns+1]=column("Customer",2.9,"customer") end
  local zone=not crates and not ctx.small and not m.detail
  if zone then columns[#columns+1]=column("Zone",2.5,"zone") end
  if crates and not compact then
    columns[#columns+1]=column("Top drop",3.8,"drop")
    columns[#columns+1]=column("Chance",1.6,"chance")
    columns[#columns+1]=column("Coin",1.4,"coin")
    columns[#columns+1]=column("Level",1.2,"level")
  end
  columns[#columns+1]=column("Status",1.5,"status")
  columns[#columns+1]=column(crates and "Favor" or "Rep",1.3,"amount")
  if zone then columns[#columns+1]={label="Reward",width=2.2} end
  m.columns=columns
  for _,row in ipairs(m.rows) do
    local cells={}
    if not crates and not compact then cells[#cells+1]=row.skill end
    if not compact or crates then
      local cap=compact and 26 or crates and 38 or ctx.small and 49 or m.detail and 44 or 56
      cells[#cells+1]=row.materials~="" and shorten(row.materials,cap) or "—"
    end
    if not crates then
      cells[#cells+1]=shorten(row.customer,26)
      row.cellActions={}
      if row.npc then row.cellActions[#cells]={kind="creature",id=row.npc} end
    end
    if zone then
      cells[#cells+1]=row.zone
      if row.map then row.cellActions[#cells]={kind="place",id=row.map} end
    end
    if crates and not compact then
      cells[#cells+1]=shorten(row.drop or "—",ctx.small and 21 or 26)
      if row.dropLink then row.cellActions={[#cells]=row.dropLink} end
      cells[#cells+1]=NS.Wiki.pct(row.chance) or "—"
      cells[#cells+1]=NS.Wiki.money(row.coin) or "—"
      cells[#cells+1]=row.level or "—"
    end
    cells[#cells+1]=row.status
    cells[#cells+1]=row.reward
    if zone then
      local q=NS.DB and NS.DB.quest and NS.DB.quest(row.key,s.side)
      local rewards=q and q.reward and q.reward.items
      local id=rewards and rewards[1] and rewards[1][1]
      cells[#cells+1]=id and (itemInfo(id).name or "Reward")..(#rewards>1 and " +"..(#rewards-1) or "") or "—"
      if id then row.cellActions[#cells]={kind="item",id=id} end
    end
    row.cells=cells
  end
  tabs[crates and 2 or 1].count=#list.rows
  local function progress(n,partial)
    if not partial then return n end
    return n>0 and n.."+" or "?"
  end
  heldTab.count=progress(held,bagsUnknown)
  if doneTab then doneTab.count=progress(done,unknown) end
  if s.scope=="Held" and bagsUnknown then
    m.empty="Bag counts unavailable for some orders. Choose All to see requirements."
  elseif s.scope=="Completed" and unknown then
    m.empty="Quest history incomplete. Choose All to see requirements."
  end
  m.subtitle=#m.rows.." of "..#list.rows.." orders"
  if bagsUnknown then m.subtitle=m.subtitle.." · Bags unknown" end
  if unknown then m.subtitle=m.subtitle.." · Partial history" end
  if s.order then
    table.sort(m.rows,function(a,b)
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
    return m
  end
  -- Studio groups the unfiltered board by craft, then tier and required skill.
  if not crates then
    table.sort(m.rows,function(a,b)
      if a.craft~=b.craft then return (a.craft or "")<(b.craft or "") end
      if a.tier~=b.tier then return (a.tier or 0)<(b.tier or 0) end
      if a.threshold~=b.threshold then return (a.threshold or 0)<(b.threshold or 0) end
      if a.sortName~=b.sortName then return a.sortName<b.sortName end
      return a.key<b.key
    end)
  end
  -- Keep the first order directly selectable. Put its heading in the column
  -- header and insert separators at subsequent native profession/tier breaks.
  local grouped,last={},nil
  for _,row in ipairs(m.rows) do
    if row.group and row.group~=last then
      if not last then columns[1].label=shorten(row.group,28)
      else
        grouped[#grouped+1]={label=row.group,key="group:"..row.key,colour={1,.81,.46}}
      end
      last=row.group
    end
    grouped[#grouped+1]=row
  end
  m.rows=grouped
  return m
end

NS.Redesign.register("Trade",trade)
