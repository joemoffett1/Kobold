-- Named starts and tracking preferences share a single modal layer.
local _,L = ...
local K,C = L.K,L.K.c
local at, text, draw = K.at,K.text,K.draw
local floor = math.floor

function L.cleanName(name)
  local value = (name or ""):gsub("[|%c]",""):gsub("%s+"," "):match("^%s*(.-)%s*$")
  if value=="" then return L.zoneName() end
  return value
end

-- A manual addition is useful when the game doesn't expose an item's spell.
-- The editor sets an absolute quantity, this path adds newly used units.
function L.addSupply(run, input, count, price)
  if not run or not run.supplies or run.runs then return false end
  local id, label = L.itemLink(input)
  if not id and input:match("^%d+$") then id=tonumber(input) end
  local qty = count:match("^%d+$") and tonumber(count)
  if not L.integer(id) or id==0 or id>2147483647 or not L.integer(qty) or qty==0 then return false end
  local each
  if price~="" then
    each=price:match("^%d+$") and tonumber(price)
    if not L.integer(each) or each>9999999999 then return false end
  end
  if not L.setUsage(run,id,qty+(run.supplies[id] or 0)) then return false end
  if each then L.editCost(L.db,id,each) end
  if label then L.db.items[id]=label end
  L.refresh()
  return true
end

local function close(u)
  u.manual.nameBox:ClearFocus()
  for _,box in ipairs(u.addUse.fields) do box:ClearFocus() end
  u.shade:Hide()
  u.prefs:Hide()
  u.manual:Hide()
  u.addUse:Hide()
  u.confirmDelete:Hide()
  if u.dialog==u.confirmDelete then u.confirmDelete.run=nil end
  u.manual.renaming=nil
  u.dialog=nil
end
L.closeDialog=close

local function show(u,box)
  close(u)
  u.mobs.search:ClearFocus()
  u.drops.search:ClearFocus()
  u.amount:ClearFocus()
  u.quantity:ClearFocus()
  u.dialog=box
  u.shade:Show()
  box:Show()
  L.paint()
end

local function switch(p,key)
  return K.button(p,function()
    local o=L.db.options
    if key=="costs" then L.costTracking(not o.costs)
    else o[key]=not o[key] end
    L.paint()
  end)
end

local periods = {grace={60,120,300},idle={120,300,600}}
function L.dialogs(u)
  local mask=K.frame(u.main)
  mask:EnableMouse(true)
  mask:EnableMouseWheel(true)
  mask:SetFrameLevel((u.frame:GetFrameLevel() or 0)+40)
  mask:Hide()
  u.shade=mask
  local function done()
    local expenses=u.dialog==u.prefs and u.prefs.fromCosts and u.view.tracked>0
    close(u)
    if expenses then u.showCosts() else L.paint() end
  end
  local function modal()
    local box=K.frame(mask)
    box:EnableMouse(true)
    box.close=K.button(box,done)
    box:Hide()
    return box
  end

  local p=modal()
  u.prefs=p
  u.openSettings=function(fromCosts) L.closeMenus(u) p.fromCosts=fromCosts==true show(u,p) end
  u.settings=K.button(u.main,u.openSettings)
  p.dungeon,p.field,p.costs=switch(p,"dungeon"),switch(p,"field"),switch(p,"costs")
  p.lootRows={}
  for rows=1,5 do
    p.lootRows[rows]=K.button(p,function()
      L.db.options.lootRows=rows
      L.db.options.popRows=nil
      L.refreshPop()
      L.paint()
    end,"Show up to "..K.count(rows,"row").." per page. Width sets the number of icons across.")
  end
  for key,values in pairs(periods) do
    p[key]={}
    for i,seconds in ipairs(values) do
      p[key][i]=K.button(p,function() L.db.options[key]=seconds L.paint() end)
    end
  end

  local m=modal()
  u.manual=m
  m.nameBox=K.edit(m)
  m.nameBox:SetMaxLetters(42)
  local function nameRun(run)
    show(u,m)
    m.renaming=run
    m.nameBox:SetText(run and L.runTitle(run) or L.zoneName())
    m.nameBox:SetFocus()
    m.nameBox:HighlightText()
    L.paint()
  end
  u.new=K.button(u.body,function() nameRun() end)
  u.rename=K.button(u.body,function()
    if u.single and u.tab=="runs" then nameRun(u.single) end
  end,"Rename this visit to group it with other runs")
  local function start()
    if u.dialog~=m then return end
    local run=m.renaming
    if run and (u.single~=run or not m.nameBox:GetText():find("[^%s|%c]")) then return end
    local name=L.cleanName(m.nameBox:GetText())
    close(u)
    if run then
      if run.kind=="dungeon" then run.dungeonName=run.dungeonName or run.name end
      if run.kind=="field" then
        run.subzone,run.location=L.landmark(run),L.runLocation(run)
        run.renamed=true
      end
      run.name=name
      L.revealRun(u,run)
      L.refresh()
    else L.control("start",name) end
  end
  m.start=K.button(m,start)
  m.nameBox:SetScript("OnEnterPressed",start)
  m.nameBox:SetScript("OnEscapePressed",done)

  local d=modal()
  u.confirmDelete=d
  u.delete=K.button(u.body,function()
    if u.tab~="runs" or not u.single then return end
    d.run=u.single
    show(u,d)
  end,"Review this run before deleting it")
  d.confirm=K.button(d,function()
    local run=d.run
    if u.dialog~=d or not run or run~=u.single then return end
    close(u)
    L.deleteRun(run)
  end)

  local a=modal()
  u.addUse=a
  a.fields={K.edit(a),K.edit(a),K.edit(a)}
  a.fields[1]:SetMaxLetters(400)
  a.fields[2]:SetMaxLetters(6)
  a.fields[3]:SetMaxLetters(10)
  local function save()
    if L.addSupply(a.run,a.fields[1]:GetText(),a.fields[2]:GetText(),a.fields[3]:GetText()) then
      done()
    else a.failed=true L.paint() end
  end
  u.addSupply=K.button(u.body,function()
    a.run,a.failed=u.costRun,false
    for i,box in ipairs(a.fields) do box:SetText(i==2 and "1" or "") end
    show(u,a)
    a.fields[1]:SetFocus()
  end)
  a.save=K.button(a,save)
  for i,box in ipairs(a.fields) do
    box:SetScript("OnEnterPressed",save)
    box:SetScript("OnEscapePressed",done)
    box:SetScript("OnTabPressed",function() a.fields[i%3+1]:SetFocus() end)
  end
end

local function preferences(p,w)
  local opts=L.db.options
  local function rule(key,y,h,name,first,second)
    local on=opts[key]
    K.block(p,key.."Rim",15,y,w-30,h,C.edge)
    K.block(p,key.."Body",16,y+1,w-32,h-2,C.panel,1,1)
    text(p,key.."Name",30,y+8,w-142,23,name,C.title,16)
    draw(p[key],w-103,y+9,71,26,on and "On" or "Off",on)
    text(p,key.."Desc",30,y+34,w-66,19,first,C.ink,13)
    text(p,key.."Info",30,y+53,w-66,19,second,C.dim,13)
  end
  rule("dungeon",64,111,"Dungeons","Enter to start. Leave to pause. A reset saves the run.",
    "Returning before the timer expires resumes this dungeon.")
  rule("field",184,111,"Open world","Start on the first kill or looted creature. Save after inactivity.",
    "The clock stops at your last kill or personal loot receipt.")
  rule("costs",304,83,"Consumable costs",L.noSupplyEvent and "Automatic detection unavailable. Add usage from Costs."
    or "Match successful uses to items spent from your bags.",
    "Gross auction prices estimate cost. You can set your own.")
  for key,values in pairs(periods) do
    local y=key=="grace" and 142 or 262
    text(p,key.."Name",30,y,200,24,key=="grace" and "Return within" or "Save after",C.dim,13)
    for i,sec in ipairs(values) do
      draw(p[key][i],w-252+(i-1)*76,y,70,24,(sec/60).." min",sec==opts[key],nil,13)
    end
  end
  K.block(p,"rowsRim",15,396,w-30,46,C.edge)
  K.block(p,"rowsBody",16,397,w-32,44,C.panel,1,1)
  text(p,"rowsTitle",30,397,w-278,44,"Max loot rows in popout",C.title,15)
  for rows,b in ipairs(p.lootRows) do
    draw(b,w-252+(rows-1)*45,406,40,26,tostring(rows),opts.lootRows==rows)
  end
  local status = L.killStatus()
  if L.incomplete then status="Some data was unreadable" end
  text(p,"state",22,452,w-148,20,status,(L.lootSeen or L.killSeen) and not L.incomplete and C.live or C.partial,14)
  text(p,"auto",22,472,w-148,20,"Manual runs continue until you finish.",C.dim,13)
  draw(p.close,w-104,457,84,30,"Done",true)
end

function L.paintDialog(u,w,h)
  local p=u.dialog
  if not p then return end
  at(u.shade,u.main,0,0,w,h)
  K.block(u.shade,"shade",0,0,w,h,C.black,.74)
  local prefs,manual,deleting=p==u.prefs,p==u.manual,p==u.confirmDelete
  local width,height=496,prefs and 508 or manual and 235 or 266
  K.plate(p,u.shade,floor((w-width)/2),floor((h-height)/2),width,height,C.base,C.metal)
  K.block(p,"top",1,1,width-2,48,C.bar,1,-1)
  K.block(p,"rule",1,49,width-2,1,C.edge)
  local title=prefs and "Tracking" or manual and (p.renaming and "Rename run" or "Start a run") or deleting and "Delete this run?" or "Add consumable"
  text(p,"heading",18,0,width-36,51,title,C.title,21,nil,true)
  if prefs then
    preferences(p,width)
  elseif deleting then
    local run=p.run
    local active=run==L.tracking:current()
    local started=run.started and L.call(date,"%b %d  %H:%M",run.started) or "Saved run"
    local duration=active and L.elapsed(L.db,L.now()) or run.elapsed
    text(p,"name",20,63,width-40,26,L.runTitle(run),C.title,18)
    text(p,"info",20,92,width-40,22,started.."   ·   "..K.time(duration).."   ·   "..K.count(run.kills,"kill"),C.dim,14)
    text(p,"impact",20,128,width-40,22,"Removes this run’s loot, kills and costs from your totals.",C.ink,14)
    text(p,"warn",20,152,width-40,22,active and "Recording will stop. This cannot be undone." or
      "This cannot be undone.",C.bad,14)
    draw(p.close,width-230,213,92,32,"Cancel",true)
    draw(p.confirm,width-128,213,108,32,"Delete run")
    p.confirm.txt:SetTextColor(unpack(C.bad))
  elseif manual then
    text(p,"name",20,61,width-40,22,"Run name",C.dim,14)
    K.field(p.nameBox,20,87,width-40,34)
    text(p,"info",20,128,width-40,21,"Runs with the same name appear together in your history.",C.ink,14)
    text(p,"current",20,149,width-40,21,p.renaming and "Only this run’s name will change." or
      L.db.current and "Starting this run will save the current one." or "Manual runs continue across zones.",C.partial,13)
    draw(p.close,width-226,184,92,32,"Cancel")
    draw(p.start,width-126,184,106,32,p.renaming and "Save name" or "Start run",true)
  else
    local x=20
    for i,field in ipairs(p.fields) do
      local widthField=({225,68,145})[i]
      text(p,"name"..i,x,70,widthField,22,({"Item ID or link","Used","Copper per unit"})[i],C.dim,14)
      K.field(field,x,96,widthField,34)
      x=x+widthField+9
    end
    text(p,"guide",20,143,width-40,22,"Leave the price blank to use your current cost estimate.",C.ink,14)
    text(p,"error",20,167,width-40,22,p.failed and "Use a valid item, quantity and optional whole copper amount."
      or "This adds to the amount already recorded in this run.",p.failed and C.bad or C.dim,13)
    draw(p.close,width-226,213,92,32,"Cancel")
    draw(p.save,width-126,213,106,32,"Add usage",true)
  end
end
