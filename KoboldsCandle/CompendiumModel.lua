-- Translate normalized wiki data without modifying the cached model or its visit.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local C = {}
NS.CompendiumModel = C

local function action(l)
  if type(l) ~= "table" then return nil end
  if l.pick ~= nil then
    return function()
      if not l.with then return NS.Wiki.pick(l.pick, l.key, l.tab) end
      local set = { [l.pick] = l.key }
      for k, v in pairs(l.with) do set[k] = v end
      return NS.Wiki.pickSet(set)
    end
  end
  if l.kind then return l end
  return NS.Wiki.linkOf(l)
end

local function pick(p, key)
  return function()
    if p.onPick then
      local ok, result = pcall(p.onPick, key)
      if ok then return result end
      if NS.caught then pcall(NS.caught, "the Compendium picker", result) end
      return false
    end
    return NS.Wiki.pick(p.name, key, p.tab)
  end
end

local function choices(out, p)
  if not p then return end
  for _, o in ipairs(p.options) do
    local active = p.selected == o.key
    out[#out+1] = {label=o.label, active=active, selected=active, action=pick(p,o.key)}
  end
end

function C.tabs(model)
  local out = {}
  choices(out, model.tradeTabs)
  for _, t in ipairs(model.tabs or {}) do
    local key = t.key
    out[#out+1] = {label=t.label, active=t.cur, action=function() return NS.Wiki.setTab(key) end}
  end
  return out
end

local function read(fn, ...)
  if type(fn) ~= "function" then return end
  local ok, value = pcall(fn, ...)
  if ok then return value end
end

local function visible(c)
  return c.kind ~= "icon" and not c.mark and c.kind ~= "source"
end

-- Keep the first actionable cell as the row target. A row may supply a default
-- target only when asked without a column key.
function C.row(s, r)
  local row = {cells={}, icon=r.icon, selected=r.selected or r.cur}
  for _, c in ipairs(s.columns or {}) do
    if not row.icon then row.icon = read(c.withIcon or c.icon,r) end
    if visible(c) then
      local value = NS.WikiList.cell(c,r)
      if row.label == nil then row.label = value
      else row.cells[#row.cells+1] = value end
      if not row.action then row.action = action(read(s.link,r,c.key)) end
    end
  end
  if not row.label or row.label == "" then
    row.label = tostring(r.name or r.title or r.label or r.text or r.id or "—")
  end
  row.action = row.action or action(read(s.link,r)) or action(r.link)
  if not row.action then
    local spell = read(s.spellOf,r)
    local item = read(s.itemOf,r)
    if spell then row.action = {kind="spell", id=spell}
    elseif item then row.action = {kind="item", id=item} end
  end
  local tip = read(s.tip,r)
  if type(tip) == "table" then
    local lines = {}
    for _, line in ipairs(tip) do
      local text = type(line) == "table" and line.text or line
      if type(text) == "string" then lines[#lines+1] = text end
    end
    if #lines > 0 then row.tip = table.concat(lines,"\n") end
  elseif type(tip) == "string" then row.tip = tip end
  return row
end

local function fact(f)
  local v = f.value or (f.choice and f.choice.text)
  if f.copper ~= nil then v = NS.Wiki.money(f.copper) end
  return {label=f.label, value=v, icon=f.icon, cells={v},
    action=action(f.link) or (f.choice and pick(f.choice,f.choice.key))}
end

local function facts(out, lines)
  for _, group in ipairs(lines or {}) do
    for _, f in ipairs(group) do out[#out+1] = fact(f) end
  end
end

local function detail(model)
  local box, lines = model.infobox or {}, {}
  if model.lead then lines[#lines+1] = model.lead end
  facts(lines, model.facts)
  for _, group in ipairs(box.groups or {}) do
    if group.title then lines[#lines+1] = group.title end
    for _, f in ipairs(group.rows) do lines[#lines+1] = fact(f) end
  end
  if box.note then lines[#lines+1] = box.note end
  if #lines > 0 then return {title=box.title or model.title, icon=box.portrait or model.icon, lines=lines} end
end

local function add(rows, label, link, icon, value)
  if label then rows[#rows+1] = {label=label,action=action(link),icon=icon,cells={value}} end
end

local function appendList(v, s, group, query, single)
  local start = #v.rows
  for _, r in ipairs(group.rows) do
    local row = C.row(s,r)
    local rest = (not single or query ~= "") and table.concat(row.cells,"  ") or ""
    if query == "" or (row.label.." "..rest):lower():find(query,1,true) then
      if not single then row.cells = {rest} end
      v.rows[#v.rows+1] = row
    end
  end
  if #v.rows == start then add(v.rows, query ~= "" and "No matching records" or s.empty or "No records") end
end

function C.make(ctx)
  if ctx.kind=="class" and (ctx.tab=="quests" or ctx.tab=="items") and NS.CompendiumClassViews then
    local classView=NS.CompendiumClassViews.build(ctx)
    if classView then return classView end
  end
  local m, state = ctx.model or {}, ctx.state or {}
  local v = {title=m.title or NS.Wiki.TITLE, subtitle=m.sub or m.tag, icon=m.icon,
    rows={}, tabs=C.tabs(m), detail=detail(m), empty="No records"}
  local sections, rows = m.sections or {}, v.rows
  local single = #sections == 1 and sections[1].kind == "list"
  if single then
    v.columns = {}
    for _, c in ipairs(sections[1].columns or {}) do
      if visible(c) then
        v.columns[#v.columns+1] = {label=c.title or "",width=c.width or c.min or 100}
      end
    end
  end
  if not v.columns or #v.columns == 0 then v.columns={{label="",width=3},{label="",width=4}} end
  choices(rows,m.ribbon)
  for _, s in ipairs(sections) do
    add(rows,s.title,s.titleLink)
    if s.headLink then add(rows,s.headLink.text,s.headLink) end
    choices(rows,s.picker)
    if s.kind == "list" then
      if s.filterHint and not v.filter then
        v.filter = {value=state.listQuery or "",placeholder=s.filterHint,change=function(text)
          state.listQuery, state.scroll = text, 0
          if ctx.refresh then ctx.refresh() else NS.Wiki.refresh() end
        end}
      end
      local query = s.filterHint and (state.listQuery or ""):lower() or ""
      if s.groups then
        for _,g in ipairs(s.groups) do
          add(rows,g.title,nil,nil,g.sub)
          appendList(v,s,g,query,single)
        end
      else appendList(v,s,s,query,single) end
    elseif s.kind == "facts" then facts(rows,s.facts)
    elseif s.kind == "doors" then
      for _, d in ipairs(s.doors) do add(rows,d.title,{kind=d.kind},d.icon,d.line) end
    elseif s.kind == "grid" then
      for _, cell in ipairs(s.cells) do
        add(rows,cell.tip or cell.badge or tostring(cell.spell or "Talent"),cell.link,cell.icon)
        rows[#rows].selected = cell.cur
      end
    elseif s.kind == "map" then add(rows,s.map.label or s.map.zone or "Map")
    elseif s.kind == "characters" then add(rows,s.summary)
    elseif s.kind == "loading" then add(rows,s.what or "Loading…")
    else add(rows,s.text or s.what or "No records") end
    if s.more then
      rows[#rows+1]={label=s.more.text,selected=s.more.active,action=pick(s.more,s.more.key)}
    end
    add(rows,s.note)
  end
  for _, note in ipairs(m.notes or {}) do add(rows,note) end
  return v
end
