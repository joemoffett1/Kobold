-- The opt-in pages use Candle's original navigation stack and per-visit state.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local R, builders = {}, {}
NS.Redesign = R
local owners = {
  home="Home", search="Search", places="Places", place="Places", people="Services",
  quests="QuestList", offers="QuestList", questProgress="QuestList", quest="QuestDetail", questTrees="QuestDetail",
  creatures="Creatures", creature="Creatures", person="People", items="Items", gear="Items", item="ItemDetail",
  profs="Professions", profession="Professions", recipe="Recipes", gathering="Gathering", node="Gathering",
  object="Gathering", rep="Reputation", repGroup="Reputation", faction="Reputation", writs="Trade", crate="Trade",
  classes="Classes", race="Classes", class="Spells", spell="Spells", talents="Spells", talent="Spells",
  dungeons="Instances", dungeon="Instances", pvp="PvP", battleground="PvP",
}
local extras = { recipe="Recipe", gathering="Gathering", node="Resource", object="Object", people="Services",
  person="Person", talent="Talent", talents="Talents", search="Search" }
local function stub(title) return function() return {title=title} end end
local nativeOnly={}
function R.register(name, fn)
  assert(type(fn)=="function" and not builders[name], "duplicate or invalid Compendium section "..name)
  builders[name]=fn
  for k,title in pairs(extras) do
    if owners[k]==name and not NS.Wiki.registered(k) then
      local build = stub(title)
      if k=="people" and NS.WikiPlace then
        build=function(id,_,ctx) return NS.WikiPlace.build(id,nil,ctx) end
      elseif k=="person" and NS.WikiCreature then
        build=NS.WikiCreature.build
      elseif k=="recipe" and NS.CompendiumRecipes then
        build=function(id) return NS.CompendiumRecipes.prepare(id) end
      elseif (k=="gathering" or k=="node") and NS.WikiProfData then
        build=function()
          local data=NS.WikiProfData
          if R.enabled() and not data.data().ready then
            NS.Wiki.wait({step=data.step,done=function() return data.data().ready end})
          end
          return {title=title}
        end
      end
      NS.Wiki.register(k,{title=title,build=build})
      nativeOnly[k]=true
    end
  end
end
function R.enabled()
  if not (NS.CompendiumShell and NS.settings and NS.rdBool(NS.settings(),"compendiumRedesign",false)) then return false end
  return not NS.Compendium.hubOn or NS.Compendium.hubOn()
end
function R.supported(kind)
  return not nativeOnly[kind] or R.enabled()
end
function R.activate(a)
  if type(a)=="function" then return a() end
  if type(a)~="table" then return false end
  local k=a.kind or a[1]
  if k=="npc" then k="creature" end
  if k=="raid" then k="dungeon" end
  if k=="object" and R.enabled() then
    local id=tonumber(a.id or a[2])
    local db=KoboldDB
    local c=id and db and db.part and db.part("Compendium")
    local node=c and c.node and c.node(id)
    if node and (node.kind=="ore" or node.kind=="herb") then k="node" end
  end
  if not k then return false end
  if a.source then NS.Wiki.from(a.source) end
  return NS.Compendium.open(k,a.id or a[2],a.variant or a[3],a.tab)
end
function R.refresh()
  return NS.WikiView.repaint("redesign")
end
local function owner(e)
  if e.kind=="place" and type(e.variant)=="string" and e.variant~="" then return "Services" end
  return owners[e.kind]
end
function R.handles(e)
  return e and R.enabled() and (builders[owner(e)] or e.kind=="home" or e.kind=="class") and true or false
end
function R.build(e,m,w,h)
  if not R.handles(e) then return end
  local visit=NS.Wiki.visit() or {}
  visit.redesign=visit.redesign or {}
  local state=visit.redesign
  local ctx={kind=e.kind,id=e.id,variant=e.variant,tab=e.tab,model=m,state=state,w=w,h=h,
    refresh=R.refresh,activate=R.activate,small=w<1100}
  local fn=builders[owner(e)]
  if e.kind=="creature" and builders.People and NS.CompendiumPeople and NS.CompendiumPeople.matches(ctx) then fn=builders.People end
  local out
  if fn then out=fn(ctx)
  elseif e.kind=="home" then
    out={title=m.title or "Compendium",rows={{label="Shaman",action={kind="class",id=7}}}}
  else out=NS.CompendiumModel.make(ctx) end
  if not out then return end
  out.navigationState=state
  out.scroll=out.scroll or state.scroll or 0
  local onScroll=out.onScroll
  out.onScroll=function(y) state.scroll=y if onScroll then onScroll(y) end end
  return out
end
-- Keep only page types and durations, never search text, player data, frames
-- or visit objects. Read the shared stopwatch without ever resetting it.
local samples,clock
local function now()
  if not clock then return end
  local ok,t=pcall(clock)
  if ok and type(t)=="number" then return t end
end
local function beginTiming(kind,visit)
  local t=now()
  if not t or not visit then return end
  local row=samples[#samples]
  if not row or visit.timing~=row or row.kind~=kind then
    row={kind=kind,start=t,peak=0,draws=0}
    visit.timing=row
    if #samples==8 then table.remove(samples,1) end
    samples[#samples+1]=row
  end
  return t,row
end
function R.endTiming(t,row,busy)
  local stop=now()
  if not stop or stop<t then return end
  row.draws=row.draws+1
  row.peak=math.max(row.peak,stop-t)
  if not busy and not row.ready and stop>=row.start then row.ready=stop-row.start end
end
local function timing(arg)
  if arg=="timing off" then
    clock,samples,R.beginTiming=nil,nil,nil
    NS.print("Page timing off.")
    return
  end
  if not samples or arg=="timing on" then
    clock=rawget(_G,"debugprofilestop")
    if not now() then clock=nil NS.print("Page timing unavailable.") return end
    samples,R.beginTiming={},beginTiming
  end
  if #samples==0 then
    NS.print("Page timing on. Open pages, then use /candle redesign timing for results.")
  end
  for _,r in ipairs(samples) do
    local ready=r.ready and string.format("%.1f ms",r.ready) or "unfinished"
    NS.print(string.format("%s • ready %s • slowest draw %.1f ms • %d draws",r.kind,ready,r.peak,r.draws))
  end
end
if NS.command then
  NS.command("redesign",function(arg)
    if arg=="timing" or arg=="timing off" or arg=="timing on" then return timing(arg) end
    local s=NS.settings()
    if arg=="off" then s.compendiumRedesign=false
    elseif arg=="on" then s.compendiumRedesign=true
    else NS.print("Use /candle redesign on or /candle redesign off") return end
    if arg=="on" and not R.enabled() then
      NS.print("The redesigned Compendium needs the Hub. Use /candle hub on to enable it.")
    end
    NS.Compendium.open("home")
  end,"on, off or timing - redesigned Compendium")
end
return R
