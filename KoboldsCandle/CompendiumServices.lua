-- Services are grouped from Candle's existing, sliced place scan. Each visit
-- keeps only the filter and chosen role, never a copy of the zone index.
local NS = KoboldsCandleNS
local roles = {
  {"auctioneer", "Auction house", "INV_Misc_Coin_01"},
  {"trainer", "Trainers", "INV_Misc_Book_09", 16},
  {"flight master", "Flight masters", "Ability_Hunter_EagleEye", 8},
  {"transport", "Flight points", "INV_Misc_Map_01"},
  {"mail", "Mailboxes", "INV_Letter_15"},
  {"banker", "Bank", "INV_Misc_Bag_10", 256},
  {"innkeeper", "Inns", "INV_Misc_Rune_01", 128},
  {"repair", "Repairs", "Trade_BlackSmithing", 16384},
  {"vendor", "Vendors", "INV_Crate_01", 4},
  {"quest giver", "Quest givers", "INV_Misc_Note_01", 2},
  {"stable master", "Stables", "Ability_Hunter_BeastCall"},
  {"battlemaster", "Battlemasters", "Ability_DualWield"},
  {"spirit healer", "Spirit healers", "Spell_Holy_Resurrection"},
  {"locals", "People", "INV_Misc_GroupNeedMore"}
}

-- Only subdivide recorded vendors and trainers. Titles refine the role,
-- never establish that a creature provides a service.
local specialties={
  {"Riding trainer","riding|mount trainer","Ability_Mount_RidingHorse","Services"},
  {"Pet trainer","pet trainer","Ability_Hunter_BeastCall","Services"},
  {"Weapon master","weapon master","INV_Sword_04","Services"},
  {"Warrior","warrior trainer","ClassIcon_Warrior","Class trainers"},
  {"Paladin","paladin trainer","ClassIcon_Paladin","Class trainers"},
  {"Hunter","hunter trainer","ClassIcon_Hunter","Class trainers"},
  {"Rogue","rogue trainer","ClassIcon_Rogue","Class trainers"},
  {"Priest","priest trainer","ClassIcon_Priest","Class trainers"},
  {"Shaman","shaman trainer","ClassIcon_Shaman","Class trainers"},
  {"Mage","mage trainer|portal trainer","ClassIcon_Mage","Class trainers"},
  {"Warlock","warlock trainer","ClassIcon_Warlock","Class trainers"},
  {"Druid","druid trainer","ClassIcon_Druid","Class trainers"},
  {"Alchemy","alchemi","Trade_Alchemy"},
  {"Blacksmithing","blacksmith","Trade_BlackSmithing"},
  {"Cooking","cook","INV_Misc_Food_15"},
  {"Enchanting","enchant","Trade_Engraving"},
  {"Engineering","engineer","Trade_Engineering"},
  {"First Aid","first aid","Spell_Holy_SealOfSacrifice"},
  {"Fishing","fish","Trade_Fishing"},
  {"Herbalism","herbali","Trade_Herbalism"},
  {"Leatherworking","leatherwork","Trade_LeatherWorking"},
  {"Mining","mining","Trade_Mining"},
  {"Skinning","skinn","INV_Misc_Pelt_Wolf_01"},
  {"Tailoring","tailor","Trade_Tailoring"},
  {"General goods","general goods|general supplies","INV_Crate_01","Vendors"},
  {"Trade supplies","trade supplies|trade goods","INV_Misc_Thread_01","Vendors"},
  {"Food and drink","food|fruit|meat|butcher|baker|beverage|drink|bread|cheese|wine|tavern|mushroom","INV_Drink_04","Vendors"},
  {"Reagents","reagent","INV_Misc_Dust_01","Vendors"},
  {"Weapons and armor","weapon|armor|armour|bowyer|shield|sword|dagger|staff|stave|fletcher|mace|gun merchant|axe merchant|robes","INV_Sword_04","Vendors"},
  {"Poisons","poison|shady","INV_Potion_17","Vendors"},
  {"Recipes","recipe|patterns|schematics","INV_Scroll_03","Vendors"},
  {"Bags","bag vendor|bag merchant|bag trader|bag supplier|bag dealer|bag seller","INV_Misc_Bag_10","Vendors"},
  {"Mounts and pets","kennel|breeder|handler|mechanostrider|riding|stable|pet vendor","Ability_Hunter_BeastCall","Vendors"},
  {"Profession supplies","suppli|florist|tools","INV_Fabric_Linen_01","Vendors"}
}
-- Split once when loading the module, not for every vendor on each keypress.
for _,entry in ipairs(specialties) do
  local words={}
  for word in entry[2]:gmatch("[^|]+") do words[#words+1]=word end
  entry[2]=words
  roles[#roles+1]={entry[1],entry[1],entry[3],nil,entry[4] or "Profession trainers"}
end
roles[#roles+1]={"Other goods","Other goods","INV_Crate_01",nil,"Vendors"}

local function locations(g, pts, id, name)
  local first
  for i=1,#pts-1,2 do
    local x,y=tonumber(pts[i]),tonumber(pts[i+1])
    if x and y and x>=0 and y>=0 and x<=100 and y<=100 then
      local k=x..":"..y
      if not g.spots[k] then
        local index=#g.marks+1
        g.spots[k]=index
        g.marks[index]={id=index,x=x/100,y=y/100,text=tostring(index),tip=name,owners={}}
      end
      local mark=g.marks[g.spots[k]]
      if not mark.owners[id] and next(mark.owners) then mark.tip=mark.tip.." / "..name end
      mark.owners[id]=true
      first=first or g.spots[k]
    end
  end
  return first
end

local function catalog(P,map,people,flights,objects,query,boxes,town)
  local list,by={},{}
  for _,r in ipairs(roles) do
    local g={key=r[1],label=r[2],icon="Interface\\Icons\\"..r[3],
      section=r[5] or "Services",rows={},marks={},spots={},seen={},matches=r[2]:lower():find(query,1,true)}
    list[#list+1]=g
    by[r[1]]=g
  end
  local function add(role,name,id,kind,pts,title)
    local g=by[role]
    if not g or not name then return end
    if not g.matches and not name:lower():find(query,1,true) and not (title or ""):lower():find(query,1,true) then return end
    local at=locations(g,pts or {},id,name)
    if g.seen[id] then return end
    g.seen[id]=true
    local mark=g.marks[at]
    local xy=mark and ("%.1f, %.1f"):format(mark.x*100,mark.y*100)
    g.rows[#g.rows+1]={label=name,title=title,record=id,point=at,value=xy or "Unmapped",
      action=kind and {kind=kind,id=id,variant=kind=="person" and map and ("m"..map) or nil} or (mark and function()
        NS.WikiMap.show({map=map,x=mark.x*100,y=mark.y*100,label=name})
      end)}
  end
  for _,p in ipairs(people) do
    local offered={}
    local function offer(key)
      if offered[key] then return end
      offered[key]=true
      add(key,p.name,p.id,"person",p.pts,p.title)
      if (key=="trainer" or key=="vendor") and p.title then
        local title=p.title:lower()
        for _,entry in ipairs(specialties) do
          if (entry[4]=="Vendors")==(key=="vendor") then
            for _,word in ipairs(entry[2]) do
              if title:find(word,1,true) then
                add(entry[1],p.name,p.id,"person",p.pts,p.title)
                return
              end
            end
          end
        end
      end
      if key=="vendor" then add("Other goods",p.name,p.id,"person",p.pts,p.title) end
    end
    local flags=tonumber(p.flags) or 0
    if flags>0 then
      for _,r in ipairs(roles) do
        if r[4] and math.floor(flags/r[4])%2==1 then offer(r[1]) end
      end
    end
    for _,role in ipairs(p.does or {}) do offer(role) end
    for _,rule in ipairs(P.ROLE_NAMES or {}) do
      if p.name and p.name:find(rule[1]) then offer(rule[2]) end
    end
    if p.battlemaster then offer("battlemaster") end
    -- A town already has a people-only list. Zone scans also include
    -- monsters, so never use the whole scan as the town's address book.
    if town then offer("locals") end
  end
  for i,f in ipairs(flights) do add("transport",f.name,f.id or i,nil,{f.x,f.y}) end
  for _,o in ipairs(objects) do
    if o.name=="Mailbox" then
      local record=NS.DB.object(o.id)
      local pts={}
      for _,pt in ipairs(record and record.spawns and record.spawns[map] or {}) do
        pts[#pts+1],pts[#pts+2]=pt[1],pt[2]
      end
      add("mail",o.name,o.id,"object",pts)
    end
  end
  -- Supplemental locations have no native object page or town membership.
  -- Avoid duplicate pins if a later pack includes a named object here.
  for i,b in ipairs(boxes or {}) do
    if b.x and b.y and not by.mail.spots[b.x..":"..b.y] then
      add("mail","Mailbox "..i,"mail-"..i,nil,{b.x,b.y})
    end
  end
  return list
end

-- Only use objects shipped by the game data pack. A missing mailbox index
-- cannot establish that a town has no mailbox.
local mailboxIds
local function mail(P,map)
  local raw=KoboldDB and KoboldDB.raw and KoboldDB.raw.quests
  if not raw or not raw.objects then return {} end
  if not mailboxIds then
    mailboxIds={}
    for id,s in pairs(raw.objects) do
      if type(s)=="string" and s:find("Mailbox",1,true) and P.objectName(id)=="Mailbox" then
        mailboxIds[#mailboxIds+1]=id
      end
    end
  end
  local result={}
  for _,id in ipairs(mailboxIds) do
    local obj=NS.DB.object(id)
    if obj and obj.spawns and obj.spawns[map] then result[#result+1]={id=id,name="Mailbox"} end
  end
  return result
end

-- A city uses the town board. In a zone geography leads and the role
-- selector stays beside the list. The same thumbnail owns every map transform.
local floor,min,max=math.floor,math.min,math.max
local gold,ink,dim,link={1,.84,.54},{.91,.85,.74},{.7,.64,.53},{.47,.73,1}
local base,shade,active={.064,.055,.047},{.096,.084,.074},{.25,.19,.11}
local function place(frame,parent,x,y,w,h)
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT",parent,"TOPLEFT",floor(x),-floor(y))
  frame:SetSize(max(1,floor(w)),max(1,floor(h)))
  frame:Show()
end
local function hide(u)
  if u.unbind then u.unbind() u.unbind=nil end
  for _,b in ipairs(u.pool) do
    if b.edge then b.edge:Hide() end
    if b.count then b.count:Hide() end
    b:Hide()
    if b.note then b.note:Hide() end
    b.action,b.wheel,b.tip,b.hover=nil,nil,nil,nil
  end
end
local function button(u,x,y,w,h,label,icon,action,tip,bg,colour,wheel)
  local K=NS.Skin
  u.used=u.used+1
  local b=u.pool[u.used]
  if not b then
    b=CreateFrame("Button",nil,u.parent)
    u.pool[u.used]=b
    b.bg=K.rect(b,base,"BACKGROUND")
    b.bg:SetAllPoints(b)
    b.glow=K.rect(b,gold,"HIGHLIGHT",0,.13)
    b.glow:SetAllPoints(b)
    b.art=b:CreateTexture(nil,"ARTWORK")
    b.text=K.text(b,"line")
    b:SetScript("OnClick",function()
      K.tipHide()
      if b.action then b.action() end
    end)
    b:SetScript("OnEnter",function()
      if b.hover then b.hover(true) end
      if b.tip then K.tipShow(b,{b.tip}) end
    end)
    b:SetScript("OnLeave",function() if b.hover then b.hover(false) end K.tipHide() end)
    b:SetScript("OnMouseWheel",function(_,d) if b.wheel then b.wheel(d) end end)
  end
  b.tip,b.action,b.wheel=tip,action,wheel
  b:EnableMouseWheel(wheel~=nil)
  place(b,u.parent,x,y,w,h)
  K.fill(b.bg,bg or base)
  local size=min(24,h-4)
  local left=icon and size+7 or 6
  if icon then
    b.art:SetTexture(icon)
    b.art:SetTexCoord(.06,.94,.06,.94)
    place(b.art,b,3,(h-size)/2,size,size)
  else b.art:Hide() end
  if label then
    local room=w-left-4
    place(b.text,b,left,0,room,h)
    K.ink(b.text,colour or ink)
    b.text:SetText(label)
    if K.textWidth(b.text,"line")>room then
      b.tip=tip or label
      local short=label
      repeat
        local previous=short
        short=short:gsub("[^\128-\191][\128-\191]*$","")
        if previous==short then short="" end
        b.text:SetText(short.."...")
      until K.textWidth(b.text,"line")<=room or #short==0
    end
  else b.text:Hide() end
  return b
end
local function drawMap(u,d,icon,x,y,w,h,zoom,step)
  local map=u.map
  u.pins=nil
  button(u,x,y,w-94,26,d.title,icon,nil,nil,shade,gold)
  button(u,x+w-93,y,30,26,"-",nil,function() step(-1) end,"Zoom out",shade)
  button(u,x+w-62,y,30,26,zoom.."x",nil,function() step(0) end,"Reset zoom",shade)
  button(u,x+w-31,y,31,26,"+",nil,function() step(1) end,"Zoom in",shade)
  place(map,u.parent,x,y+27,w,h-27)
  if not d.map or not NS.WikiMap.thumb(map,d.map) then
    map:Hide()
    button(u,x,y+27,w,h-27,d.map and "Map art unavailable" or "No recorded locations",nil,nil,nil,base,dim)
    return
  end
  u.unbind=d.bindMap(map)
  local thumb=NS.WikiMap.thumbOf(map)
  u.pins=thumb.placeButtons
  for i,b in ipairs(thumb.placeButtons or {}) do
    if b.pin then
      -- Native icons and badges replace this thumbnail's numeric labels.
      if thumb.marks[i] then thumb.marks[i].fs:Hide() end
      if not b.serviceArt then
        b.rim=NS.Skin.rect(b,gold,"BACKGROUND")
        b.rim:SetAllPoints(b)
        b.serviceArt=b:CreateTexture(nil,"ARTWORK")
        b.serviceArt:SetTexCoord(.06,.94,.06,.94)
        b.number=NS.Skin.text(b,"line",gold)
        b.number:SetJustifyH("RIGHT")
        b.badge=NS.Skin.rect(b,base,"ARTWORK",3)
        local highlight=NS.Skin.rect(b,gold,"HIGHLIGHT",0,.3)
        highlight:SetAllPoints(b)
      end
      if b.pin.active then b.rim:Show() else b.rim:Hide() end
      b.serviceArt:SetTexture(icon)
      place(b.serviceArt,b,2,2,20,20)
      if b.pin.count>1 then
        b.number:SetText(tostring(b.pin.count))
        place(b.badge,b,7,12,17,12)
        place(b.number,b,7,12,16,12)
      else b.number:Hide() b.badge:Hide() end
    end
  end
end

-- Expand only the current tile and pin selection. Keep the origin record on
-- each result so the provider map remains usable while browsing its links.
local function linkedRows(ctx,P,key,entries,flights,quests)
  local out,byId,ids={},{},{}
  local state=ctx.state
  for _,r in ipairs(entries) do
    ids[#ids+1]=r.record
    byId[r.record]=r
  end
  local function add(origin,id,name,value,action,level)
    local token=origin.record.."/"..id
    out[#out+1]={record=origin.record,token=token,label=name,title=origin.label,
      cells={value},open=action,level=level,icon=origin.icon,action=function()
        state.link=token
        origin.action()
      end}
  end
  if quests then
    local W=NS.WikiQuest
    local env=W.env()
    for _,s in ipairs(P.questsBy(ids,key)) do
      local q=not W.questHidden(s.quest,env) and NS.DB.quest(s.quest,env.side)
      if q and byId[s.giver] then
        local level=q.level and q.level>0 and q.level
        local naming=(q.side=="A" or q.side=="H") and q.side~=env.side and {side=q.side} or env
        add(byId[s.giver],s.quest,W.questName(s.quest,naming),level and ("Lv "..level) or "—",
          {kind="quest",id=s.quest},level or 0)
      end
    end
  else
    for _,f in ipairs(flights or {}) do
      local origin=byId[f.id]
      if origin then
        for _,leg in ipairs(P.flightsFrom(f)) do
          local to=leg.to
          if to and to.id and to.name and to.id~=f.id then
            local secs=leg.seconds and floor(leg.seconds+.5)
            local time=secs and ("%d:%02d"):format(floor(secs/60),secs%60) or "—"
            local cost=leg.through and "Via" or NS.Wiki.money(leg.cost) or "—"
            local dest=to.map and P.keyOf(to.map)
            local action=dest and {kind="place",id=P.idOf(dest)} or nil
            if action then
              for _,t in ipairs(P.towns(to.map) or {}) do
                if P.fpIs(to,t.name) then action.variant=t.name break end
              end
            end
            add(origin,to.id,to.name,cost.."  "..time,action)
          end
        end
      end
    end
  end
  table.sort(out,function(a,b)
    if a.level~=b.level then return a.level<b.level end
    if a.label~=b.label then return a.label<b.label end
    return a.token<b.token
  end)
  local chosen
  for _,r in ipairs(out) do
    if r.token==state.link then chosen=r break end
    if not chosen and byId[r.record].selected then chosen=r end
  end
  if #out>0 then (chosen or out[1]).selected=true end
  return out
end

local function board(ctx,m,categories,g,list,city)
  local state=ctx.state
  local function move(n)
    state.top=max(0,min(max(0,#list-(m.visible or 1)),(state.top or 0)+n))
    ctx.refresh()
  end
  local function selectProvider(i,focus)
    if focus then
      local n=m.visible or 1
      state.top=max(0,min(i-1,max(i-n,state.top or 0)))
    end
    list[i].action()
  end
  m.onKey=function(key)
    if #list==0 then return end
    local pos=1
    for i,r in ipairs(list) do if r.selected then pos=i end end
    if key=="ENTER" then
      if list[pos].open then ctx.activate(list[pos].open) end
    elseif key=="UP" or key=="DOWN" then
      selectProvider(max(1,min(#list,pos+(key=="UP" and -1 or 1))),true)
    end
  end
  m.customKey="Services"
  m.custom=function(host,w,h)
    if not host.services then
      host.services={map=CreateFrame("Frame",nil,host),parent=host,pool={}}
      host:SetScript("OnHide",function() hide(host.services) end)
    end
    local u=host.services
    hide(u)
    u.used=0
    local small=w<1100
    local mw=floor(w*(city and .43 or .55))
    local mx=city and w-mw or 0
    local gx=city and 0 or mw+8
    local gw=w-mw-8
    local mh=city and floor(h*.51) or min(h-40,27+floor(mw*2/3))
    local gh=city and h or floor(h*.45)
    local x,y,tw=city and mx or gx,city and mh+6 or gh+6,city and mw or gw
    local ncol=city and (small and 3 or 4) or floor(gw/37)
    local cw=floor(gw/ncol)
    local ch=city and (small and 34 or 45) or 31
    local layout,last,col,ly={},nil,0,0
    for _,role in ipairs(categories) do
      if role.section~=last then
        if col>0 then col,ly=0,ly+ch end
        last=role.section
        layout[#layout+1]={title=last,y=ly,height=20}
        ly=ly+20
      end
      layout[#layout+1]={role=role,y=ly,height=ch,x=col*cw}
      col=col+1
      if col==ncol then col,ly=0,ly+ch end
    end
    local limit=max(0,ly+(col>0 and ch or 0)-gh)
    local top=min(state.grid or 0,limit)
    local function grid(d)
      state.grid=max(0,min(limit,top-d*ch))
      ctx.refresh()
    end
    for _,v in ipairs(layout) do
      local iy=v.y-top
      if iy>=0 and iy+v.height<=gh then
        if v.title then
          button(u,gx,iy,gw,19,v.title,nil,nil,nil,base,dim,grid)
        else
          local r=v.role
          local tip=r.label.." · "..r.cells[1].." records · "..r.cells[2].." locations"
          if r.names then tip=tip.."\n"..r.names end
          local b=button(u,gx+v.x,iy,cw-3,ch-3,city and r.label or nil,r.icon,r.action,tip,
            r.selected and active or shade,r.selected and gold or ink,grid)
          if not b.edge then b.edge=NS.Skin.rect(b,gold,"OVERLAY") end
          if r.selected then place(b.edge,b,0,ch-5,cw-3,2) else b.edge:Hide() end
          if city and not small and r.example then
            if not b.note then b.note=NS.Skin.text(b,"line",dim) end
            place(b.text,b,31,1,cw-38,20)
            place(b.note,b,31,21,cw-38,18)
            b.note:SetText(r.example..(r.more>0 and (" +"..r.more) or ""))
            if NS.Skin.textWidth(b.note,"line")>cw-38 then b.note:SetText(r.cells[1].." records") end
          end
          if not city then
            if not b.count then
              b.count=NS.Skin.text(b,"line",gold)
              b.count:SetJustifyH("RIGHT")
            end
            b.count:SetText(r.cells[1]=="Unknown" and "?" or r.cells[1])
            place(b.count,b,cw-27,ch-17,22,13)
          end
        end
      end
    end
    if limit>0 then
      if not u.track then u.track=NS.Skin.rect(host,dim,"OVERLAY") end
      place(u.track,host,gx+gw-2,(gh-24)*top/limit,2,24)
    elseif u.track then u.track:Hide() end
    local function zoom(d)
      state.zoom=d==0 and 1 or max(1,min(4,(state.zoom or 1)+d))
      ctx.refresh()
    end
    drawMap(u,m.detail,g.icon,mx,0,mw,mh,state.zoom or 1,zoom)
    if not city then
      for _,r in ipairs(list) do
        if r.selected then
          local caption=r.label.."  ·  "..r.cells[1]
          if r.title then caption=caption.."  ·  "..r.title end
          button(u,mx,mh+4,mw,32,caption,g.icon,r.open and function() ctx.activate(r.open) end,
            r.open and ("Open "..r.label) or caption,shade,r.open and link or ink)
          break
        end
      end
    end
    local function wheel(d) move(-3*d) end
    local summary=g.label.."   "..#list.." / "..#g.rows.."  ·  Locations "..#g.marks
    if m.linked then summary=m.linked.."   "..#list.."  ·  Locations "..#g.marks end
    button(u,x,y,tw,25,summary,g.icon,nil,nil,shade,gold,wheel)
    local roleWidth=tw>=510 and floor(tw*.31) or 0
    local split=floor(tw*(roleWidth>0 and .44 or .57))
    local function sort(by)
      state.reverse=(state.by or "name")==by and not state.reverse
      state.by,state.top=by,0
      ctx.refresh()
    end
    local function head(label,by)
      return label..((state.by or "name")==by and (state.reverse and " -" or " +") or "")
    end
    if m.linked then
      button(u,x,y+26,split,20,m.columns[1].label,nil,nil,nil,base,dim,wheel)
      if roleWidth>0 then button(u,x+split,y+26,roleWidth,20,m.columns[2].label,nil,nil,nil,base,dim,wheel) end
      button(u,x+split+roleWidth,y+26,tw-split-roleWidth,20,m.columns[3].label,nil,nil,nil,base,dim,wheel)
    else
      button(u,x,y+26,split,20,head("Name","name"),nil,function() sort("name") end,"Sort by name",base,dim,wheel)
      if roleWidth>0 then
        button(u,x+split,y+26,roleWidth,20,head("Title","title"),nil,function() sort("title") end,"Sort by title",base,dim,wheel)
      end
      button(u,x+split+roleWidth,y+26,tw-split-roleWidth,20,head("Coordinates","xy"),nil,function() sort("xy") end,"Sort by position",base,dim,wheel)
    end
    y=y+47
    m.visible=max(1,floor((h-y)/21))
    state.top=min(state.top or 0,max(0,#list-m.visible))
    if #list==0 then
      local l=m.detail.lines
      button(u,x,y,tw,23,m.linked and m.empty or l[3] or "No local records",nil,nil,nil,base,dim)
      if not m.linked and l[4] then button(u,x,y+24,tw,23,l[4].label,nil,function() ctx.activate(l[4].action) end,nil,base,link) end
    end
    local visible={}
    local function lightProviders(group)
      for _,v in ipairs(visible) do
        local bg=v.bg
        if group then
          for id in pairs(group) do
            if g.marks[id].owners[v.record] then bg=active break end
          end
        end
        NS.Skin.fill(v.name.bg,bg)
        NS.Skin.fill(v.coord.bg,bg)
        if v.title then NS.Skin.fill(v.title.bg,bg) end
      end
    end
    for _,pin in ipairs(u.pins or {}) do
      if pin.pin then pin.onPinHover=lightProviders end
    end
    for i=1,min(#list,m.visible) do
      local idx=i+state.top
      local r=list[idx]
      local yy=y+(i-1)*21
      local bg=r.selected and active or i%2==0 and shade or base
      local function open()
        state.point,state.service=r.record,g.key
        state.link=r.token
        if r.open then ctx.activate(r.open) else selectProvider(idx) end
      end
      local tip=r.label..(r.title and "\n"..r.title or "").."\n"..r.cells[1]
      local function hover(on)
        for _,pin in ipairs(u.pins or {}) do
          if pin.pin and pin.rim then
            local lit=pin.pin.active
            if on then
              for id in pairs(pin.pin.group) do
                if g.marks[id].owners[r.record] then lit=true break end
              end
            end
            if lit then pin.rim:Show() else pin.rim:Hide() end
          end
        end
      end
      local name=button(u,x,yy,split,20,r.label,g.icon,open,tip,bg,r.open and link or ink,wheel)
      if r.selected then
        name.edge=name.edge or NS.Skin.rect(name,gold,"OVERLAY")
        place(name.edge,name,0,0,2,20)
      end
      local title
      if roleWidth>0 then
        title=button(u,x+split,yy,roleWidth,20,r.title or "—",nil,open,tip,bg,dim,wheel)
        title.hover=hover
      end
      local coord=button(u,x+split+roleWidth,yy,tw-split-roleWidth,20,r.cells[1],nil,function() selectProvider(idx) end,
        m.linked and (tip.."\nSelect origin on map") or r.cells[1]=="Unmapped" and "Location unknown" or "Select on map",bg,gold,wheel)
      name.hover,coord.hover=hover,hover
      visible[i]={name=name,title=title,coord=coord,bg=bg,record=r.record}
    end
    if #list>m.visible then
      if not u.scroll then u.scroll=NS.Skin.rect(host,dim,"OVERLAY") end
      place(u.scroll,host,x+tw-3,y+(h-y-20)*state.top/(#list-m.visible),3,20)
    elseif u.scroll then u.scroll:Hide() end
  end
end

local function build(ctx)
  local P,state=NS.WikiPlaceData,ctx.state
  local key=P and P.keyOf(ctx.id)
  local zone=key and P.zone(key)
  local map=zone and zone.map
  local boxes=map and NS.CompendiumMailboxes and NS.CompendiumMailboxes[map]
  if ctx.kind=="people" and ctx.variant=="mail" and state.query==nil then
    state.service,state.query="mail","mail"
  end
  local town=ctx.kind=="place" and type(ctx.variant)=="string" and ctx.variant~="" and ctx.variant
  if town and ctx.model and ctx.model.tab=="parts" and NS.CompendiumPlaces and NS.CompendiumPlaces.view then
    -- A named area with no records still has a position in the parent list.
    return NS.CompendiumPlaces.view(ctx)
  end
  local zoneLink={kind="place",id=ctx.id}
  local m={title=town or (zone and zone.name) or "Local services",subtitle="People & services",
    rows={},columns={{label="Service",width=2},{label="Records",width=1},{label="Locations",width=1}},
    empty="Service records unavailable"}
  -- A "people" variant selects a service, never a town in the place hierarchy.
  local destination
  if ctx.kind=="people" and zone then
    local trail={{text=NS.Wiki.section("places").title,kind="places"}}
    for _,parent in ipairs(NS.WikiPlace.crumbs(ctx.id)) do trail[#trail+1]=parent end
    trail[#trail+1]={text=m.title,kind="place",id=ctx.id}
    destination={text="Services"}
    trail[#trail+1]=destination
    m.pageTrail=trail
  end
  if not map then return m end
  local scan=P.scan(map)
  if not scan or scan.missing then return m end
  local people,flights,objects
  if town then
    local t=P.town(map,town) or P.town(map,town:gsub("^The ",""))
    local area=not t and P.subArea(key,town)
    local side=NS.WikiPlace and NS.WikiPlace.playerSide()
    local here=t and P.here(map,t,scan,side) or area and P.areaHere(map,area,scan,side)
    if not here then
      if (area or t) and not scan.ready then m.empty="Loading local services…" end
      m.detail={title="Town",lines={{label=zone.name,action=zoneLink}}}
      return m
    end
    people,flights,objects=here.people,t and t.fps,here.objects
    if here.how=="near" then m.subtitle="Nearby services" end
  else
    if not scan.ready then m.empty="Loading services…" return m end
    people,flights,objects=scan.rows,P.flights(map),mail(P,map)
  end
  local selected,flightPoints
  local function switch(providers)
    state.linked,state.link=nil,nil
    if selected then state.service=selected.key end
    state.providers,state.scroll,state.cluster,state.top=providers,0,nil,0
    ctx.refresh()
  end
  local function filter(q)
    state.linked,state.link=nil,nil
    state.query,state.scroll,state.point,state.cluster,state.top,state.grid=q,0,nil,nil,0,0
    ctx.refresh()
  end
  local query=state.query or ""
  m.filter={value=query,placeholder="Service or name",change=filter}
  m.empty="No matching services"
  for _,g in ipairs(catalog(P,map,people or {},flights or {},objects or {},query:lower(),not town and boxes,town)) do
    local n=#g.rows
    if g.key=="transport" and n>0 then flightPoints=g end
    if n>0 or (g.matches and (g.key=="mail" or g.key=="auctioneer" or g.key=="trainer" or g.key=="transport")) then
      local names={}
      for i=1,min(n,6) do names[i]=g.rows[i].label end
      local row={label=g.label,icon=g.icon,cells={n>0 and tostring(n) or "Unknown",tostring(#g.marks)},
        names=n>0 and (table.concat(names,", ")..(n>6 and (" +"..(n-6)) or "")),more=n-1,
        tip="Recorded providers or objects and distinct plotted locations",
        section=g.section,example=g.rows[1] and g.rows[1].label,
        action=function()
          state.linked,state.link=nil,nil
          state.service,state.point,state.cluster,state.top,state.zoom=g.key,nil,nil,0,1
          ctx.refresh()
        end}
      m.rows[#m.rows+1]=row
      g.row=row
      if not selected or state.service==g.key or (state.service~=selected.key and #selected.rows==0 and n>0) then selected=g end
    end
  end
  local categories=m.rows
  local available=selected and #selected.rows>0
  local providers=state.providers and (available or not selected)
  m.tabs={{label="Services",active=not providers,action=function() switch(false) end}}
  if available or not selected then
    m.tabs[#m.tabs+1]={label="Providers",active=providers,action=function() switch(true) end}
  end
  m.tabs[#m.tabs+1]={label="Open zone",action=zoneLink}
  if query~="" then m.tabs[#m.tabs+1]={label="Clear filter",action=function() filter("") end} end
  if state.cluster then m.tabs[#m.tabs+1]={label="All locations",action=function() switch(true) end} end
  if selected then
    -- The first service is previewed automatically on a fresh board.
    if destination and (state.service==selected.key or query~="" or providers) then destination.text=selected.label end
    selected.row.selected=true
    local lines={{label=zone.name,action=zoneLink},
      {label="Map points",value=tostring(#selected.marks),icon=selected.icon}}
    if not available then
      if selected.key=="mail" then
        lines[#lines+1]=town and "Town mailbox records unavailable" or "Mailbox data unavailable for this zone"
        if town and boxes and #boxes>0 then
          lines[#lines+1]={label="Zone mailboxes",action={kind="people",id=ctx.id,variant="mail"}}
        end
      else lines[#lines+1]="No local records available" end
    end
    table.sort(selected.rows,function(a,b)
      if a.label==b.label then return tostring(a.record)<tostring(b.record) end
      return a.label<b.label
    end)
    local function atPin(record)
      if state.cluster then
        for _,mark in ipairs(selected.marks) do
          if mark.owners[record] and state.cluster:find("|"..mark.id.."|",1,true) then return mark end
        end
      end
    end
    local entries={}
    do
      local current
      for _,r in ipairs(selected.rows) do
        local mark=atPin(r.record)
        if not state.cluster or mark then
          local row={label=r.label,record=r.record,title=r.title,open=r.action,icon=selected.icon,cells={mark and ("%.1f, %.1f"):format(mark.x*100,mark.y*100) or r.value},
            action=function()
              state.service,state.point=selected.key,r.record
              ctx.refresh()
            end}
          entries[#entries+1]=row
          if not current or state.point==r.record then
            current=r
            selected.row=row
            selected.focus=mark and mark.id or r.point
          end
        end
      end
      if current then
        selected.row.selected=true
        if providers then lines={{label=current.label,action=current.action},{label="Location",value=selected.row.cells[1]},
          {label="Gold marker",value=current.point and "Selected" or "Unavailable"},
          {label="Grouped markers",value="+ count"}} end
      end
    end
    if providers then
      m.subtitle=selected.label
      m.columns={{label="Provider",width=2},{label="Coordinates",width=1}}
      m.rows=entries
    else
      for _,r in ipairs(selected.rows) do lines[#lines+1]=r end
    end
    table.sort(entries,function(a,b)
      if state.reverse then a,b=b,a end
      if state.by=="title" and (a.title or "")~=(b.title or "") then
        return (a.title or "")<(b.title or "")
      end
      if state.by=="xy" and a.cells[1]~=b.cells[1] then
        local function pos(r)
          local x,y=r.cells[1]:match("([%d.]+), ([%d.]+)")
          return x and tonumber(x)*1000+tonumber(y) or math.huge
        end
        return pos(a)<pos(b)
      end
      if a.label==b.label then return tostring(a.record)<tostring(b.record) end
      return a.label<b.label
    end)
    m.detail={title=selected.label,icon=selected.icon,lines=lines}
    if #selected.marks>0 then
      for _,mark in ipairs(selected.marks) do mark.active=mark.id==selected.focus end
      local center=selected.marks[selected.focus or 1]
      m.detail.map={map=map,marks=selected.marks,point=selected.focus,embed={zoom=state.zoom or 1,
        cx=center.x,cy=center.y},label=zone.name}
      m.detail.bindMap=function(frame)
        return NS.CompendiumPlaces.bind(frame,function(pin)
          local ids={}
          for id in pairs(pin.group) do ids[#ids+1]=id end
          table.sort(ids)
          state.cluster="|"..table.concat(ids,"|").."|"
          state.providers,state.service,state.scroll=true,selected.key,0
          state.point,state.top,state.link=nil,0,nil
          ctx.refresh()
        end)
      end
    end
    local quests=selected.key=="quest giver" and P.questsBy and NS.WikiQuest
    local flightMaster=selected.key=="flight master" and flightPoints
    if available and (quests or ((selected.key=="transport" or flightMaster) and P.flightsFrom)) then
      local label=quests and (town and "Offered here" or "Quests") or "Destinations"
      m.tabs[#m.tabs+1]={label=label,active=state.linked,action=function()
        -- Route data is keyed to taxi points, never to the NPC who sells a flight.
        if flightMaster then state.point,state.cluster,state.link,state.zoom=nil,nil,nil,1 end
        state.linked,state.providers,state.service,state.top=true,true,(flightMaster or selected).key,0
        ctx.refresh()
      end}
      if state.linked then
        m.tabs[2].active=false
        entries=linkedRows(ctx,P,key,entries,flights,quests)
        m.rows,m.linked,m.subtitle=entries,label,label
        m.columns={{label=quests and "Quest" or "To"},{label=quests and "Starts" or "From"},
          {label=quests and "Level" or "Cost / time"}}
        m.empty=quests and "No recorded quest starts" or "No recorded flight destinations"
      end
    end
    board(ctx,m,categories,selected,entries,P.CITIES and P.CITIES[zone.name])
  end
  if town and ctx.model then
    for _,tab in ipairs(ctx.model.tabs or {}) do
      local key=tab.key
      if key=="map" or key=="flights" or key=="quests" or key=="people" then
        local label=key=="quests" and "Local quests" or tab.label
        m.tabs[#m.tabs+1]={label=label,action=function() NS.Wiki.setTab(key) end}
      end
    end
  end
  return m
end
NS.Redesign.register("Services",build)
