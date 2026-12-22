-- Live profession directory. Reuse the wiki's sliced readers, without adding
-- index rows to the shared visit state or persisting character data there.
local NS = KoboldsCandleNS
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
-- Simple pooled cells shared by the profession list and recipe plate.
local tradePools=setmetatable({}, {__mode="k"})
function P.canvas(host)
  local skin=NS.Skin
  local pool=tradePools[host] or {}
  tradePools[host]=pool
  local n=0
  local function cell(x,y,w,h,text,action,tip,art,colour,bg,role,align,iconSize)
    n=n+1
    local c=pool[n]
    if not c then
      local b=CreateFrame("Button",nil,host)
      c={button=b,fill=skin.rect(b,well),text=skin.text(b,"body"),pic=b:CreateTexture(nil,"ARTWORK")}
      pool[n]=c
      c.fill:SetAllPoints(b)
      skin.rect(b,gold,"HIGHLIGHT",0,.1):SetAllPoints(b)
      c.text:SetWordWrap(false)
      b:SetScript("OnClick",function()
        skin.tipHide()
        if c.action then NS.Redesign.activate(c.action) end
      end)
      b:SetScript("OnEnter",function() if c.tip then skin.tipShow(b,c.tip) end end)
      b:SetScript("OnLeave",function() skin.tipHide() end)
      b:SetScript("OnHide",function() c.action,c.tip=nil,nil end)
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
    c.action,c.tip=action,type(tip)=="string" and {tip} or tip
    b:EnableMouse(action~=nil or tip~=nil)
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
function P.bar(c,ratio)
  if ratio then
    local b=c.button
    c.bar=c.bar or NS.Skin.rect(b,gold,"OVERLAY")
    c.track=c.track or NS.Skin.rect(b,{.06,.05,.04},"BORDER")
    local width=min((b:GetWidth() or 12)-11,82)
    local offset=max(1,floor((b:GetHeight()-22)/2))
    c.track:ClearAllPoints()
    c.track:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-3,offset)
    c.track:SetSize(width,3)
    c.track:Show()
    c.bar:ClearAllPoints()
    c.bar:SetPoint("BOTTOMLEFT",c.track,"BOTTOMLEFT",0,0)
    c.bar:SetSize(max(1,floor(width*ratio)),3)
    c.bar:Show()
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
local function directoryTools(host,w,m)
  local skin=NS.Skin
  local cell,finish=P.canvas(host)
  local function button(t,x,y,width,tab)
    local c=cell(x,y,width,24,t.label,t.action,nil,nil,t.active and gold or tab and dim or ink,
      tab and well or t.active and chosen or surface,"pgBody","CENTER")
    if not tab and not c.edge then c.edge=skin.edge(c.button,{.28,.22,.15}) end
    if tab then cell(x+6,y+23,width-12,2,"",nil,nil,nil,nil,t.active and gold or well) end
  end
  button(m.tabs[1],0,6,116,true)
  button(m.tabs[3],120,6,92,true)
  local width=min(300,floor(w*.31))
  host.model=m
  if not host.edit then
    local edit=skin.editBox(host,"pgBody")
    host.edit=edit
    host.hint=skin.text(edit,"pgBody")
    host.hint:SetPoint("LEFT",edit,"LEFT",6,0)
    skin.ink(host.hint,dim)
    edit:SetScript("OnEscapePressed",function(e) e:ClearFocus() end)
    edit:SetScript("OnEnterPressed",function(e)
      e:ClearFocus()
      if host.model.activeAction then NS.Redesign.activate(host.model.activeAction) end
    end)
    edit:SetScript("OnTextChanged",function(e)
      if not host.muting then host.model.filter.change(e:GetText()) end
    end)
  end
  local edit=host.edit
  edit:ClearAllPoints()
  edit:SetPoint("TOPLEFT",host,"TOPLEFT",0,-36)
  edit:SetSize(width,24)
  if edit:GetText()~=m.filter.value then
    host.muting=true
    edit:SetText(m.filter.value)
    host.muting=false
  end
  host.hint:SetText(m.filter.value=="" and m.filter.placeholder or "")
  button(m.tabs[2],width+6,36,52)
  cell(width+62,36,w-width-244,24,m.subtitle,nil,nil,nil,dim,well,"pgBody","RIGHT")
  button(m.tabs[5],w-175,36,55)
  button(m.tabs[4],w-114,36,114)
  finish()
  return 67
end
local function showDirectory(m,ctx,featured)
  local s=ctx.state
  local display={}
  local selected
  for _,group in ipairs({"Primary","Secondary"}) do
    local section={}
    for _,r in ipairs(m.rows) do
      if r.cells[5]==group then
        section[#section+1]=r
        display[#display+1]=r
        if r.key==s.tradePick then selected=r end
      end
    end
    display[group]=section
  end
  selected=selected or display[1]
  if selected then
    selected.selected=true
    m.activeAction=selected.action
    m.detail={title=selected.label,icon=selected.icon,lines=featured[selected]()}
  end
  P.keyboard(m,s,display,ctx.refresh)
  m.custom=function(host,w,h)
    local cell,finish=P.canvas(host)
    local left=floor(w*.63)
    local x=left+10
    local right=w-x
    local head=ctx.small and 20 or 24
    local section=ctx.small and 24 or 30
    local rh=min(50,floor(h*.059),floor((h-head-2*section)/max(1,#display)))
    local cols={0,floor(left*.5),floor(left*.67),floor(left*.77),floor(left*.88),left}
    for j,label in ipairs({"Profession","Skill","Recipes","Trainers","Resources"}) do
      local key=j
      local active=(s.sort or 1)==key
      cell(cols[j],0,cols[j+1]-cols[j],head,label..(active and (s.reverse and " v" or " ^") or ""),function()
        s.reverse=active and not s.reverse or false
        s.sort=key
        ctx.refresh()
      end,"Sort by "..label,nil,active and gold or dim,surface,"pgSub",j>1 and "RIGHT" or "LEFT")
    end
    local y=head
    for _,group in ipairs({"Primary","Secondary"}) do
      local list=display[group]
      if #list>0 then
        cell(0,y,left,section,group.."  |cffceb079"..#list.."|r",nil,nil,nil,ink,surface,"pgHead")
        y=y+section
      end
      for i,r in ipairs(list) do
        local bg=selected==r and chosen or i%2==1 and shade or surface
        local pad=selected==r and 2 or 0
        if pad>0 then cell(0,y,pad,rh,"",nil,nil,nil,nil,gold) end
        local function pick()
          s.tradePick,s.tradeOffset=r.key,0
          ctx.refresh()
        end
        local nameWidth=min(174,cols[2]-pad)
        cell(pad,y,nameWidth,rh,r.label,r.action,r.tip,r.icon,ink,bg,"pgBody","LEFT",ctx.small and 18 or 22)
        cell(pad+nameWidth,y,cols[2]-pad-nameWidth,rh,"",pick,"Preview "..r.label,nil,nil,bg)
        for j=2,5 do
          local val=r.cells[j-1]
          if val=="Not learned" or val=="-" then val="—" end
          local c=cell(cols[j],y,cols[j+1]-cols[j],rh,val,pick,
            "Preview "..r.label,nil,ink,bg,"pgBody","RIGHT")
          if j==2 then P.bar(c,r.progress) end
        end
        y=y+rh
      end
    end
    if y<h then cell(0,y,left,h-y,"",nil,nil,nil,nil,surface) end
    if selected then
      local banner=ctx.small and 48 or 60
      cell(x,0,50,banner,"",selected.action,selected.tip,selected.icon,gold,drawer,"pgBody","LEFT",32)
      cell(x+50,0,right-50,banner/2+3,selected.label,selected.action,selected.tip,nil,ink,drawer,"pgHead")
      local skillText=selected.cells[1]=="Not learned" and "No skill recorded" or "Skill  "..selected.cells[1]
      cell(x+50,banner/2+3,right-50,banner/2-3,skillText,selected.action,selected.tip,nil,dim,drawer,"pgSub")
      local lines=m.detail.lines
      local size=ctx.small and 19 or min(23,max(20,floor(h*.029)))
      local visible=max(1,floor((h-banner-4)/size))
      local limit=max(0,#lines-visible)
      local top=max(0,min(s.tradeOffset or 0,limit))
      host:EnableMouseWheel(true)
      local function scroll(offset)
        s.tradeOffset=max(0,min(offset,limit))
        m.custom(host,w,h)
      end
      host:SetScript("OnMouseWheel",function(_,delta) scroll(top-3*delta) end)
      local inner=right-10
      for i=1,visible do
        local l=lines[i+top]
        local bg=(i+top)%2==0 and drawer or stripe
        local yy=banner+4+(i-1)*size
        if not l then
          cell(x,yy,inner,size,"",nil,nil,nil,nil,drawer)
        elseif type(l.value)=="number" then
          cell(x,yy,inner,size,l.label.."  |cffceb079"..l.value.."|r",l.action,nil,nil,ink,drawer,"pgHead")
        else
          local width=l.value and floor(inner*.51) or inner
          local tip=l.tip or {l.label,tostring(l.value or "")}
          cell(x,yy,width,size,l.label,l.action,tip,l.icon,ink,bg,"pgBody","LEFT",14)
          if l.value then
            cell(x+width,yy,inner-width,size,l.value,l.action,tip,nil,dim,bg,"pgSub","RIGHT")
          end
        end
      end
      if limit>0 then
        local span=h-banner
        local thumb=max(16,floor(span*visible/#lines))
        local track=cell(x+inner,banner,10,span,"",function()
          if not GetCursorPosition then return end
          local _,cy=GetCursorPosition()
          local distance=host:GetTop()-banner-cy/host:GetEffectiveScale()-thumb/2
          scroll(floor(distance*limit/(span-thumb)+.5))
        end,nil,nil,nil,surface)
        track.thumb=track.thumb or NS.Skin.rect(track.button,dim,"ARTWORK")
        track.thumb:ClearAllPoints()
        track.thumb:SetPoint("TOPLEFT",track.button,"TOPLEFT",3,-floor((span-thumb)*top/limit))
        track.thumb:SetSize(4,thumb)
        track.thumb:Show()
      end
    else
      cell(0,32,left,28,m.empty)
      host:SetScript("OnMouseWheel",nil)
    end
    finish()
  end
end
-- A search may return hundreds of recipes. Keep only visible rows on the
-- canvas and load their icons on demand. Section headers aren't keyboard stops.
local function showMatches(m,ctx,recipes,materials,resources)
  local s=ctx.state
  local rows,lines={},{}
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
      r.line=#lines+1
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
        local bg=r==rows[index] and chosen or (top+i)%2==0 and stripe or shade
        local split=floor(width*(r.uses and .36 or .56))
        local tip={r.label,r.note}
        local art=r.icon or P.icon(r.item) or (r.action.kind=="recipe" and {spell=r.action.id})
        cell(0,y,split,size,r.label,r.action,tip,art,
          ink,bg,"pgBody","LEFT",size-7)
        if r.uses then
          local pos=width
          for j=#r.uses,1,-1 do
            local trade=r.uses[j]
            local span=min(floor((width-split)/#r.uses),18+#trade.label*7)
            pos=pos-span
            cell(pos,y,span,size,trade.label,trade.action,{"Find in "..trade.label,r.label},nil,blue,bg,"pgSub","RIGHT")
          end
          if pos>split then cell(split,y,pos-split,size,"",r.action,tip,nil,nil,bg) end
        else
          cell(split,y,width-split,size,r.note,r.action,tip,nil,dim,bg,"pgSub","RIGHT")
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
local function matches(r,q)
  if has(r.name,q) then return true end
  for _,mat in ipairs(r.mats or {}) do
    local item=PD.item(mat.item)
    if item and has(item.name,q) then return true end
  end
  return false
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
  if (r.trainers or 0)>0 then method="Trainer"
  elseif learning and learning.method=="automatic" then method="Automatic"
  elseif r.ri and r.ri[1] then
    method="Pattern"
    local pattern=r.ri[1]
    if c and c.sellers and #(c.sellers(pattern) or {})>0 then method="Vendor"
    else
      local cp=KoboldDB.part("Compendium")
      for _,quest in ipairs(cp and cp.questsOf and cp.questsOf("item",pattern) or {}) do
        if quest.role=="reward" or quest.role=="choice" then method="Quest" break end
      end
      if method=="Pattern" then
        local world=KoboldDB.raw and KoboldDB.raw.world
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
  local cells={coloured(rank and r.learnAt and r.learnAt>rank and "e97666" or "ffbb70",r.learnAt),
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
    icon=P.icon(r.item) or {spell=r.spell},colour=info.quality,
    cells=cells,rank=r.learnAt or 9999,kind=info.kind}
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
          {label="Writs and crates",action={kind="writs"}}},
    columns={{label="Profession",width=3},{label="Skill",width=1.8},{label="Recipes"},{label="Trainers"},{label="Sources"},{label="Type",width=1.4}},
    empty=state.mine and "No matching learned professions" or "No matching professions"}
  m.tabs[#m.tabs+1]={label="Reset",action=function()
    state.mine,state.sort,state.reverse=nil,nil,nil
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
                {label=v.name,icon=P.icon(a.item),action={kind="item",id=a.item},uses={}}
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
              resources[#resources+1]={label=label,icon=P.icon(item),note=name,
                action=id and {kind="node",id=id} or {kind="item",id=item}}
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
        -- Only the selected profession needs trainer sorting and recipe art.
        local function preview()
          local lines={}
          local function addRecipes()
            if not craft then return end
            if #recipes>0 then lines[#lines+1]={label="Recipes",value=#recipes} end
            -- WikiProfData is shared and ordered by yellow. The directory
            -- previews learnable recipes first, with client placeholders last.
            local ordered={}
            for i,r in ipairs(recipes) do ordered[i]=r end
            local function level(r) return r.learnFrom~="client" and r.learnAt or nil end
            table.sort(ordered,function(a,b)
              local x,y=level(a) or 9999,level(b) or 9999
              if x~=y then return x<y end
              if a.name~=b.name then return (a.name or "")<(b.name or "") end
              return a.spell<b.spell
            end)
            for _,r in ipairs(ordered) do
              lines[#lines+1]={label=r.name or ("Recipe "..r.spell),icon=P.icon(r.item),
                value=level(r) and ("Skill "..r.learnAt) or "Skill unknown",action={kind="recipe",id=r.spell}}
            end
          end
          if #resources>0 then
            table.sort(resources,function(a,b) return a.label<b.label end)
            lines[#lines+1]={label="Gathering",value=#resources,action={kind="gathering",id=p.id}}
            for _,v in ipairs(resources) do lines[#lines+1]=v end
          end
          if #trainers>0 then lines[#lines+1]={label="Trainers",value=#trainers} end
          local ordered={}
          for _,t in ipairs(trainers) do ordered[#ordered+1]=t end
          table.sort(ordered,function(a,b) return (a.name or "")<(b.name or "") end)
          for _,t in ipairs(ordered) do
            lines[#lines+1]={label=t.name or ("Trainer "..t.npc),value=t.title,action={kind="person",id=t.npc}}
          end
          addRecipes()
          return lines
        end
        local row={key=p.id,label=name,icon={key="skill:"..p.id},progress=progress,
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
    m.empty=state.mine and "No matches in learned professions." or "No matching professions, recipes, materials or gathering resources."
    if #foundRecipes+#materials+#foundResources>0 or #m.rows==0 then
      showMatches(m,ctx,foundRecipes,materials,foundResources)
      return m
    end
  end
  showDirectory(m,ctx,featured)
  return m
end
local function profession(ctx,D,env)
  local id=tonumber(ctx.id)
  local of=D.of[id]
  -- A directory match by recipe or material seeds only this visit. A deliberate
  -- clear in the profession, including after Back, stays cleared.
  local query=type(ctx.variant)=="string" and ctx.variant:match("^find:(.*)$")
  if (ctx.variant and not query) or not of then return NS.CompendiumModel.make(ctx) end
  local state=ctx.state
  if query and state.profQuery==nil then state.profQuery=query end
  local gather,group
  for _,p in ipairs(PD.PROFS) do if p.id==id then gather,group=p.src,p.kind end end
  local function tab(key)
    return function() state.trainers=key state.scroll=0 state.profQuery="" ctx.refresh() end
  end
  local rank=skill(env,id)
  local m={title=PD.name(id),subtitle="Skill  "..rank,icon={key="skill:"..id},rows={},
    tabs={{label="Recipes",active=not state.trainers,action=tab(false)},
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
  m.rowHeight=ctx.small and 21 or 24
  local recipes=of.recipes or {}
  m.tabs[1].label="Recipes  "..#recipes
  m.tabs[2].label="Trainers  "..#(of.trainers or {})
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
    m.cursorKey="recipes:"..id..":"..q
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
    local low,high,specialties,expanded
    for _,r in ipairs(recipes) do
      local info=recipeInfo(r)
      if r.learnAt then low=min(low or r.learnAt,r.learnAt) high=max(high or 0,r.learnAt) end
      if info.spec then specialties=true end
      local inRange=hasSkill and r.learnAt and r.learnAt<=level and r.grey and r.grey>level
      if (not hasSkill or not state.atSkill or inRange) and (not state.special or info.spec)
        and has(info.words,q) then
        m.rows[#m.rows+1]=recipeRow(r,info,ctx.small,hasSkill and level,ctx)
        if state.reagents==r.spell then expanded=r end
      end
    end
    if low then m.subtitle=m.subtitle.."   ·   Recipes "..low.."–"..high end
    if specialties then
      m.tabs[#m.tabs+1]={label="Specialties",active=state.special,action=function()
        state.special,state.scroll=not state.special,0
        ctx.refresh()
      end}
    end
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
  NS.on("SKILL_LINES_CHANGED",function()
    NS.after(0,function()
      if not NS.Redesign.enabled() or not NS.WikiView.shown() then return end
      local visit=NS.Wiki.current()
      if visit and (visit.kind=="profs" or visit.kind=="profession") then NS.Redesign.refresh() end
    end)
  end)
end
