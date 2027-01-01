-- PvP keeps the live, asynchronous WikiPvp readers and their per-visit filters.
local NS = KoboldsCandleNS
local ItemActions=NS.CompendiumItemActions
local function itemIcon(id)
  local db=rawget(_G,"KoboldDB")
  local it=db and db.item and db.item(id)
  if not (it and it.icon) then
    local items=db and db.part and db.part("Items")
    it=items and items.item(id)
  end
  return it and it.icon or {item=id}
end
local function facts(lines)
  local byLabel = {}
  for _, group in ipairs(lines or {}) do
    for _, fact in ipairs(group) do
      byLabel[fact.label] = fact.value
    end
  end
  return byLabel
end

local function line(out, f)
  local value = f.value or "Unknown"
  if f.link and f.link.kind=="faction" then
    out[#out+1]={label=value,tip=f.label.." · "..value,action=f.link}
    return
  end
  if f.link or #value > 15 then
    out[#out+1] = {label=f.label, tip=value}
    out[#out+1] = {label=value, action=f.link, tip=value}
  else
    out[#out+1] = {label=f.label, value=value}
  end
end

local function details(m, v)
  local lines = {}
  for _, group in ipairs(m.facts or {}) do
    for _, f in ipairs(group) do line(lines,f) end
  end
  local box = m.infobox or {}
  -- Personal limits come first, then linked factions and the complete bracket list.
  local function personal(f) return f.label=="Your bracket" or f.label=="Players" end
  for _,group in ipairs(box.groups or {}) do
    for _,f in ipairs(group.rows or {}) do
      if personal(f) then line(lines,f) end
    end
  end
  for _, group in ipairs(box.groups or {}) do
    if group.title=="Factions" then
      for _, f in ipairs(group.rows or {}) do line(lines,f) end
    end
  end
  for _, group in ipairs(box.groups or {}) do
    if group.title~="Factions" then
      for _,f in ipairs(group.rows or {}) do if not personal(f) then line(lines,f) end end
    end
  end
  if #lines > 0 then
    v.detail = {title=box.title or (#(m.facts or {})>0 and "Your honor" or "Match details"),
      lines=lines, map=box.picture}
  end
end

local function cards(ctx,v)
  local m = ctx.model
  v.columns = {{label="Battleground",width=3.8},{label="Levels",width=1.4},
    {label="Players",width=2},{label="Marks",width=1.3},{label="Quests",width=1.3}}
  local lists = {}
  for _, s in ipairs(m.sections or {}) do
    if s.kind=="list" then lists[#lists+1]=s end
  end
  local needle=(ctx.state.query or ""):lower()
  v.filter={value=ctx.state.query or "",placeholder="Battleground, mark or battlemaster",change=function(q)
    ctx.state.query,ctx.state.scroll=q,0
    ctx.refresh()
  end}
  local function add(r)
    if (r.label.." "..(r.tip or "")):lower():find(needle,1,true) then v.rows[#v.rows+1]=r end
  end
  for _,s in ipairs(m.sections or {}) do
    if s.titleLink and s.titleLink.kind=="battleground" then
      local f=facts(s.facts)
      local tip=s.title.."\n"..(f.Factions or "Factions unknown").."\n"..(f.Standing or "Standing unknown")
      add({label=s.title, action=s.titleLink,tip=tip,
        cells={f.Levels or "—", f.Players or "—", f.Marks or "—", f.Quests or "—"}})
    end
  end
  for _,s in ipairs(lists) do
    local start=#v.rows
    for _,r in ipairs(s.rows or {}) do
      local row=NS.CompendiumModel.row(s,r)
      row.tip=row.label.."\n"..table.concat(row.cells," · ")
      row.cells={"",r.zone or (r.b and r.b.name) or "",r.held or "",""}
      add(row)
    end
    if needle=="" and start<#v.rows then
      table.insert(v.rows,start+1,{label=s.title,selected=true,cells={"",s.rows[1].zone and "Location" or "Battleground"}})
    end
  end
  if needle~="" then v.empty="No matches. Clear the search to see all battlegrounds." end
end

-- The shared shell provides one edit box. Selecting a bound temporarily makes it
-- the level field. All values remain in the native visit's reward filter record.
local fields={slotName="Slot",rank="Standing",lo="Min level",hi="Max level",category="Category",
  factionName="Faction",itemType="Type",stat="Stat"}
local function filters(ctx,v,bar,change)
  local state,a=ctx.state,bar.values
  local function show(field)
    state.rewardField=field
    ctx.refresh()
  end
  local active=state.rewardField
  v.tabs[#v.tabs+1]={label="Filters",active=active~=nil,action=function()
    if active then show(nil) else show("menu") end
  end}
  if not active then return end
  local lines={}
  v.detail={title="Reward filters",lines=lines}
  local choices
  for _,c in ipairs(bar.controls) do
    if c.key==active then choices=c.options end
  end
  if choices then
    lines[1]={label="‹ All filters",action=function() show("menu") end}
    for _,option in ipairs(choices) do
      local key=option.key
      lines[#lines+1]={label=option.label,selected=key==(a[active] or ""),action=function()
        state.rewardField="menu"
        change(active,key)
      end}
    end
    return
  end
  if active=="lo" or active=="hi" then
    v.filter={value=a[active] or "",placeholder=fields[active].." · enter a number",
      change=function(value) change(active,value) end}
    v.detail.title=fields[active].." · use box above"
  end
  for _,c in ipairs(bar.controls) do
    local field=c.key
    if fields[field] then
      local value=a[field]
      if not value or value=="" then value="Any" end
      lines[#lines+1]={label=fields[field],value=value,tip=fields[field].." · "..value,
        selected=field==active, action=function() show(field) end}
    end
  end
  lines[#lines+1]={label="Done",action=function() show(nil) end}
end

local function controls(ctx,v,bar,goods)
  if not bar then return end
  local a=bar.values or {}
  local function change(k,x)
    ctx.state.scroll=0
    bar.change(k,x)
  end
  v.sides=NS.CompendiumShell.sides(a.side=="all" and "both" or a.side,function(x)
    change("side",x=="both" and "all" or x)
  end)
  v.filter={value=a.q or "",placeholder="Search this list",change=function(q) change("q",q) end}
  if goods then filters(ctx,v,bar,change) end
  for _,c in ipairs(bar.controls or {}) do
    if c.key=="seller" and not ctx.state.rewardField then
      for _,option in ipairs(c.options) do
        local key=option.key
        v.detail=v.detail or {title="Vendors",lines={}}
        v.detail.lines[#v.detail.lines+1]={label=option.label,selected=key==a.seller,
          action=function() change("seller",key) end}
      end
    elseif c.key=="reset" then
      v.tabs[#v.tabs+1]={label="Reset",action=function() ctx.state.rewardField=nil change("reset") end}
    end
  end
end

local function listing(ctx,v,s)
  v.empty=s.loading and "Loading…" or s.empty or v.empty
  local goods=s.key=="pvpGoods"
  local people=s.key=="people"
  local priceText
  if goods then
    -- Use the same bundle quantity and price as the seller's tooltip.
    for _,col in ipairs(s.columns or {}) do
      if col.key=="price" then priceText=col.text break end
    end
    v.columns={{label="Reward",width=3.6},{label="Level",width=1},{label="Standing",width=1.6},{label="Price",width=1.8}}
  elseif people then
    v.columns={{label="Name",width=3},{label="Side",width=1.4},{label="Role",width=2},{label="Zone",width=2}}
  else
    v.columns={{label="Quest",width=4.9},{label="Level",width=1},{label="Side",width=1.1},{label="Given by",width=2.4}}
  end
  local seen={}
  for _, r in ipairs(s.rows or {}) do
    local row=NS.CompendiumModel.row(s,r)
    if goods then
      row.icon,row.item=itemIcon(r.item),r.item
      row.tip=row.label.."\n"..(row.tip or "")
      row.label=r.name or row.label
      local price=r.price and (priceText and priceText(r) or NS.Wiki.money(r.price))
      row.cells={r.reqLevel or "—",r.rank or "—",price or "—"}
      if r.faction and r.rank then row.cellActions={[2]={kind="faction",id=r.faction}} end
      if r.faction and r.factionName and not seen[r.faction] and ctx.kind=="pvp" then
        seen[r.faction]=true
        v.detail=v.detail or {title="Factions",lines={}}
        table.insert(v.detail.lines,{label=r.factionName,action={kind="faction",id=r.faction}})
      end
    elseif people then
      row.tip=row.label.."\n"..table.concat(row.cells," · ")
      row.label=r.name or row.label
      if ctx.small and row.cells[2] then row.cells[2]=row.cells[2]:gsub("gives (%d+) quests?","%1 quests") end
      if r.zones and r.zones:find(",") then
        row.cells[3]=r.zones:match("^[^,]+").." +"
      end
    else
      local giver=r.giverName or "—"
      row.tip=row.label..(row.tip and "\n"..row.tip or " · "..giver)
      if ctx.small then
        row.label=row.label:gsub(" %(choice, part (%d+) of (%d+), level %d+%)"," · %1/%2 *")
          :gsub(" %(part (%d+) of (%d+), level %d+%)"," · %1/%2"):gsub(" %(level %d+%)","")
        giver=giver:gsub("^Alliance Brigadier General$","Brigadier General")
      end
      row.cells={r.level or "—",NS.WikiPvpData.SIDE_WORD[r.side] or "Both",giver}
      if r.giver and r.giverName then row.cellActions={[3]={kind="creature",id=r.giver}} end
    end
    v.rows[#v.rows+1]=row
  end
  if goods then
    if ctx.kind=="pvp" then v.title="PvP · Faction rewards" end
    v.subtitle="Faction standing and base prices · Mark costs unknown"
  end
  controls(ctx,v,s.toolbar,goods)
end

-- Build 71542 ItemSparse.csv. All 449 nonzero RequiredPVPRank records, sorted
-- by ID. Use the same 5..18 -> 1..14 conversion as WikiPvp.read. This is an
-- item condition. Neither a zero nor the title in a name proves vendor access.
local itemRanks={
  [12584]=14,[15196]=1,[15197]=1,[15198]=6,[15199]=6,[15200]=4,[16315]=5,[16335]=4,
  [16336]=5,[16337]=5,[16338]=7,[16339]=11,[16341]=3,[16342]=3,[16343]=7,[16344]=11,
  [16345]=14,[16367]=8,[16369]=7,[16370]=8,[16391]=7,[16392]=7,[16393]=7,[16394]=8,
  [16395]=8,[16396]=7,[16397]=7,[16398]=8,[16399]=8,[16400]=8,[16401]=7,[16402]=8,
  [16403]=7,[16404]=8,[16405]=7,[16406]=7,[16407]=8,[16409]=7,[16410]=7,[16411]=8,
  [16412]=8,[16413]=8,[16414]=8,[16415]=10,[16416]=10,[16417]=8,[16418]=10,[16419]=8,
  [16420]=10,[16421]=8,[16422]=8,[16423]=10,[16424]=10,[16425]=8,[16426]=8,[16427]=10,
  [16428]=10,[16429]=10,[16430]=8,[16431]=8,[16432]=10,[16433]=8,[16434]=10,[16435]=8,
  [16436]=10,[16437]=12,[16438]=12,[16439]=12,[16440]=12,[16441]=13,[16442]=12,[16443]=13,
  [16444]=13,[16445]=12,[16446]=12,[16447]=12,[16448]=12,[16449]=13,[16450]=12,[16451]=13,
  [16452]=13,[16453]=13,[16454]=12,[16455]=13,[16456]=12,[16457]=13,[16458]=12,[16459]=12,
  [16460]=12,[16461]=12,[16462]=12,[16463]=12,[16464]=12,[16465]=13,[16466]=13,[16467]=12,
  [16468]=13,[16469]=12,[16470]=12,[16471]=12,[16472]=12,[16473]=13,[16474]=13,[16475]=12,
  [16476]=13,[16477]=13,[16478]=13,[16479]=12,[16480]=13,[16481]=12,[16482]=12,[16483]=12,
  [16484]=12,[16485]=7,[16486]=5,[16487]=7,[16488]=8,[16489]=10,[16490]=8,[16491]=8,
  [16492]=10,[16493]=8,[16494]=7,[16495]=8,[16496]=7,[16497]=5,[16498]=7,[16499]=7,
  [16500]=8,[16501]=10,[16502]=8,[16503]=10,[16504]=8,[16505]=8,[16506]=10,[16507]=10,
  [16508]=8,[16509]=7,[16510]=7,[16511]=8,[16512]=8,[16513]=8,[16514]=10,[16515]=8,
  [16516]=10,[16517]=8,[16518]=7,[16519]=7,[16520]=8,[16521]=10,[16522]=8,[16523]=8,
  [16524]=10,[16525]=8,[16527]=8,[16528]=10,[16529]=8,[16530]=7,[16531]=7,[16532]=5,
  [16533]=13,[16534]=12,[16535]=13,[16536]=13,[16537]=12,[16538]=12,[16539]=12,[16540]=12,
  [16541]=13,[16542]=13,[16543]=12,[16544]=13,[16545]=12,[16546]=12,[16547]=12,[16548]=12,
  [16549]=13,[16550]=13,[16551]=13,[16552]=12,[16553]=12,[16554]=12,[16555]=12,[16556]=12,
  [16557]=12,[16558]=12,[16559]=12,[16560]=12,[16561]=13,[16562]=13,[16563]=13,[16564]=12,
  [16565]=13,[16566]=13,[16567]=12,[16568]=13,[16569]=12,[16570]=12,[16571]=12,[16572]=12,
  [16573]=12,[16574]=12,[16575]=12,[16576]=12,[16577]=13,[16578]=13,[16579]=12,[16580]=13,
  [17562]=7,[17563]=8,[17564]=7,[17565]=8,[17566]=10,[17567]=8,[17568]=8,[17569]=10,
  [17570]=10,[17571]=8,[17572]=8,[17573]=10,[17574]=8,[17575]=8,[17576]=7,[17577]=7,
  [17578]=13,[17579]=12,[17580]=13,[17581]=13,[17582]=12,[17583]=12,[17584]=12,[17585]=12,
  [17586]=12,[17587]=12,[17588]=12,[17589]=12,[17590]=13,[17591]=13,[17592]=13,[17593]=12,
  [17594]=7,[17595]=8,[17596]=7,[17597]=8,[17598]=10,[17599]=8,[17600]=8,[17601]=10,
  [17602]=13,[17603]=12,[17604]=13,[17605]=13,[17606]=12,[17607]=12,[17608]=12,[17609]=12,
  [17610]=10,[17611]=8,[17612]=8,[17613]=10,[17614]=8,[17615]=8,[17616]=7,[17617]=7,
  [17618]=12,[17619]=12,[17620]=12,[17621]=12,[17622]=13,[17623]=13,[17624]=13,[17625]=12,
  [18427]=3,[18428]=4,[18429]=5,[18430]=5,[18432]=5,[18434]=5,[18435]=5,[18436]=5,
  [18437]=5,[18440]=3,[18441]=3,[18442]=4,[18443]=4,[18444]=4,[18445]=5,[18447]=5,
  [18448]=5,[18449]=5,[18452]=5,[18453]=5,[18454]=5,[18455]=5,[18456]=5,[18457]=5,
  [18461]=3,[18825]=14,[18826]=14,[18827]=14,[18828]=14,[18830]=14,[18831]=14,[18833]=14,
  [18834]=2,[18835]=14,[18836]=14,[18837]=14,[18838]=14,[18840]=14,[18843]=14,[18844]=14,
  [18845]=2,[18846]=2,[18847]=14,[18848]=14,[18849]=2,[18850]=2,[18851]=2,[18852]=2,
  [18853]=2,[18854]=2,[18855]=14,[18856]=2,[18857]=2,[18858]=2,[18859]=2,[18860]=14,
  [18862]=2,[18863]=2,[18864]=2,[18865]=14,[18866]=14,[18867]=14,[18868]=14,[18869]=14,
  [18871]=14,[18873]=14,[18874]=14,[18876]=14,[18877]=14,[22843]=7,[22852]=7,[22855]=7,
  [22856]=7,[22857]=7,[22858]=7,[22859]=7,[22860]=7,[22862]=7,[22863]=7,[22864]=7,
  [22865]=7,[22867]=7,[22868]=7,[22869]=7,[22870]=7,[22872]=8,[22873]=8,[22874]=8,
  [22875]=8,[22876]=8,[22877]=8,[22878]=8,[22879]=8,[22880]=8,[22881]=8,[22882]=8,
  [22883]=8,[22884]=8,[22885]=8,[22886]=8,[22887]=8,[23243]=10,[23244]=10,[23251]=10,
  [23252]=10,[23253]=10,[23254]=10,[23255]=10,[23256]=10,[23257]=10,[23258]=10,[23259]=10,
  [23260]=10,[23261]=10,[23262]=10,[23263]=10,[23264]=10,[23272]=8,[23273]=8,[23274]=7,
  [23275]=7,[23276]=10,[23277]=10,[23278]=7,[23279]=7,[23280]=7,[23281]=7,[23282]=7,
  [23283]=7,[23284]=7,[23285]=7,[23286]=7,[23287]=7,[23288]=7,[23289]=7,[23290]=7,
  [23291]=7,[23292]=8,[23293]=8,[23294]=8,[23295]=8,[23296]=8,[23297]=8,[23298]=8,
  [23299]=8,[23300]=8,[23301]=8,[23302]=8,[23303]=8,[23304]=8,[23305]=8,[23306]=10,
  [23307]=10,[23308]=10,[23309]=10,[23310]=10,[23311]=10,[23312]=10,[23313]=10,[23314]=10,
  [23315]=10,[23316]=10,[23317]=10,[23318]=10,[23319]=10,[23451]=14,[23452]=14,[23453]=14,
  [23454]=14,[23455]=14,[23456]=14,[23464]=14,[23465]=14,[23466]=14,[23467]=14,[23468]=14,
  [23469]=14,
}

-- The seven quartermasters and title masks correspond to pvp-and-writs/tools/extract.py.
-- Knight-Captain is mask 35, between Knight-Lieutenant and Knight-Champion.
NS.CompendiumRankItems=itemRanks
local sellers={H={12792,14581,12799,12793},A={12777,12782,12805}}
NS.CompendiumRankSide={}
for side,ids in pairs(sellers) do
  for _,id in ipairs(ids) do NS.CompendiumRankSide[id]=side end
end
local function ranks(side)
  local titles={}
  for _,t in ipairs(NS.WikiPvpData.titles() or {}) do
    local k=t.mask
    if side=="H" and k>=21 and k<=34 then titles[k-20]=t.name
    elseif side=="A" then
      if k==35 then titles[8]=t.name
      elseif k>=8 and k<=20 then titles[k<15 and k-7 or k-6]=t.name end
    end
  end
  return titles
end

local function rankGoods(ctx,v,side,titles)
  local db=rawget(_G,"KoboldDB")
  local C=db and db.part("Compendium")
  local I=db and db.part("Items")
  local state=ctx.state
  local query=(state.query or ""):lower()
  v.columns={{label="Name",width=4},{label="Slot",width=1.6},{label="Level",width=1},{label="Base price",width=1.8}}
  if not ctx.small then
    v.columns[5]={label="Sold by",width=2.45}
    v.columns[6]={label="Place",width=1.8}
  end
  local env=NS.env()
  v.rows={}
  v.rowHeight=ctx.small and 21 or 25
  local picked
  if not (C and C.sellsBy and I and I.item) then
    v.empty="Load the Items and Compendium packs to browse rank vendors."
    return
  end
  local function selectRow(r)
    local key=r.key
    if state.pick==key then ctx.activate({kind="item",id=r.item})
    else state.pick=key ctx.refresh() end
  end
  local classNames={}
  if NS.WikiClassData then
    for _,c in ipairs(NS.WikiClassData.classes()) do classNames[c.id]=c.name end
  end
  for _,npc in ipairs(sellers[side]) do
    local seller=NS.DB.npc(npc) or C.creature(npc)
    local seen={}
    if seller and not NS.Wiki.hidden("creature",npc) then
      local map=seller.map and env.mapInfo and env.mapInfo(seller.map)
      local zone=map and map.name
      local location=zone and {kind="place",id=seller.map}
      local contact={kind="creature",id=npc}
      for _,sale in ipairs(C.sellsBy(npc) or {}) do
        local id=sale.item
        local it=not seen[id] and I.item(id)
        seen[id]=true
        if it and it.name and not NS.Wiki.hidden("item",id) then
          local named=15
          for i=1,14 do
            local title=titles[i]
            if title and it.name:find(title.."'s ",1,true) and (not titles[named] or #title>#titles[named]) then named=i end
          end
          local required=itemRanks[id]
          local rank=required or named
          local slot=NS.WikiItem.SLOT[it.slot] or "—"
          local vendor=seller.name or ("NPC "..npc)
          local classes={}
          for _,cid in ipairs(it.classes or {}) do
            if classNames[cid] then classes[#classes+1]=classNames[cid] end
          end
          local class=table.concat(classes,", ")
          local keywords=it.name.." "..slot.." "..vendor.." "..(zone or "").." "..(titles[rank] or "").." "..id.." "..class
          if (not state.rank or state.rank==rank) and keywords:lower():find(query,1,true) then
            local price=it.buy and it.buy>0 and NS.Wiki.money(it.buy) or "—"
            local r={key=npc.."/"..id,label=it.name,icon=it.icon or itemIcon(id),item=id,npc=npc,vendor=vendor,
              rank=rank,requiredRank=required,namedRank=titles[named],class=class,
              cells={slot,it.required_level and it.required_level>0 and it.required_level or "—",price},
              itemNote=vendor,tip={it.name.." · "..vendor,required and ("Item rank "..required.." · "..(titles[rank] or "")) or "Item rank unknown",
                "Right-click to open item"},preview={kind="item",id=id}}
            r.zone,r.location=zone,location
            if not ctx.small then
              r.cells[4],r.cells[5]=vendor,zone or "—"
              r.cellActions={[4]=contact,[5]=location}
            end
            if it.quality then r.colour={NS.Skin.qualityColour(it.quality)} end
            r.action=function() selectRow(r) end
            v.rows[#v.rows+1]=r
            if r.key==state.pick then picked=r end
          end
        end
      end
    end
  end
  table.sort(v.rows,function(a,b)
    if a.rank~=b.rank then return a.rank<b.rank end
    if a.label~=b.label then return a.label<b.label end
    return a.key<b.key
  end)
  v.empty="No matching goods. Select the rank again to clear it."
  picked=picked or v.rows[1]
  local lines={}
  if picked then
    picked.selected=true
    table.insert(lines,1,{label="Open item",action={kind="item",id=picked.item}})
    local req=picked.requiredRank
    lines[#lines+1]={label="Required PvP rank",value=req and tostring(req) or "Unknown",
      tip=req and "Item requirement from the client. Vendor restrictions may differ."
        or "No rank recorded on this item. A title in its name only helps group the list."}
    if req and titles[req] then lines[#lines+1]={label=titles[req]}
    elseif picked.namedRank then lines[#lines+1]={label="Named for",value=picked.namedRank} end
    lines[#lines+1]={label="Vendor conditions",value="Unknown",tip="Additional rank requirements and mark costs are unverified."}
    lines[#lines+1]={label="Required level",value=picked.cells[2]}
    if picked.class~="" then line(lines,{label="Class",value=picked.class}) end
    lines[#lines+1]={label="Base price",value=picked.cells[3]}
    lines[#lines+1]={label=picked.vendor,action={kind="creature",id=picked.npc}}
    if picked.location then lines[#lines+1]={label=picked.zone,action=picked.location} end
    local data=NS.CompendiumItemsData
    local stats=data and data.fixed[picked.item]
    if stats then
      for _,stat in ipairs(NS.CompendiumItems.stats) do
        local value=stats[stat[1]]
        if value and value~=0 then lines[#lines+1]={label=stat[2],value=string.format("%+d",value)} end
      end
    end
    if NS.CompendiumItems and NS.CompendiumItems.against then NS.CompendiumItems.against(lines,picked.item) end
  end
  v.detail={title=picked and picked.label or "Rank goods",icon=picked and picked.icon,lines=lines,
    item=picked and picked.item,itemAction=picked and lines[1].action,itemNote=picked and picked.vendor}
  v.filter.placeholder="Item, ID, class, title, slot or vendor"
  v.subtitle=(titles[state.rank] or "All ranks").." · "..#v.rows.." listings · Item rank or name"
end

local function place(f,p,x,y,w,h)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
  f:SetSize(math.max(1,w),math.max(1,h))
  f:Show()
end
-- Client 71542 ManifestInterfaceData and UiMapArtTile. Darkspear has no
-- matching illustration in the reference, so keep its plain panel.
local scenes={["Warsong Gulch"]=131883,["Arathi Basin"]=131820}
local function fieldArt(r,title,w,h)
  local scene=scenes[title]
  if scene then
    r.pic:SetTexture(scene)
    r.pic:SetAlpha(.38)
    local center=title=="Warsong Gulch" and .4375 or .465
    local half=math.min(.21,.88*1024*h/(1536*w))
    r.pic:SetTexCoord(.06,.94,center-half,center+half)
    place(r.pic,r.b,1,1,w,h)
  elseif title=="Alterac Valley" then
    -- Middle pair of tiles on row 1 of art 1273, cropped without stretching.
    r.east=r.east or r.b:CreateTexture(nil,"BORDER")
    local left=math.floor(w/2)
    local high=math.min(.97,2*h/w)
    for i=1,2 do
      local tex=i==1 and r.pic or r.east
      tex:SetTexture(270328+i)
      tex:SetAlpha(.42)
      tex:SetTexCoord(0,1,.03,.03+high)
      place(tex,r.b,i==1 and 1 or left+1,1,i==1 and left or w-left,h)
    end
  end
end
-- Rank goods and the battleground directory share the "bgs" reader.
-- Select the local view before the reader repaints, even from Rewards.
local function hubTabs(ctx)
  local state=ctx.state
  if ctx.model.tab=="rewards" then state.browse=false
  elseif state.browse==nil then state.browse=ctx.tab~="bgs" and ctx.variant~="bgs" end
  local function selectTab(key)
    local browse=key=="ranks"
    state.browse,state.query,state.scroll=browse,nil,0
    state.rank,state.pick,state.rewardField=nil,nil,nil
    if not browse then state.vendorSide=nil end
    local reader=browse and "bgs" or key
    if ctx.tab==reader then return ctx.refresh() end
    return NS.Wiki.setTab(reader)
  end
  local tabs={{label="Rank goods",active=state.browse,action=function() return selectTab("ranks") end}}
  for _,t in ipairs(ctx.model.tabs or {}) do
    local key=t.key
    tabs[#tabs+1]={label=t.label,active=t.cur and not state.browse,action=function() return selectTab(key) end}
  end
  return tabs
end

local function progressBand(ctx,v)
  local state=ctx.state
  local info=facts(ctx.model.facts)
  local rank=tonumber((info.Rank or ""):match("^(%d+)"))
  local playerSide=NS.env().side=="A" and "A" or "H"
  local side=state.browse~=false and state.vendorSide or playerSide
  local titles=ranks(side)
  local fields={}
  for _,s in ipairs(ctx.model.sections or {}) do
    if s.titleLink and s.titleLink.kind=="battleground" then fields[#fields+1]=s end
  end
  local function choose(i)
    state.browse=true
    state.rank=i~=state.rank and i or nil
    state.pick,state.query,state.scroll=nil,nil,0
    ctx.refresh()
  end
  if state.browse then
    local function switch(nextSide)
      if nextSide==side then return end
      state.vendorSide=nextSide
      state.pick,state.query,state.scroll=nil,nil,0
      ctx.refresh()
    end
    v.sides={selected=side,exclusive=true,H=function() switch("H") end,A=function() switch("A") end}
    rankGoods(ctx,v,side,titles)
  end
  if #fields==0 then return end
  table.sort(fields,function(a,b)
    local function low(x) return tonumber((facts(x.facts).Levels or ""):match("%d+")) or 100 end
    if low(a)==low(b) then return a.title<b.title end
    return low(a)<low(b)
  end)
  v.bandHeight=ctx.small and 123 or 153
  v.bandKey="honor"
  v.band=function(host,w,h)
    local S=NS.Skin
    local gold,muted={1,.84,.51},{.78,.69,.55}
    local n=0
    local pool=rawget(host,"ranks") or {}
    host.ranks=pool
    local function box(x,y,bw,bh,action,tip,selected)
      n=n+1
      local r=pool[n]
      if not r then
        local b=CreateFrame("Button",nil,host)
        r={b=b,back=S.rect(b,{.14,.11,.08}),pic=b:CreateTexture(nil,"BORDER"),
          title=S.text(b,"pgBody"),text=S.text(b,"pgNote"),meter=S.rect(b,gold,"ARTWORK")}
        pool[n]=r
        S.edge(b,{.28,.22,.16})
        r.back:SetAllPoints(b)
        S.rect(b,gold,"HIGHLIGHT",0,.12):SetAllPoints(b)
        b:SetScript("OnEnter",function() S.tipShow(b,{r.tip}) end)
        b:SetScript("OnLeave",function() S.tipHide() end)
        b:SetScript("OnClick",function() S.tipHide() if r.run then r.run() end end)
      end
      place(r.b,host,x,y,bw,bh)
      r.tip,r.run=tip,action
      S.fill(r.back,selected and {.24,.18,.10} or {.085,.073,.065})
      r.pic:Hide() r.title:Hide() r.text:Hide() r.meter:Hide()
      if r.east then r.east:Hide() end
      if r.access then r.access:Hide() end
      if r.entrance then r.entrance:Hide() end
      if r.marks then r.marks:Hide() end
      if r.markIcon then r.markIcon:Hide() end
      for _,link in pairs(r.links or {}) do
        ItemActions.bind(link.b,nil)
        link.b:Hide()
        link.target=nil
      end
      return r
    end
    -- Nested targets leave the title and unused card surface as the match link.
    local function shortcut(r,key,x,y,width,target,tip)
      r.links=r.links or {}
      local link=r.links[key]
      if not link then
        local b=CreateFrame("Button",nil,r.b)
        link={b=b}
        r.links[key]=link
        S.rect(b,gold,"HIGHLIGHT",0,.17):SetAllPoints(b)
        local function follow()
          if not ItemActions.leave(b) then S.tipHide() end
          if link.target then link.activate(link.target) end
        end
        if key=="mark" then ItemActions.target(b,follow)
        else
          b:SetScript("OnEnter",function() S.tipShow(b,{link.tip}) end)
          b:SetScript("OnLeave",function() S.tipHide() end)
          b:SetScript("OnClick",follow)
        end
      end
      link.target,link.tip,link.activate=target,tip,ctx.activate
      if key=="mark" then ItemActions.bind(link.b,target.id,tip) end
      place(link.b,r.b,x,y,width,17)
    end
    local function text(r,k,value,x,y,tw,th,color,align)
      local fs=r[k]
      place(fs,r.b,x,y,tw,th)
      S.ink(fs,color or gold)
      fs:SetJustifyH(align or "LEFT")
      fs:SetText(value)
    end
    local floor=math.floor
    local bh=floor(h*.53)
    local left=ctx.small and 223 or 292
    local hero=box(0,0,left-3,bh,function() choose(nil) end,"Browse all rank vendors")
    text(hero,"title",info.Title or "Rank unknown",9,3,left-18,20)
    text(hero,"text","HK "..(info["Honorable kills"] or "—").."   Honor "..(info["Honor this week"] or "—").."   RP "..(info["Rank points"] or "—"),9,25,left-16,19,muted)
    local percent=tonumber((info.Progress or ""):match("(%d+)%%"))
    if percent and percent>0 then place(hero.meter,hero.b,8,bh-10,(left-19)*percent/100,4) end
    local step=(w-left)/14
    for i=1,14 do
      local x=left+floor((i-1)*step)
      local rw=left+floor(i*step)-x-1
      local r=box(x,0,rw,bh,function() choose(i) end,(titles[i] or "Rank "..i).." · Browse by item rank or name",state.rank==i or (not state.rank and i==rank))
      local sz=math.min(rw-5,bh-24,38)
      r.pic:SetTexture(136765+i)
      r.pic:SetAlpha((not rank or rank>=i or state.rank==i) and 1 or .55)
      place(r.pic,r.b,floor((rw-sz)/2),4,sz,sz)
      text(r,"text",tostring(i),0,bh-20,rw,18,rank==i and gold or muted,"CENTER")
    end
    local width=w/#fields
    for i,s in ipairs(fields) do
      local f=facts(s.facts)
      local data=NS.WikiPvpData
      local bg=data.find(s.titleLink.id)
      local r=box(floor((i-1)*width),bh+5,floor(width)-4,h-bh-11,function() ctx.activate(s.titleLink) end,s.title.." · "..(f.Players or "—"))
      fieldArt(r,s.title,floor(width)-6,h-bh-13)
      text(r,"title",s.title.."   "..(f.Levels or ""),8,1,width-20,18)
      if not ctx.small then
        r.access=r.access or S.text(r.b,"pgNote")
        text(r,"access",f.Players or "—",8,18,width-20,16,muted)
        local way,map=data.wayIn(bg)
        if f["Way in"] then
          local offset=floor((r.access:GetStringWidth() or 88)+18)
          r.entrance=r.entrance or S.text(r.b,"pgNote")
          text(r,"entrance",f["Way in"],offset,18,width-offset-12,16,map and {.54,.79,1} or muted)
          if map then shortcut(r,"entrance",offset,18,width-offset-12,{kind="place",id=map},way) end
        end
      end
      local rep=f.Standing or "Unknown"
      local marks=f.Marks and f.Marks:gsub(" held$","") or "—"
      local y=ctx.small and 21 or 34
      local st=bg and data.gather(bg)
      local mine
      for _,fac in ipairs(st and st.factions or {}) do if fac.side==playerSide then mine=fac break end end
      local label=rep:match("^[^,]+") or rep
      local markWidth=bg and bg.mark and 64 or 0
      if mine then
        if not ctx.small then label=mine.name.." · "..label end
        shortcut(r,"faction",6,y,width-markWidth-17,{kind="faction",id=mine.id},mine.name.." · "..rep)
      end
      text(r,"text",label,8,y,width-markWidth-20,16,mine and {.54,.79,1} or muted)
      if markWidth>0 then
        r.marks=r.marks or S.text(r.b,"pgNote")
        local icon=itemIcon(bg.mark)
        if type(icon)=="table" then icon=nil end
        if icon then
          r.markIcon=r.markIcon or r.b:CreateTexture(nil,"ARTWORK")
          r.markIcon:SetTexture(icon)
          place(r.markIcon,r.b,width-74,y,16,16)
        end
        text(r,"marks",icon and marks or marks.." marks",width-74,y,60,16,gold,"RIGHT")
        shortcut(r,"mark",width-74,y,60,{kind="item",id=bg.mark},s.title.." Mark of Honor")
      end
      local a,b=rep:gsub("(%d),(%d)","%1%2"):match("(%d+) of (%d+)")
      if a and tonumber(b)>0 then place(r.meter,r.b,8,h-bh-17,(width-21)*tonumber(a)/tonumber(b),3) end
    end
    for i=n+1,#pool do pool[i].b:Hide() end
  end
end

-- The shared thumbnail owns left-click navigation. Wheel and right-click
-- only affect this battleground's local viewport.
local function matchMap(host,spec,state)
  local atlas=NS.WikiMap
  local thumb=atlas and atlas.thumb(host,spec)
  local t=thumb and atlas.thumbOf(host)
  if not t then return false end
  if not t.m.model or t.m.model.kind~="map" then
    t.m.frame:Hide()
    t.btn:Hide()
    return false
  end
  local map,b=t.m,t.btn
  local view=state.bgView
  if view and view.id==thumb.map then map:SetView(view.zoom,view.cx,view.cy) end
  if not t.bgZoom then
    local S=NS.Skin
    t.bgZoom={}
    for _,d in ipairs({-1,1}) do
      local z=CreateFrame("Button",nil,b)
      z:SetPoint("TOPRIGHT",b,"TOPRIGHT",d==1 and -6 or -32,-6)
      z:SetSize(24,24)
      S.rect(z,{.13,.11,.08}):SetAllPoints(z)
      S.edge(z,{.51,.39,.23})
      S.rect(z,{1,.83,.55},"HIGHLIGHT",0,.16):SetAllPoints(z)
      local fs=S.text(z,"pgBody")
      fs:SetAllPoints(z)
      fs:SetJustifyH("CENTER")
      fs:SetText(d==1 and "+" or "–")
      z:SetScript("OnEnter",function() S.tipShow(z,{d==1 and "Zoom in" or "Zoom out"}) end)
      z:SetScript("OnLeave",function() S.tipHide() end)
      z:SetScript("OnClick",function() t.bgChange(d) end)
      t.bgZoom[d]=z
    end
  end
  local function controls()
    t.bgZoom[-1]:SetAlpha(map.zoom<=1 and .55 or 1)
    t.bgZoom[1]:SetAlpha(map.zoom>=map:maxZoom() and .55 or 1)
  end
  controls()
  t.bgChange=function(delta,x,y)
    map:ZoomAt(x,y,delta)
    state.bgView={id=thumb.map,zoom=map.zoom,cx=map.cx,cy=map.cy}
    controls()
  end
  b:EnableMouse(true)
  b:EnableMouseWheel(true)
  b:SetScript("OnMouseWheel",function(_,delta)
    local x,y=map:CursorAt()
    t.bgChange(delta,x,y)
  end)
  b:SetScript("OnMouseDown",function(_,button)
    if button=="RightButton" then
      map:ResetView()
      state.bgView=nil
      controls()
    end
  end)
  b:SetScript("OnEnter",function()
    NS.Skin.tipShow(b,{spec.label or "Battleground","Wheel to zoom · Right-click to reset","Click to open Candle’s map"})
  end)
  return true
end

-- Match tabs share the atlas. Goods keeps its seller and reward filter panel.
local function battleground(ctx,v,first)
  local box=ctx.model.infobox
  if not box or not v.detail or first.key=="pvpGoods" then return end
  local rows,other,byLabel={},{},{}
  for _,group in ipairs(box.groups or {}) do
    for _,f in ipairs(group.rows or {}) do
      byLabel[f.label]=f
      if f.label~="Entrance" and f.label~="Brackets" and f.label~="Your bracket" then
        local target=f.link and f.link.kind=="faction" and rows or other
        target[#target+1]=f
      end
    end
  end
  local mine,levels=byLabel["Your bracket"],byLabel.Brackets
  if levels then
    local values={}
    for value in tostring(levels.value or "Unknown"):gmatch("[^,]+") do
      value=value:match("^%s*(.-)%s*$")
      local range=value:gsub(" to ","–")
      values[#values+1]=mine and mine.value==value and ("|cffffcf68"..range.." · You|r") or range
    end
    table.insert(rows,1,{label="Brackets",value=table.concat(values,"   ")})
  elseif mine then table.insert(rows,1,mine) end
  if byLabel.Entrance then table.insert(rows,1,byLabel.Entrance) end
  for _,row in ipairs(other) do rows[#rows+1]=row end
  if first.note then rows[#rows+1]={label="About",value=first.note} end
  if #rows==0 then return end
  v.sidePanel={key="battleground",fraction=ctx.small and .51 or .52,draw=function(host,w,h)
    local S=NS.Skin
    local gold,blue,paper={1,.84,.51},{.43,.74,1},{.90,.82,.69}
    if not host.atlas then
      host.atlas=CreateFrame("Frame",nil,host)
      S.rect(host.atlas,{.10,.08,.06}):SetAllPoints(host.atlas)
      host.placeholder=S.text(host.atlas,"pgBody")
      host.placeholder:SetAllPoints(host.atlas)
      host.placeholder:SetJustifyH("CENTER")
      host.placeholder:SetText("Map unavailable")
      host.pool={}
    end
    local step=ctx.small and 22 or 25
    local count=math.min(#rows,math.max(4,math.floor(h*.36/step)))
    local mh=h-step*count-5
    place(host.atlas,host,0,0,w,mh)
    local thumb=matchMap(host.atlas,box.picture or {},ctx.state)
    if thumb then host.placeholder:Hide() else host.placeholder:Show() end
    local function paint(top)
      top=math.max(0,math.min(#rows-count,top))
      ctx.state.matchTop=top
      for i=1,count do
        local r=host.pool[i]
        if not r then
          local b=CreateFrame("Button",nil,host)
          r={b=b,name=S.text(b,"pgNote"),value=S.text(b,"pgBody"),arrow=S.text(b,"pgBody")}
          host.pool[i]=r
          S.rect(b,i%2==1 and {.14,.11,.08} or {.10,.08,.06}):SetAllPoints(b)
          S.rect(b,gold,"HIGHLIGHT",0,.10):SetAllPoints(b)
          b:EnableMouseWheel(true)
          r.enter=function()
            r.hover=true
            if not ItemActions.enter(b) then S.tipShow(b,{r.fact.label,tostring(r.fact.value or "Unknown")}) end
          end
          local function leave()
            if r.hover and not ItemActions.leave(b) then S.tipHide() end
            r.hover=nil
          end
          b:SetScript("OnEnter",r.enter)
          b:SetScript("OnLeave",leave)
          b:SetScript("OnHide",leave)
          ItemActions.wire(b,function()
            leave()
            if r.fact.link then r.activate(r.fact.link) end
          end)
        end
        local f=rows[top+i]
        local refreshTip=r.hover and r.fact~=f
        r.fact,r.activate=f,ctx.activate
        ItemActions.bindRow(r.b,{action=f.link,label=f.value})
        -- Wheel scrolling changes the fact under a stationary pointer,
        -- including between a mark and a non-item location or faction.
        if refreshTip then r.enter() end
        place(r.b,host,0,mh+5+(i-1)*step,w,step-1)
        local function text(fs,x,width,value,color)
          place(fs,r.b,x,0,width,step-1)
          fs:SetJustifyH("LEFT")
          if fs.SetWordWrap then fs:SetWordWrap(false) end
          S.ink(fs,color)
          fs:SetText(value)
        end
        local split=f.label=="Brackets" and 77 or 110
        text(r.name,8,split-11,f.label,gold)
        text(r.value,split,w-split-22,f.value or "Unknown",f.link and blue or paper)
        text(r.arrow,w-18,16,i==1 and top>0 and "^" or i==count and top+count<#rows and "v" or "",gold)
        r.b:SetScript("OnMouseWheel",function(_,d) paint(top-d) end)
      end
      for i=count+1,#host.pool do
        ItemActions.bind(host.pool[i].b,nil)
        host.pool[i].b:Hide()
      end
    end
    paint(ctx.state.matchTop or 0)
  end}
end

NS.Redesign.register("PvP",function(ctx)
  local m=ctx.model
  local hub=ctx.kind=="pvp" and NS.WikiPvpData and NS.WikiPvpData.titles and NS.env
  local v={title=m.title or "PvP",subtitle=m.sub,icon=m.icon,rows={},tabs=hub and hubTabs(ctx) or NS.CompendiumModel.tabs(m),
    empty="PvP data unavailable"}
  if type(m.icon)=="table" and m.icon.item then v.icon=itemIcon(m.icon.item) end
  details(m,v)
  local first=m.sections and m.sections[1]
  if ctx.kind=="pvp" and not (first and first.key=="pvpGoods") then
    cards(ctx,v)
    if hub then progressBand(ctx,v) end
  elseif first and first.kind=="list" then
    listing(ctx,v,first)
    if ctx.kind=="battleground" then battleground(ctx,v,first) end
  elseif first and first.kind=="loading" then
    v.empty=first.what or "Loading…"
  end
  return v
end)
