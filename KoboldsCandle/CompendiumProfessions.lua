-- Live profession directory. Reuse the wiki's sliced readers, without adding
-- index rows to the shared visit state or persisting character data there.
local NS = KoboldsCandleNS
local Items=NS.CompendiumItemActions
local PD = NS.WikiProfData
local P={}
NS.CompendiumProfessions=P
local floor,min,max=math.floor,math.min,math.max
local gold,dim,ink,blue={1,.82,.48},{.73,.66,.54},{.94,.88,.78},{.42,.72,1}
local stripe,well,chosen={.14,.11,.09},{.085,.07,.055},{.25,.19,.12}
local qualities={[2]={.55,.92,.3},[3]={.35,.68,1},[4]={.76,.50,1}}
function P.icon(id)
  if not id then return end
  local db=rawget(_G,"KoboldDB")
  local it=db and db.item and db.item(id)
  local file=it and tonumber(it.icon)
  if file and file>0 then return file end
  return {item=id}
end
function P.quality(id)
  local it=id and PD.item(id)
  return it and qualities[it.quality]
end
function P.craftFacts(r)
  local db=rawget(_G,"KoboldDB")
  local c=db and db.part and db.part("Crafts")
  local info=c and c.shinyLearning and c.shinyLearning(r.spell)
  local green=info and info.green or (r.yellow and r.grey and floor((r.yellow+r.grey)/2))
  local required=info and info.required_spell
  local spec=required and (NS.Wiki.spellName(required) or ("Spell "..required))
  return green,spec,c,info
end
-- The directory and recipe destinations use the same tri-state answer.
-- A skill rank or a false IsSpellKnown alone cannot prove ownership.
function P.learned(env,spell)
  if type(env.recipeKnown)=="function" then
    local ok,answer=pcall(env.recipeKnown,spell)
    if ok and type(answer)=="boolean" then return answer end
  end
  local trade=rawget(_G,"C_TradeSkillUI")
  local read=trade and trade.GetRecipeInfo
  if type(read)=="function" then
    local ok,info=pcall(read,spell)
    if ok and type(info)=="table" and info.recipeID==spell and type(info.learned)=="boolean" then
      return info.learned
    end
  end
  if env.spell and env.spell(spell)==true then return true end
end
local sourceNames={"Trainer only","Pattern only","Trainer or pattern","Automatic or unknown"}
local sourceShort={"Trainer","Pattern","Either","Other"}
local sourceColors={{.45,.77,.94},{.95,.71,.36},{.72,.57,.93},{.58,.52,.43}}
local green={.62,.87,.43}
local function sourceOf(r)
  local trainer=(r.trainers or 0)>0
  local pattern=r.ri and r.ri[1]
  return trainer and (pattern and 3 or 1) or pattern and 2 or 4
end
local function tally(bucket,known)
  bucket.total=bucket.total+1
  if known then bucket.learned=bucket.learned+1
  elseif known==nil then bucket.unknown=bucket.unknown+1 end
end
local function fraction(bucket)
  local n=bucket.learned
  return (bucket.unknown==0 and tostring(n) or n>0 and (n.."+") or "?").." / "..bucket.total
end
local function meter(bucket)
  if bucket.total>0 and (bucket.learned>0 or bucket.unknown==0) then return bucket.learned/bucket.total end
end
local function bucket() return {total=0,learned=0,unknown=0} end
-- One snapshot per profession, discarded on skill / spell changes or a new
-- data job. Never query the client for an entire profession on a scroll.
local snapshots=setmetatable({},{__mode="k"})
local function recipeProgress(recipes,env)
  local data=snapshots[recipes]
  if data and data.total==#recipes and data.known==env.recipeKnown and data.spell==env.spell then return data end
  data=bucket()
  data.sources={bucket(),bucket(),bucket(),bucket()}
  data.status,data.known,data.spell={},env.recipeKnown,env.spell
  for _,r in ipairs(recipes) do
    local learned=P.learned(env,r.spell)
    data.status[r.spell]=learned
    tally(data,learned)
    tally(data.sources[sourceOf(r)],learned)
  end
  snapshots[recipes]=data
  return data
end

-- Simple pooled cells shared by the profession list and recipe plate.
local tradePools=setmetatable({}, {__mode="k"})
function P.canvas(host)
  local skin=NS.Skin
  local pool=tradePools[host] or {}
  tradePools[host]=pool
  local n=0
  -- A cell can select a recipe or reveal sources on a normal click while
  -- exposing the product or reagent itself for tooltip and chat purposes.
  local function cell(x,y,w,h,text,action,tip,art,colour,bg,role,align,iconSize,item)
    n=n+1
    local c=pool[n]
    if not c then
      local b=CreateFrame("Button",nil,host)
      c={button=b,fill=skin.rect(b,well),text=skin.text(b,"body"),pic=b:CreateTexture(nil,"ARTWORK")}
      pool[n]=c
      c.fill:SetAllPoints(b)
      skin.rect(b,gold,"HIGHLIGHT",0,.1):SetAllPoints(b)
      c.text:SetWordWrap(false)
      Items.wire(b,function()
        if not Items.leave(b) then skin.tipHide() end
        if c.action then NS.Redesign.activate(c.action) end
      end)
      b:SetScript("OnEnter",function() if not Items.enter(b) and c.tip then c.hover=true skin.tipShow(b,c.tip) end end)
      b:SetScript("OnLeave",function() c.hover=nil if not Items.leave(b) then skin.tipHide() end end)
      b:SetScript("OnHide",function()
        if c.hover then skin.tipHide() end
        Items.bind(b,nil)
        c.action,c.tip,c.hover=nil,nil,nil
      end)
    end
    local b=c.button
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT",host,"TOPLEFT",floor(x),-floor(y))
    b:SetSize(max(1,floor(w)),max(1,floor(h)))
    b:Show()
    if c.bar then c.bar:Hide() end
    if c.track then c.track:Hide() end
    if c.rim then c.rim:Hide() end
    if c.thumb then c.thumb:Hide() end
    if c.hover and c.tip~=tip then skin.tipHide() c.hover=nil end
    c.action,c.tip=action,type(tip)=="string" and {tip} or tip
    if type(action)=="table" and action.kind=="item" then item=action.id end
    local note=c.tip and c.tip[2]
    Items.bind(b,item,c.tip or text,nil,note)
    b:EnableMouse(action~=nil or tip~=nil or item~=nil)
    skin.fill(c.fill,bg or well)
    local a=art and NS.WikiPage.icon(art)
    local left=6
    c.pic:Hide()
    if a and (a.file or a.atlas) then
      local size=min(iconSize or h-4,h-4)
      local inset=iconSize and 9 or 3
      local top=floor((h-size)/2)
      if iconSize then
        c.rim=c.rim or skin.rect(b,{.29,.23,.15},"BORDER")
        c.rim:ClearAllPoints()
        c.rim:SetPoint("TOPLEFT",b,"TOPLEFT",inset-1,1-top)
        c.rim:SetSize(size+2,size+2)
        c.rim:Show()
      end
      if a.file then c.pic:SetTexture(a.file) c.pic:SetTexCoord(.06,.94,.06,.94)
      else c.pic:SetAtlas(a.atlas) end
      c.pic:ClearAllPoints()
      c.pic:SetPoint("TOPLEFT",b,"TOPLEFT",inset,-top)
      c.pic:SetSize(size,size)
      c.pic:Show()
      left=size+inset+(iconSize and 9 or 6)
    end
    local t=c.text
    if c.role~=(role or "body") then
      c.role=role or "body"
      skin.font(t,c.role)
    end
    t:ClearAllPoints()
    t:SetJustifyH(align or "LEFT")
    t:SetPoint("TOPLEFT",b,"TOPLEFT",left,0)
    t:SetSize(max(1,w-left-3),h)
    skin.ink(t,colour or ink)
    local label=tostring(text or "")
    t:SetText(label)
    if (t:GetStringWidth() or 0)>w-left-3 and #label>3 then
      local lo,hi=0,#label
      while lo+1<hi do
        local mid=floor((lo+hi)/2)
        local sample=label:sub(1,mid):gsub("[\194-\244][\128-\191]*$","")
        t:SetText(sample.."…")
        if (t:GetStringWidth() or 0)>w-left-3 then hi=mid else lo=mid end
      end
      t:SetText(label:sub(1,lo):gsub("[\194-\244][\128-\191]*$","").."…")
    end
    return c
  end
  return cell,function()
    for i=n+1,#pool do pool[i].button:Hide() end
  end
end
function P.bar(c,ratio,color,full)
  if ratio then
    local b=c.button
    c.bar=c.bar or NS.Skin.rect(b,gold,"OVERLAY")
    c.track=c.track or NS.Skin.rect(b,{.06,.05,.04},"BORDER")
    NS.Skin.fill(c.bar,color or gold)
    local width=full and b:GetWidth()-12 or min((b:GetWidth() or 12)-11,94)
    local offset=full and 2 or max(1,floor((b:GetHeight()-22)/2))
    c.track:ClearAllPoints()
    c.track:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-3,offset)
    c.track:SetSize(width,3)
    c.track:Show()
    c.bar:ClearAllPoints()
    c.bar:SetPoint("BOTTOMLEFT",c.track,"BOTTOMLEFT",0,0)
    c.bar:SetSize(max(1,floor(width*ratio)),3)
    if ratio>0 then c.bar:Show() else c.bar:Hide() end
  elseif c.bar then c.bar:Hide() end
end
function P.keyboard(m,s,rows,refresh)
  m.onKey=function(key)
    if #rows==0 then return end
    local i=1
    for j,r in ipairs(rows) do if r.action==m.activeAction then i=j break end end
    if key=="ENTER" then NS.Redesign.activate(rows[i].action)
    elseif key=="UP" or key=="DOWN" then
      local r=rows[max(1,min(#rows,i+(key=="UP" and -1 or 1)))]
      m.activeAction=r.action
      s.tradePick,s.tradeOffset=r.key,0
      refresh()
    end
  end
end
local surface,shade,drawer={.065,.056,.049},{.095,.085,.076},{.16,.13,.105}
local function search(host,key,x,y,w,model)
  local e=rawget(host,key)
  if not e then
    e=NS.Skin.editBox(host,"pgBody")
    host[key]=e
    e.hint=NS.Skin.text(e,"pgBody",dim)
    e.hint:SetPoint("LEFT",e,"LEFT",6,0)
    e:SetScript("OnHide",function(box) box:ClearFocus() box.handler=nil end)
    e:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
    e:SetScript("OnArrowPressed",function(box,k)
      if box.handler and box.handler.onKey then box.handler.onKey(k) end
    end)
    e:SetScript("OnEnterPressed",function(box)
      box:ClearFocus()
      if box.handler and box.handler.activeAction then NS.Redesign.activate(box.handler.activeAction) end
    end)
    e:SetScript("OnTextChanged",function(box,user)
      if user~=false and not rawget(box,"muting") and box.handler then box.handler.filter.change(box:GetText()) end
    end)
  end
  e.handler=model
  e:ClearAllPoints()
  e:SetPoint("TOPLEFT",host,"TOPLEFT",x,-y)
  e:SetSize(w,26)
  e:Show()
  local value=model.filter.value
  if e:GetText()~=value then e.muting=true e:SetText(value) e.muting=nil end
  e.hint:SetWidth(w-10)
  e.hint:SetWordWrap(false)
  e.hint:SetText(value=="" and model.filter.placeholder or "")
end
local function directoryTools(host,w,m)
  local skin=NS.Skin
  local cell,finish=P.canvas(host)
  local function button(t,x,y,width,tab)
    local c=cell(x,y,width,24,t.label,t.action,nil,nil,t.active and gold or tab and dim or ink,
      tab and well or t.active and chosen or surface,"pgBody","CENTER")
    if not tab and not c.edge then c.edge=skin.edge(c.button,{.28,.22,.15}) end
    if tab then cell(x+6,y+23,width-12,2,"",nil,nil,nil,nil,t.active and gold or well) end
  end
  local width=min(320,w-667)
  local x=w-286-width
  cell(0,3,130,39,m.title,nil,nil,nil,ink,well,"pgTitle")
  button(m.tabs[1],134,10,120,true)
  button(m.tabs[3],258,10,91,true)
  search(host,"edit",x,9,width,m)
  button(m.tabs[2],w-280,10,52)
  button(m.tabs[5],w-223,10,52)
  local trade=m.tabs[4]
  cell(w-165,6,165,32,trade.label,trade.action,trade.tip,236994,gold,drawer,"pgBody","LEFT",22)
  -- Leave the optional caption last so resizing keeps the framed buttons in their pool slots.
  if w>=1100 then cell(355,9,x-361,26,m.subtitle,nil,m.subtitle,nil,dim,well,"pgBody","RIGHT") end
  finish()
  return 49
end

local function sourceMenu(host,x,y,width,d)
  local menu=rawget(host,"sourceMenu")
  if not menu then
    menu=CreateFrame("Frame",nil,host)
    host.sourceMenu=menu
    menu.options={}
    host:SetScript("OnHide",function() NS.Window.popupClose(menu) end)
    menu:Hide()
    menu:EnableMouse(true)
    NS.Skin.rect(menu,drawer):SetAllPoints(menu)
    NS.Skin.edge(menu,{.41,.31,.2})
  end
  local function close() NS.Skin.tipHide() end
  if not NS.Window.popup(menu,close,"recipe sources") then return end
  menu:ClearAllPoints()
  menu:SetPoint("TOPRIGHT",host,"TOPLEFT",x,-y)
  menu:SetSize(width,164)
  local cell,finish=P.canvas(menu)
  local heading=cell(4,4,width-68,24,"Source",nil,nil,nil,gold,drawer,"pgSub")
  local count=cell(width-64,4,60,24,"Recipes",nil,nil,nil,gold,drawer,"pgSub","RIGHT")
  heading.button:SetFrameLevel(menu:GetFrameLevel()+1)
  count.button:SetFrameLevel(menu:GetFrameLevel()+1)
  for i=0,4 do
    local source=i>0 and i or nil
    local label=sourceNames[i] or "All sources"
    local tally=source and d.progress.sources[i] or d.progress
    local function pick()
      NS.Window.popupClose(menu)
      d.set("previewSource",source)
    end
    local bg=d.source==source and chosen or well
    local tip={label,fraction(tally).." learned"}
    local rowY=29+i*26
    local a=cell(4,rowY,width-68,25,label,pick,tip,nil,sourceColors[i] or ink,bg,"pgBody")
    local b=cell(width-64,rowY,60,25,tally.total,pick,tip,nil,dim,bg,"pgBody","RIGHT")
    menu.options[i]=a.button
    a.button:SetFrameLevel(menu:GetFrameLevel()+1)
    b.button:SetFrameLevel(menu:GetFrameLevel()+1)
  end
  finish()
end

-- Store the keyboard cursor on the originating visit before opening a
-- destination. Wheel scrolling alone intentionally leaves the cursor alone.
local function rowAction(state,key,index,action)
  if action then
    return function()
      state[key]=index
      NS.Redesign.activate(action)
    end
  end
end

-- One bounded, independently scrolling detail panel. Recipes, people and
-- gathering nodes remain destinations. A profession row only changes selection.
local function drawPreview(host,cell,x,width,h,selected,d,small,s,redraw)
  local banner=small and 46 or 72
  local icon=small and 27 or 38
  local actionWidth=small and 116 or 143
  local name=selected.label
  local destination=d.open or selected.action
  local titleW=width-actionWidth-icon-23
  local skill=selected.cells[1]
  if skill~="Not learned" and skill~="Unknown" then skill="Skill  "..skill end
  cell(x,0,icon+18,banner,"",selected.action,selected.tip,selected.icon,gold,drawer,"pgBody","LEFT",icon)
  cell(x+icon+18,0,titleW,banner/2+3,name,selected.action,selected.tip,nil,ink,drawer,small and "pgHead" or "pgTitle")
  cell(x+icon+18,banner/2+3,titleW,banner/2-3,skill,selected.action,selected.tip,nil,dim,drawer,"pgSub")
  cell(x+width-actionWidth-5,0,actionWidth+5,banner,"",nil,nil,nil,nil,drawer)
  cell(x+width-actionWidth,banner/2-14,actionWidth-5,28,d.tab=="Gathering" and "Open gathering  ›" or "Open profession  ›",destination,
    "Open "..name,nil,gold,well,"pgBody","CENTER")
  local top=banner+3
  local tabWidth=min(128,floor(width/#d.tabs))
  for j,tab in ipairs(d.tabs) do
    local left=x+(j-1)*tabWidth
    cell(left,top,tabWidth-3,24,tab.label,tab.action,nil,nil,tab.active and gold or dim,well,"pgBody","CENTER")
    if tab.active then cell(left+6,top+23,tabWidth-15,2,"",nil,nil,nil,nil,gold) end
  end
  top=top+29
  if d.recipes and d.progress then
    local data=d.progress
    local note=data.unknown>0 and data.unknown.." recipes have unknown learned status." or "Learned / total"
    local sub=small and 19 or 26
    cell(x,top,width-170,sub,"Recipe sources",nil,note,nil,gold,stripe,"pgBody")
    cell(x+width-170,top,170,sub,fraction(data).." learned",nil,note,nil,green,stripe,"pgBody","RIGHT")
    top=top+sub
    local mw=floor((width-6)/2)
    local mh=small and 29 or 39
    for i,title in ipairs(sourceNames) do
      local xx=x+(i-1)%2*(mw+6)
      local yy=top+floor((i-1)/2)*mh
      local b=data.sources[i]
      local tip={title,fraction(b).." learned",b.unknown>0 and b.unknown.." unknown" or "Click to filter"}
      local active=d.source==i
      local bg=active and chosen or stripe
      local function choose() d.set("previewSource",not active and i or nil) end
      cell(xx,yy,mw-71,mh-8,title,choose,tip,nil,active and gold or ink,bg,"pgBody")
      cell(xx+mw-71,yy,71,mh-8,fraction(b),choose,tip,nil,ink,bg,"pgBody","RIGHT")
      local bar=cell(xx,yy+mh-8,mw,8,"",choose,tip,nil,nil,bg)
      P.bar(bar,meter(b) or 0,sourceColors[i],true)
    end
    top=top+mh*2+5
  end
  local tools=0
  if d.recipes and d.progress then
    if d.rank then
      tools=95
      cell(x+width-tools,top,tools,26,"At my skill",d.atSkill,
        "Recipes in your skill range with a chance to improve it.",nil,s.previewAt and gold or ink,s.previewAt and chosen or stripe,"pgBody","CENTER")
    end
    local sw=small and 103 or 165
    if tools>0 then tools=tools+5 end
    local right=x+width-tools
    local menuY=top+27
    local function menu() sourceMenu(host,right,menuY,246,d) end
    host.sourceButton=cell(right-sw,top,sw,26,(small and sourceShort[d.source] or sourceNames[d.source] or "All sources").."  v",
      menu,sourceNames[d.source] or "Filter by recipe source",nil,d.source and gold or ink,stripe,"pgBody","CENTER").button
    tools=tools+sw+5
  end
  search(host,"recipeEdit",x,top,width-tools,d)
  top=top+31
  local inner=width-9
  local columns=d.recipes and {0,inner*.51,inner*.62,inner*.82,inner} or {0,inner*.56,inner}
  local headers=d.recipes and {"Recipe","Skill","Source","Status"} or d.tab=="Gathering" and {"Resource","Profession"} or {"Trainer","Title"}
  local hh=small and 21 or 27
  for i,title in ipairs(headers) do
    local active=d.order==i
    local label=title..(active and (s.previewDesc and " v" or " ^") or "")
    cell(x+columns[i],top,columns[i+1]-columns[i],hh,label,function() d.sort(i) end,
      "Sort by "..title,nil,gold,surface,"pgSub",i==#headers and "RIGHT" or "LEFT")
  end
  top=top+hh
  local size=small and 28 or 39
  local lines=d.lines
  local visible=max(1,floor((h-top-25)/size))
  local limit=max(0,#lines-visible)
  local at=max(0,min(s.tradeOffset or 0,limit))
  d.visible=visible
  local function scroll(offset)
    s.tradeOffset=max(0,min(offset,limit))
    redraw()
  end
  host:EnableMouseWheel(limit>0)
  host:SetScript("OnMouseWheel",limit>0 and function(_,delta) scroll(at-3*delta) end or nil)
  if #lines==0 then cell(x,top,inner,size,d.empty,nil,nil,nil,dim) end
  for i=1,min(visible,#lines-at) do
    local l=lines[i+at]
    local open=rowAction(s,"previewCursor",i+at,l.action)
    local bg=i+at==s.previewCursor and chosen or (i+at)%2==0 and shade or surface
    local yy=top+(i-1)*size
    local pic=l.icon or P.icon(l.item) or (d.recipes and {spell=l.action.id})
    cell(x,yy,columns[2],size-1,l.label,open,l.tip,pic,ink,bg,"pgBody","LEFT",small and 18 or 25,l.item)
    if d.recipes then
      cell(x+columns[2],yy,columns[3]-columns[2],size-1,l.skill or "—",open,l.tip,nil,
        l.skill and d.rank and l.skill>d.rank and {.93,.49,.4} or dim,bg,"pgBody")
      cell(x+columns[3],yy,columns[4]-columns[3],size-1,l.method,rowAction(s,"previewCursor",i+at,l.teachers),l.tip,
        not small and (P.icon(l.pattern) or l.source==1 and 134327) or nil,blue,bg,"pgBody","LEFT",16)
      cell(x+columns[4],yy,columns[5]-columns[4],size-1,l.status,open,l.tip,nil,
        l.learned and green or l.learned==false and gold or dim,bg,"pgBody","RIGHT")
    else
      cell(x+columns[2],yy,columns[3]-columns[2],size-1,l.value,open,l.tip,nil,dim,bg,"pgBody","RIGHT")
    end
  end
  if limit>0 then
    local span=visible*size
    local thumb=max(16,floor(span*visible/#lines))
    local track=cell(x+inner,top,9,span,"",function()
      if not GetCursorPosition then return end
      local _,cy=GetCursorPosition()
      local distance=host:GetTop()-top-cy/host:GetEffectiveScale()-thumb/2
      scroll(floor(distance*limit/(span-thumb)+.5))
    end,nil,nil,nil,surface)
    track.thumb=track.thumb or NS.Skin.rect(track.button,dim,"ARTWORK")
    track.thumb:ClearAllPoints()
    track.thumb:SetPoint("TOPLEFT",track.button,"TOPLEFT",2,-floor((span-thumb)*at/limit))
    track.thumb:SetSize(5,thumb)
    track.thumb:Show()
  end
  local range=#lines>0 and (at+1).."–"..min(#lines,at+visible).." of "..#lines or ""
  cell(x,h-23,width-145,23,range,nil,nil,nil,dim,surface,"pgSub")
  cell(x+width-145,h-23,145,23,d.tab=="Gathering" and "All resources  ›" or "All "..d.tab:lower().."  ›",
    destination,nil,nil,blue,surface,"pgBody","RIGHT")
end

local function showDirectory(m,ctx,featured)
  local s=ctx.state
  local selected
  local display={Primary={},Secondary={}}
  for _,group in ipairs({"Primary","Secondary"}) do
    for _,r in ipairs(m.rows) do
      if r.cells[5]==group then
        table.insert(display[group],r)
        display[#display+1]=r
        if r.key==s.tradePick then selected=r end
      end
    end
  end
  selected=selected or display[1]
  if selected then
    -- Pin the initial selection too. Sorting should not switch professions.
    s.tradePick=selected.key
    selected.selected=true
    m.activeAction=selected.action
    m.detail=featured[selected](selected)
  end
  P.keyboard(m,s,display,ctx.refresh)
  m.custom=function(host,w,h)
    local cell,finish=P.canvas(host)
    local left=floor(w*.45)
    local x=left+10
    local head=ctx.small and 23 or 37
    local section=ctx.small and 23 or 34
    local rh=min(60,floor((h-head-2*section)/max(1,#display)))
    local cols={0,floor(left*.4),floor(left*.61),floor(left*.83),left}
    for j,label in ipairs({"Profession","Skill","Recipes","Trainers"}) do
      local key=j
      local active=(s.sort or 1)==key
      local tip=j==3 and "Learned / total. A plus indicates a partial count, ? means unknown." or "Sort by "..label
      local function sort()
        s.reverse=active and not s.reverse or false
        s.sort=key
        ctx.refresh()
      end
      local sub=j==3 and not ctx.small and 17 or 0
      cell(cols[j],0,cols[j+1]-cols[j],head-sub,label..(active and (s.reverse and " v" or " ^") or ""),
        sort,tip,nil,active and gold or dim,surface,"pgSub",j>1 and "RIGHT" or "LEFT")
      if sub>0 then cell(cols[j],head-sub,cols[j+1]-cols[j],sub,"Learned / total",sort,tip,nil,dim,surface,"line","RIGHT") end
    end
    local y=head
    for _,group in ipairs({"Primary","Secondary"}) do
      local list=display[group]
      if #list>0 then
        cell(0,y,left,section,group.."  |cffceb079"..#list.."|r",nil,nil,nil,gold,stripe,"pgHead")
        y=y+section
      end
      for i,r in ipairs(list) do
        local bg=selected==r and chosen or i%2==1 and shade or surface
        local pad=selected==r and 2 or 0
        if pad>0 then cell(0,y,pad,rh,"",nil,nil,nil,nil,gold) end
        cell(pad,y,cols[2]-pad,rh,r.label,r.pick,r.tip,r.icon,ink,bg,"pgBody","LEFT",ctx.small and 18 or 26)
        for j=2,4 do
          local val=r.cells[j-1]
          if val=="Not learned" or val=="-" then val="—" end
          local data=j==3 and r.progressData
          local tip="Preview "..r.label
          if data then
            val=fraction(data)
            tip=val.." learned"..(data.unknown>0 and " · "..data.unknown.." unknown" or "")
          end
          local c=cell(cols[j],y,cols[j+1]-cols[j],rh,val,r.pick,tip,nil,
            data and data.learned>0 and green or ink,bg,"pgBody","RIGHT")
          if j==2 then P.bar(c,r.progress)
          elseif data then P.bar(c,meter(data),green) end
        end
        y=y+rh
      end
    end
    if y<h then cell(0,y,left,h-y,"",nil,nil,nil,nil,surface) end
    if selected then
      drawPreview(host,cell,x,w-x,h,selected,m.detail,ctx.small,s,function() m.custom(host,w,h) end)
    else
      cell(0,32,w,28,m.empty)
      host:SetScript("OnMouseWheel",nil)
      if rawget(host,"recipeEdit") then host.recipeEdit:Hide() end
    end
    finish()
  end
end

-- A search may return hundreds of recipes. Keep only visible rows on the
-- canvas and load their icons on demand. Section headers aren't keyboard stops.
local function showMatches(m,ctx,recipes,materials,resources)
  local s=ctx.state
  local rows,lines={},{}
  if m.partial then lines[1]={label=m.empty} end
  local function group(title,list,sorted)
    if #list==0 then return end
    if not sorted then
      table.sort(list,function(a,b)
        if a.label~=b.label then return a.label<b.label end
        if a.action.id~=b.action.id then return a.action.id<b.action.id end
        return (a.note or "")<(b.note or "")
      end)
    end
    lines[#lines+1]={label=title.."  |cffceb079"..#list.."|r"}
    for _,r in ipairs(list) do
      rows[#rows+1]=r
      r.index,r.line=#rows,#lines+1
      lines[r.line]=r
    end
  end
  for _,kind in ipairs({"Primary","Secondary"}) do
    local list={}
    for _,r in ipairs(m.rows) do
      if r.cells[5]==kind then
        r.note=r.cells[1]=="Not learned" and "No skill recorded" or r.cells[1]
        list[#list+1]=r
      end
    end
    group(kind,list,true)
  end
  group("Recipes",recipes)
  group("Materials",materials)
  group("Gathering",resources)
  m.results=rows
  if not m.partial then m.subtitle=#rows..(#rows==1 and " result" or " results") end
  local index=min(#rows,s.resultIndex or 1)
  m.activeAction=rows[index] and rows[index].action
  if rows[index] then rows[index].selected=true end
  local visible=1
  m.onKey=function(key)
    if key=="ENTER" and m.activeAction then NS.Redesign.activate(m.activeAction)
    elseif #rows>0 and (key=="UP" or key=="DOWN") then
      index=max(1,min(#rows,index+(key=="UP" and -1 or 1)))
      local line=rows[index].line
      s.resultIndex=index
      s.resultTop=max(0,line-visible,min(s.resultTop or 0,line-2))
      ctx.refresh()
    end
  end
  m.custom=function(host,w,h)
    local cell,finish=P.canvas(host)
    if rawget(host,"recipeEdit") then host.recipeEdit:Hide() end
    local size=ctx.small and 23 or 27
    visible=max(1,floor(h/size))
    local limit=max(0,#lines-visible)
    local top=max(0,min(s.resultTop or 0,limit))
    local function scroll(n)
      s.resultTop=max(0,min(n,limit))
      m.custom(host,w,h)
    end
    host:EnableMouseWheel(limit>0)
    host:SetScript("OnMouseWheel",limit>0 and function(_,d) scroll(top-3*d) end or nil)
    local width=w-(limit>0 and 10 or 0)
    if #lines==0 then cell(0,0,w,size,m.empty,nil,nil,nil,dim,surface,"pgBody") end
    for i=1,min(visible,#lines-top) do
      local r=lines[top+i]
      local y=(i-1)*size
      if not r.action then
        cell(0,y,width,size,r.label,nil,nil,nil,gold,surface,"pgHead")
      else
        local open=rowAction(s,"resultIndex",r.index,r.action)
        local bg=r.selected and chosen or (top+i)%2==0 and stripe or shade
        local split=floor(width*(r.uses and .36 or .56))
        local tip={r.label,r.note}
        local art=r.icon or P.icon(r.item) or (r.action.kind=="recipe" and {spell=r.action.id})
        cell(0,y,split,size,r.label,open,tip,art,
          ink,bg,"pgBody","LEFT",size-7,r.item)
        if r.uses then
          local pos=width
          for j=#r.uses,1,-1 do
            local trade=r.uses[j]
            local span=min(floor((width-split)/#r.uses),18+#trade.label*7)
            pos=pos-span
            cell(pos,y,span,size,trade.label,rowAction(s,"resultIndex",r.index,trade.action),{"Find in "..trade.label,r.label},nil,blue,bg,"pgSub","RIGHT")
          end
          if pos>split then cell(split,y,pos-split,size,"",open,tip,nil,nil,bg,nil,nil,nil,r.item) end
        else
          cell(split,y,width-split,size,r.note,open,tip,nil,dim,bg,"pgSub","RIGHT",nil,r.item)
        end
      end
    end
    if limit>0 then
      local thumb=max(16,floor(h*visible/#lines))
      local track=cell(width,0,10,h,"",function()
        if not GetCursorPosition then return end
        local _,cy=GetCursorPosition()
        scroll(floor((host:GetTop()-cy/host:GetEffectiveScale()-thumb/2)*limit/(h-thumb)+.5))
      end,nil,nil,nil,surface)
      track.thumb=track.thumb or NS.Skin.rect(track.button,dim,"ARTWORK")
      track.thumb:ClearAllPoints()
      track.thumb:SetPoint("TOPLEFT",track.button,"TOPLEFT",3,-floor((h-thumb)*top/limit))
      track.thumb:SetSize(4,thumb)
      track.thumb:Show()
    end
    finish()
  end
end
local function skill(env,id)
  local n = env.skill and tonumber(env.skill[id])
  if not n or n<=0 then
    if n==0 or env.skillAll then return "Not learned" end
    return "Unknown"
  end
  -- A recorded skill level alone cannot tell us which training cap was learned.
  local trade = rawget(_G,"C_TradeSkillUI")
  local read = trade and trade.GetProfessionInfoBySkillLineID
  if type(read)=="function" then
    local ok,info = pcall(read,id)
    local cap = ok and type(info)=="table" and tonumber(info.maxSkillLevel)
    if cap and cap>=n and tonumber(info.skillLevel)==n then return n.." / "..cap,n/cap,true end
  end
  local profs,info=rawget(_G,"GetProfessions"),rawget(_G,"GetProfessionInfo")
  if type(profs)=="function" and type(info)=="function" then
    local indexes={pcall(profs)}
    if indexes[1] then
      for i=2,7 do
        if type(indexes[i])=="number" then
          local ok,_,_,level,limit,_,_,line=pcall(info,indexes[i])
          if ok and line==id and level==n and type(limit)=="number" and limit>=n then
            return n.." / "..limit,n/limit,true
          end
        end
      end
    end
  end
  return tostring(n),nil,true
end
P.skill=skill
local function has(s,q)
  return tostring(s or ""):lower():find(q,1,true)~=nil
end
local facts=setmetatable({}, {__mode="k"})
local function recipeInfo(r)
  local cached=facts[r]
  if cached then return cached end
  local green,spec,c,learning=P.craftFacts(r)
  local reagents={}
  for _,a in ipairs(r.mats or {}) do
    local v=PD.item(a.item)
    reagents[#reagents+1]=(a.count or 1).." "..(v and v.name or ("Item "..a.item))
  end
  local method="Unknown"
  if sourceOf(r)==3 then method="Either"
  elseif (r.trainers or 0)>0 then method="Trainer"
  elseif learning and learning.method=="automatic" then method="Automatic"
  elseif r.ri and r.ri[1] then
    method="Pattern"
    local pattern=r.ri[1]
    if c and c.sellers and #(c.sellers(pattern) or {})>0 then method="Vendor"
    else
      local cp=KoboldDB and KoboldDB.part("Compendium")
      for _,quest in ipairs(cp and cp.questsOf and cp.questsOf("item",pattern) or {}) do
        if quest.role=="reward" or quest.role=="choice" then method="Quest" break end
      end
      if method=="Pattern" then
        local world=KoboldDB and KoboldDB.raw and KoboldDB.raw.world
        if world and world.drops and world.drops[pattern] then method="Drop" end
      end
    end
  end
  local label=r.name or ("Recipe "..r.spell)
  local it=r.item and PD.item(r.item)
  local kind=it and NS.WikiItem and NS.WikiItem.kindOf(it.class,it.subclass) or ""
  local all=table.concat(reagents,", ")
  local info={green=green,spec=spec,method=method,kind=kind,quality=P.quality(r.item),
    words=table.concat({label,kind,method,spec or "",all}," "):lower(),
    materials=all,label=label,first=reagents[1] or "—",second=reagents[2],n=#reagents}
  facts[r]=info
  return info
end
local function coloured(hex,v)
  if v==nil then return "—" end
  return "|cff"..hex..v.."|r"
end
local function recipeRow(r,info,small,rank,ctx)
  local name=info.label
  local first,n=info.first,1
  if info.second and #first+#info.second<=(small and 25 or 43) then
    first,n=first..", "..info.second,2
  end
  if info.n>n then first=first.." +"..(info.n-n) end
  local verified=r.learnFrom~="client" and r.learnAt or nil
  local cells={coloured(rank and verified and verified>rank and "e97666" or "ffbb70",verified),
    coloured("ffdf55",r.yellow),coloured("78df63",info.green),coloured("b1aaa3",r.grey),first,info.spec and (info.method.." *") or info.method}
  if not small then table.insert(cells,2,info.kind) end
  local tip={name,"Learned from: "..info.method}
  if info.spec then tip[#tip+1]="Specialization: "..info.spec end
  if info.materials~="" then tip[#tip+1]=info.materials end
  local links={}
  local expanded=ctx.state.reagents==r.spell
  if info.n>0 then
    local index=#cells-1
    cells[index]=expanded and "Hide reagents" or first
    links[index]=function()
      if expanded then ctx.state.reagents=nil else ctx.state.reagents=r.spell end
      ctx.refresh()
    end
  end
  if info.method~="Unknown" and info.method~="Automatic" then
    links[#cells]={kind="recipe",id=r.spell,variant="teachers"}
  end
  return {label=name,action={kind="recipe",id=r.spell},tip=tip,cellActions=links,
    item=r.item,itemNote=r.item and table.concat(tip,"\n",2) or nil,
    icon=P.icon(r.item) or {spell=r.spell},colour=info.quality,
    cells=cells,rank=verified or 9999,kind=info.kind}
end
local function trainerRow(t)
  local map=t.maps and t.maps[1]
  local zone=map and PD.zoneName(map)
  local title=t.title or "Trainer"
  local faction=({A="Alliance",H="Horde",AH="Both"})[t.side] or "Unknown"
  return {label=t.name or ("Trainer "..t.npc),action={kind="person",id=t.npc},tip={t.name or "Trainer",title,zone or "Unknown",faction},
    cellActions=zone and {[2]={kind="place",id=map}},
    cells={title,zone or "Unknown",t.recipes or "—",t.maxSkill or "—",faction}}
end
local function filter(ctx,placeholder)
  return {placeholder=placeholder,value=ctx.state.profQuery or "",change=function(s)
    ctx.state.tradePick,ctx.state.tradeOffset,ctx.state.resultIndex=nil,0,nil
    ctx.state.profQuery=s
    ctx.state.scroll,ctx.state.resultTop=0,0
    ctx.refresh()
  end}
end
local function professionPanel(ctx,selected,env,recipes,trainers,resources,ready,craft)
  local s=ctx.state
  if s.previewTrade~=selected.key then
    s.previewTrade=selected.key
    s.previewTab,s.previewSource,s.previewQuery,s.previewAt,s.previewSort,s.previewDesc=nil,nil,nil,nil,nil,nil
    s.previewCursor,s.tradeOffset=nil,0
  end
  local d={title=selected.label,icon=selected.icon,tabs={},lines={},
    progress=selected.progressData or craft and recipeProgress(recipes,env)}
  local level=env.skill and tonumber(env.skill[selected.key])
  if level and level>0 then d.rank=level end
  function d.set(key,value)
    s[key],s.tradeOffset,s.previewCursor=value,0,nil
    if key=="previewTab" then
      s.previewQuery,s.previewSource,s.previewSort,s.previewDesc,s.previewAt=nil,nil,nil,nil,nil
    end
    ctx.refresh()
  end
  local function tab(name,count)
    d.tabs[#d.tabs+1]={label=name..(count and "  "..count or ""),name=name,action=function()
      if d.tab~=name then d.set("previewTab",name) end
    end}
  end
  tab("Recipes",craft and #recipes)
  tab("Trainers",craft and #trainers)
  if #resources>0 then tab("Gathering",#resources) end
  if craft then
    for _,r in ipairs(recipes) do
      if recipeInfo(r).spec then tab("Specialties") break end
    end
  end
  for _,t in ipairs(d.tabs) do if s.previewTab==t.name then d.tab=t.name end end
  d.tab=d.tab or "Recipes"
  for _,t in ipairs(d.tabs) do t.active=t.name==d.tab end
  d.recipes=d.tab=="Recipes" or d.tab=="Specialties"
  d.filter={value=s.previewQuery or "",placeholder=d.recipes and "Find recipe or material" or "Find "..d.tab:lower(),
    change=function(text) d.set("previewQuery",text) end}
  local term=d.filter.value:lower():match("^%s*(.-)%s*$")
  d.source=s.previewSource
  d.atSkill=function() d.set("previewAt",not s.previewAt) end
  d.empty=not ready and "Reading profession details…" or not craft and d.tab~="Gathering" and "Crafts data unavailable."
    or "No matches. Change the search or filters."
  if d.tab=="Gathering" then
    d.open={kind="gathering",id=selected.key}
    for _,r in ipairs(resources) do
      if has(r.label,term) then
        d.lines[#d.lines+1]={label=r.label,icon=r.icon,item=r.item,value=r.note,action=r.action,tip={r.label,r.note}}
      end
    end
  elseif d.tab=="Trainers" then
    d.open={kind="profession",id=selected.key,variant="trainers"}
    if craft then
      for _,t in ipairs(trainers) do
        local row=trainerRow(t)
        if has(row.label,term) or has(row.cells[1],term) or has(row.cells[2],term) then
          row.value=row.cells[1]
          d.lines[#d.lines+1]=row
        end
      end
    end
  elseif craft then
    if d.tab=="Specialties" then d.open={kind="profession",id=selected.key,variant="specialties"} end
    for _,r in ipairs(recipes) do
      local from=sourceOf(r)
      local skill=r.learnFrom~="client" and r.learnAt or nil
      local inRange=d.rank and skill and skill<=d.rank and r.grey and r.grey>d.rank
      if (not d.source or d.source==from) and (not d.rank or not s.previewAt or inRange) then
        local info=recipeInfo(r)
        if (d.tab=="Recipes" or info.spec) and (term=="" or has(info.words,term) or tostring(r.spell)==term) then
          local learned=d.progress.status[r.spell]
          local pat=r.ri and r.ri[1]
          local method=from==4 and info.method or sourceShort[from]
          local status=learned and "Learned" or learned==false and "Unlearned" or "Unknown"
          local tip={info.label,sourceNames[from],info.spec or info.materials,status}
          d.lines[#d.lines+1]={label=info.label,item=r.item,source=from,skill=skill,
            value=skill and "Skill "..skill or "Skill unknown",learned=learned,status=status,method=method,
            pattern=pat,tip=tip,action={kind="recipe",id=r.spell},
            teachers=from~=4 and {kind="recipe",id=r.spell,variant="teachers"} or nil}
        end
      end
    end
  end
  d.order=s.previewSort or (d.recipes and 2 or 1)
  d.sort=function(key)
    s.previewDesc=d.order==key and not s.previewDesc or false
    d.set("previewSort",key)
  end
  local field=d.recipes and ({"label","skill","method","status"})[d.order] or d.order==1 and "label" or "value"
  table.sort(d.lines,function(a,b)
    if a[field]~=b[field] then
      if not a[field] or a[field]=="Unknown" then return false end
      if not b[field] or b[field]=="Unknown" then return true end
      if s.previewDesc then return a[field]>b[field] end
      return a[field]<b[field]
    end
    if a.label~=b.label then return a.label<b.label end
    return a.action.id<b.action.id
  end)
  local index=min(s.previewCursor or 1,#d.lines)
  d.activeAction=d.lines[index] and d.lines[index].action
  if s.previewCursor and d.lines[index] then d.lines[index].selected=true end
  d.onKey=function(key)
    if #d.lines==0 or (key~="UP" and key~="DOWN") then return end
    local nextIndex=max(1,min(#d.lines,index+(key=="UP" and -1 or 1)))
    s.previewCursor=nextIndex
    s.tradeOffset=max(0,nextIndex-(d.visible or 1),min(s.tradeOffset or 0,nextIndex-1))
    ctx.refresh()
  end
  return d
end
local function directory(ctx,D,env)
  local state=ctx.state
  local function mine(value)
    return function()
      state.mine=value
      state.scroll,state.tradeOffset,state.resultIndex,state.resultTop=0,0,nil,0
      ctx.refresh()
    end
  end
  local m={title="Professions",rows={},
    filter=filter(ctx,"Profession, recipe or material"),
    tabs={{label="All professions",active=true,action=mine(false)},
          {label="Mine",active=state.mine,action=mine(not state.mine)},
          {label="Gathering",action={kind="gathering"}},
          {label="Merchant's Favor",action={kind="writs"},tip="Crates and writs"}},
    columns={{label="Profession",width=3},{label="Skill",width=1.8},{label="Recipes"},{label="Trainers"},{label="Sources"},{label="Type",width=1.4}},
    empty=state.mine and "No matching learned professions" or "No matching professions"}
  m.tabs[#m.tabs+1]={label="Reset",action=function()
    state.mine,state.sort,state.reverse=nil,nil,nil
    state.previewTrade,state.previewTab,state.previewSource,state.previewQuery,state.previewAt,state.previewSort=nil,nil,nil,nil,nil,nil
    m.filter.change("")
  end}
  local term=m.filter.value:match("^%s*(.-)%s*$")
  local q=term:lower()
  local missing=D.missing or {}
  local craft=D.ready and not missing.crafts
  local featured={}
  local materials,seen={},{}
  local foundRecipes,foundResources={},{}
  for _,p in ipairs(PD.PROFS) do
    local rank,progress,known=skill(env,p.id)
    if known or not state.mine then
      local name=PD.name(p.id) or ("Profession "..p.id)
      local of=D.of[p.id] or {}
      local recipes,trainers=of.recipes or {},of.trainers or {}
      local include=has(name,q)
      local gathered={}
      if craft and q~="" then
        for _,r in ipairs(recipes) do
          if has(r.name,q) then
            foundRecipes[#foundRecipes+1]={label=r.name,item=r.item,note=name,action={kind="recipe",id=r.spell}}
          end
          for _,a in ipairs(r.mats or {}) do
            if seen[a.item]==nil then
              local v=PD.item(a.item)
              seen[a.item]=v~=nil and has(v.name,q) and
                {label=v.name,icon=P.icon(a.item),item=a.item,action={kind="item",id=a.item},uses={}}
              if seen[a.item] then
                materials[#materials+1]=seen[a.item]
              end
            end
            local mat=seen[a.item]
            if mat then
              if mat.lastTrade~=p.id then
                mat.lastTrade=p.id
                mat.uses[#mat.uses+1]={label=name,action={kind="profession",id=p.id,variant="find:"..term}}
                mat.note=mat.note and (mat.note..", "..name) or name
              end
            end
          end
        end
      end
      local resources={}
      for _,src in ipairs(of.sources or {}) do
        local function resource(label,id,item)
          if label and not gathered[label] then
            gathered[label]=true
            if include or has(label,q) then
              resources[#resources+1]={label=label,icon=P.icon(item),item=item,note=name,
                -- Gathering indexes ore and herbs by node, skins and fish by yield item.
                action={kind="node",id=id or item}}
              if q~="" and has(label,q) then foundResources[#foundResources+1]=resources[#resources] end
            end
          end
        end
        if src.kind=="node" then
          resource(src.name,src.src,src.items and src.items[1] and src.items[1].item)
        else
          for _,it in ipairs(src.items or {}) do
            resource((PD.item(it.item) or {}).name,nil,it.item)
          end
        end
      end
      if include then
        local function preview(row)
          return professionPanel(ctx,row,env,recipes,trainers,resources,D.ready,craft)
        end
        local row={key=p.id,label=name,icon={key="skill:"..p.id},progress=progress,
          progressData=known and craft and recipeProgress(recipes,env) or nil,
          pick=function()
            if state.tradePick==p.id then return end
            state.tradePick,state.tradeOffset=p.id,0
            ctx.refresh()
          end,
          action={kind="profession",id=p.id},
          order=(known and 0 or 2)+(p.kind=="primary" and 0 or 1),
          tip={name,p.kind=="primary" and "Primary" or "Secondary",rank},
          cells={rank,craft and #recipes or "-",craft and #trainers or "-",
            D.ready and not missing.compendium and of.sources and #resources or "-",
            p.kind=="primary" and "Primary" or "Secondary"}}
        m.rows[#m.rows+1]=row
        featured[row]=preview
      end
    end
  end
  table.sort(m.rows,function(a,b)
    if a.order~=b.order then return a.order<b.order end
    if state.sort then
      local j=state.sort-1
      local function value(row)
        if j==0 then return row.label end
        return tonumber(tostring(row.cells[j]):match("^%d+")) or -1
      end
      local x,y=value(a),value(b)
      if x~=y then return (state.reverse and x>y) or (not state.reverse and x<y) end
    end
    return a.label<b.label
  end)
  m.subtitle=not D.ready and "Reading profession details..." or
    (missing.crafts or missing.compendium) and "Some profession data unavailable" or
    (#m.rows.." professions")
  m.toolbarKey="professionTools"
  m.toolbar=function(host,w) return directoryTools(host,w,m) end
  m.customKey="professionDirectory"
  if q~="" then
    m.partial=not D.ready or missing.crafts or missing.compendium
    if not m.partial then m.subtitle=#m.rows..(#m.rows==1 and " result" or " results") end
    m.empty=not D.ready and m.subtitle or missing.crafts and "Crafts data unavailable."
      or missing.compendium and "Gathering data unavailable."
      or state.mine and "No matches in learned professions."
      or "No matching professions, recipes, materials or gathering resources."
    if #foundRecipes+#materials+#foundResources>0 or #m.rows==0 then
      showMatches(m,ctx,foundRecipes,materials,foundResources)
      return m
    end
  end
  showDirectory(m,ctx,featured)
  return m
end
-- A location link from a recipe or gathering source keeps the native
-- map's selected pin, zoom and return path. The rows use the shell pool.
local function locationPanel(ctx,map)
  local s,view=ctx.state,map.embed
  local selected=view.selected
  local lines={{label=map.zone,action={kind="place",id=map.map}}}
  if selected then
    lines[#lines+1]={label=selected.name,value=selected.where,tip=selected.name}
    if selected.catch then lines[#lines+1]={label=selected.catch} end
    if selected.link then
      lines[#lines+1]={label=selected.link.kind=="creature" and "Open creature" or "All yields",action=selected.link}
    end
  end
  local m={title=ctx.model.title,subtitle=ctx.model.sub,rows={},rowHeight=ctx.small and 26 or 32,
    icon={key="skill:"..ctx.id},tabs=NS.CompendiumModel.tabs(ctx.model),detailWidth=.48,
    detail={title=map.zone,map=map,lines=lines},empty="No matching locations.",
    filter={value=s.locations or "",placeholder="Resource or coordinates",
      change=function(text) s.locations,s.scroll=text,0 ctx.refresh() end},
    columns={{label=view.title or "Resource",width=4.4},{label="#",width=1},{label="Location",width=2.3}}}
  local term=m.filter.value:lower()
  for _,r in ipairs(view.rows or {}) do
    if has(r.name,term) or has(r.where,term) or tostring(r.number)==term then
      local id=r.id
      m.rows[#m.rows+1]={label=r.name,key=id,cells={r.number,r.where},selected=selected and selected.id==id,
        tip={r.name,r.where},action=function() NS.Wiki.pick("mapChoice",{id=id}) end}
    end
  end
  local function zoom(n) return function() NS.Wiki.pick("mapZoom",n) end end
  for _,n in ipairs({1,2,4}) do
    m.tabs[#m.tabs+1]={label=n.."×",active=view.zoom==n,action=zoom(n)}
  end
  if view.group then
    m.tabs[#m.tabs+1]={label="All locations",action=function() NS.Wiki.pick("mapChoice",nil) end}
  end
  return m
end
local function profession(ctx,D,env)
  local id=tonumber(ctx.id)
  local of=D.of[id]
  local section=ctx.model and ctx.model.sections and ctx.model.sections[1]
  local map=section and section.kind=="map" and section.map
  if map and map.embed then return locationPanel(ctx,map) end
  -- A directory match by recipe or material seeds only this visit. A deliberate
  -- clear in the profession, including after Back, stays cleared.
  local query=type(ctx.variant)=="string" and ctx.variant:match("^find:(.*)$")
  local tabVisit=ctx.variant=="trainers" or ctx.variant=="specialties"
  if (ctx.variant and not query and not tabVisit) or not of then return NS.CompendiumModel.make(ctx) end
  local state=ctx.state
  if tabVisit and not state.opened then
    state.opened,state.trainers,state.special=true,ctx.variant=="trainers",ctx.variant=="specialties"
  end
  if query and state.profQuery==nil then state.profQuery=query end
  local gather,group
  for _,p in ipairs(PD.PROFS) do if p.id==id then gather,group=p.src,p.kind end end
  local function tab(trainers,special)
    return function()
      local previous=state.trainers and "trainers" or state.special and "specialties" or "recipes"
      local nextTab=trainers and "trainers" or special and "specialties" or "recipes"
      if previous==nextTab then return end
      state.panes=state.panes or {}
      state.panes[previous]={query=state.profQuery,scroll=state.scroll}
      local saved=state.panes[nextTab] or {}
      state.trainers,state.special=trainers,special
      state.scroll,state.profQuery=saved.scroll or 0,saved.query or ""
      ctx.refresh()
    end
  end
  local rank=skill(env,id)
  local m={title=PD.name(id),subtitle="Skill  "..rank,icon={key="skill:"..id},rows={},
    tabs={{label="Recipes",active=not state.trainers and not state.special,action=tab(false)},
          {label="Trainers",active=state.trainers,action=tab(true)},
          {label="Professions",action={kind="profs"}}},
    filter=filter(ctx,state.trainers and "Trainer" or "Recipe or material")}
  m.iconBar={}
  for _,p in ipairs(PD.PROFS) do
    m.iconBar[#m.iconBar+1]={icon={key="skill:"..p.id},active=p.id==id,tip=PD.name(p.id),
      action={kind="profession",id=p.id}}
  end
  local level=env.skill and tonumber(env.skill[id])
  if gather then
    table.insert(m.tabs,3,{label="Gathering",action={kind="gathering",id=id}})
  end
  if not D.ready or (D.missing and D.missing.crafts) then
    m.empty=D.ready and "Crafting data unavailable." or "Reading profession details..."
    return m
  end
  local q=m.filter.value:lower()
  m.rowHeight=ctx.small and 26 or 31
  local recipes=of.recipes or {}
  m.tabs[1].count=#recipes
  m.tabs[2].count=#(of.trainers or {})
  for _,r in ipairs(recipes) do
    if recipeInfo(r).spec then
      table.insert(m.tabs,#m.tabs,{label="Specialties",active=state.special,action=tab(false,true)})
      break
    end
  end
  m.subtitle=(group=="primary" and "Primary" or "Secondary").."   ·   Skill "..rank
  if state.trainers then
    m.cursorKey="trainers:"..id..":"..q
    m.columns={{label="Trainer",width=3},{label="Title",width=3},{label="Place",width=2.7},{label="Recipes",width=1.1},{label="Max skill",width=1.2},{label="Side",width=1.25}}
    local order=state.trainerOrder or 3
    for i,col in ipairs(m.columns) do
      col.active,col.desc=i==order,state.trainerDesc
      col.action=function()
        state.trainerDesc=order==i and not state.trainerDesc or false
        state.trainerOrder,state.scroll=i,0
        ctx.refresh()
      end
    end
    m.sides=NS.CompendiumShell.sides(state.side or "both",function(v) state.side,state.scroll=v,0 ctx.refresh() end)
    for _,t in ipairs(of.trainers or {}) do
      local row=trainerRow(t)
      if (t.side~="H" and t.side~="A" or not state.side or state.side=="both" or state.side==t.side)
        and (has(row.label,q) or has(row.cells[1],q) or has(row.cells[2],q)) then m.rows[#m.rows+1]=row end
    end
    table.sort(m.rows,function(a,b)
      local x,y=a.cells[order-1] or a.label,b.cells[order-1] or b.label
      if x~=y then
        if x=="—" or x=="Unknown" then return false end
        if y=="—" or y=="Unknown" then return true end
        if state.trainerDesc then return x>y end
        return x<y
      end
      if a.label~=b.label then return a.label<b.label end
      return a.action.id<b.action.id
    end)
  else
    m.cursorKey=(state.special and "specialties:" or "recipes:")..id..":"..q
    m.columns={{label="Recipe",width=4.4},{label="Skill",width=.85},
      {label="Yellow",width=1},{label="Green",width=1},{label="Grey",width=.85},
      {label="Reagents",width=4.5},{label="Learned from",width=1.7}}
    if not ctx.small then table.insert(m.columns,3,{label="Kind",width=1.8}) end
    local hasSkill=level and level>0
    if hasSkill then
      table.insert(m.tabs,#m.tabs,{label="At my skill",active=state.atSkill,action=function()
        state.atSkill,state.scroll=not state.atSkill,0
        ctx.refresh()
      end})
    end
    local low,high,expanded
    for _,r in ipairs(recipes) do
      local info=recipeInfo(r)
      if r.learnFrom~="client" and r.learnAt then low=min(low or r.learnAt,r.learnAt) high=max(high or 0,r.learnAt) end
      local inRange=hasSkill and r.learnFrom~="client" and r.learnAt and r.learnAt<=level and r.grey and r.grey>level
      if (not hasSkill or not state.atSkill or inRange) and (not state.special or info.spec)
        and has(info.words,q) then
        m.rows[#m.rows+1]=recipeRow(r,info,ctx.small,hasSkill and level,ctx)
        if state.reagents==r.spell then expanded=r end
      end
    end
    if low then m.subtitle=m.subtitle.."   ·   Recipes "..low.."–"..high end
    for i,key in ipairs({"label","rank","kind"}) do
      if i<3 or not ctx.small then
        local col=m.columns[i]
        col.active=(state.sortRecipe or "rank")==key
        col.desc=state.reverseRecipe
        col.action=function()
          state.reverseRecipe=col.active and not state.reverseRecipe or false
          state.sortRecipe,state.scroll=key,0
          ctx.refresh()
        end
      end
    end
    m.tabs[#m.tabs+1]={label="Skill colors ?",tip={"Skill: minimum to learn","Yellow: skill-ups become less likely",
      "Green: occasional skill-ups","Grey: no skill-ups","Red: above your skill","* Specialization required"}}
    table.sort(m.rows,function(a,b)
      local field=state.sortRecipe or "rank"
      if a[field]~=b[field] then
        if a[field]==9999 or b[field]==9999 then return b[field]==9999 end
        if state.reverseRecipe then return a[field]>b[field] end
        return a[field]<b[field]
      end
      if a.label~=b.label then return a.label<b.label end
      return a.action.id<b.action.id
    end)
    -- Only the expanded recipe gets item lookups. Keep its children attached
    -- across sort changes and preserve the original recipe link on its name.
    if expanded then
      for i,row in ipairs(m.rows) do
        if row.action.id==expanded.spell then
          for j,a in ipairs(expanded.mats) do
            local mat=PD.item(a.item)
            local title=mat and mat.name or ("Item "..a.item)
            local cells={}
            for k=1,#row.cells do cells[k]="" end
            cells[#cells-1]="Find sources"
            table.insert(m.rows,i+j,{key="reagent:"..expanded.spell..":"..j,label=(a.count or 1).." x "..title,
              action={kind="item",id=a.item},icon=P.icon(a.item),colour=P.quality(a.item),
              cells=cells,tip={title,(a.count or 1).." per craft"},
              cellActions={[#cells-1]={kind="recipe",id=expanded.spell,variant="material:"..a.item}}})
          end
          break
        end
      end
    end
    if hasSkill and state.atSkill then
      m.subtitle=m.subtitle.."  /  Learn level reached, below grey"
      m.empty="No matching recipes in your skill range."
    end
  end
  return m
end
NS.Redesign.register("Professions",function(ctx)
  if not PD or not PD.data then return end
  local env=NS.env and NS.env() or {}
  local D=PD.data()
  if ctx.kind=="profs" then return directory(ctx,D,env) end
  return profession(ctx,D,env)
end)
if NS.on and NS.after then
  local pending=false
  local function invalidate()
    snapshots=setmetatable({},{__mode="k"})
    if pending then return end
    pending=true
    NS.after(0,function()
      pending=false
      if not NS.WikiView.shown() then return end
      local visit=NS.Wiki.current()
      if visit and (visit.kind=="profs" or visit.kind=="profession" or visit.kind=="recipe") then NS.Redesign.refresh() end
    end)
  end
  for _,event in ipairs({"SKILL_LINES_CHANGED","SPELLS_CHANGED","TRADE_SKILL_LIST_UPDATE"}) do NS.on(event,invalidate) end
end
