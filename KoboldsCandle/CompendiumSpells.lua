-- Class, ability and talent adapters. Only scalar selections live on a visit.
local NS=KoboldsCandleNS
local D,W=NS.WikiClassData,NS.WikiClass
local itemActions=NS.CompendiumItemActions
local T=NS.CompendiumShaman
local S={}
NS.CompendiumSpells=S

-- Forever 1.60.1 trainer spells matched to SkillLineAbility. Exact skill rows
-- override the general weapon training threshold. See P5-021 evidence.
local ordinary={[43]=true,[44]=true,[45]=true,[46]=true,[54]=true,[55]=true,
  [136]=true,[160]=true,[172]=true,[173]=true,[176]=true,[226]=true,[473]=true}
function S.minimum(r)
  return tonumber(r.min_level) or (ordinary[r.skill] and 10) or (r.skill==229 and 20) or nil
end
local function permits(ids,id)
  if not ids then return true end
  for _,v in ipairs(ids) do if id==v then return true end end
  return false
end
function S.skills(cid,race,level)
  local part=D.part("Compendium")
  local rows,by={},{}
  if not part or not part.classSkills then return rows end
  for _,r in ipairs(part.classSkills(cid) or {}) do
    if r.skill and r.skill~=95 and r.skill~=162 and permits(r.classes,cid) and permits(r.races,race) then
      if not by[r.skill] or r.start==1 then by[r.skill]=r end
    end
  end
  for _,r in pairs(by) do
    local start,limit=r.start==1,S.minimum(r)
    local group=r.kind=="armor" and "Armor" or start and "Starting Skills" or "Trained Skills"
    local req=start and "Starting" or limit and ("Level "..limit) or "Unknown"
    local locked=not start and limit and level<limit
    local name=D.SKILL[r.skill] or ("Skill "..r.skill)
    rows[#rows+1]={id=r.skill,label=name,start=start,locked=locked,group=group,
      colour=locked and {1,.48,.41} or nil,cells={group,req},
      tip={name,start and "Starting skill" or limit and ("Trainable from level "..limit) or "Training level unavailable"}}
  end
  table.sort(rows,function(a,b)
    if a.group~=b.group then return a.group<b.group end
    return a.label<b.label
  end)
  return rows
end

local function change(ctx,key,value)
  return function()
    ctx.state[key],ctx.state.scroll=value,0
    if key=="tree" then ctx.state.query,ctx.state.pick="",nil end
    ctx.refresh()
  end
end
local function entry(lines,label,value,action,icon)
  lines[#lines+1]={label=label,value=value,action=action,icon=icon}
end
local function columns(a,b,c)
  return {{label=a,width=5},{label=b,width=3},{label=c,width=2}}
end
local function find(rows,id)
  for _,r in ipairs(rows) do if r.id==id then return r end end
end
local function query(ctx,v,placeholder)
  local q=ctx.state.query or ""
  v.filter={value=q,placeholder=placeholder,change=function(text)
    ctx.state.query,ctx.state.scroll=text,0
    ctx.refresh()
  end}
  return function(name,id)
    return q=="" or tonumber(q)==id or (not tonumber(q) and name:lower():find(q:lower(),1,true))
  end
end
local function selected(ctx,v,row)
  v.rows[#v.rows+1]=row
  row.action=function() ctx.state.pick=row.id ctx.refresh() end
end
local function pick(ctx,v)
  local row=find(v.rows,ctx.state.pick) or v.rows[1]
  if row then row.selected=true end
  return row
end
local function abilityLink(base,id)
  return {kind="spell",id=base,variant=tostring(id)}
end
local function rank(m)
  return m.subtext or (m.rank and "Rank "..m.rank) or "Unranked"
end
local function fee(n) return n and NS.Wiki.money(n) or "—" end
-- A rank can be outside the player's spellbook. Prefer its live cost and
-- otherwise use the same unmodified rank data as the class calculator.
local function rankCost(facts,raw)
  local live=W.cost(facts)
  if live or not raw then return live end
  local result=NS.CompendiumEngine.estimate(raw,{level=raw.spell_level or raw.base_level})
  if result.cost then return result.cost.." "..result.resource:lower() end
  for _,cost in ipairs(raw.costs or {}) do
    if (cost.cost_pct or 0)>0 and not cost.required_aura then
      return cost.cost_pct.."% of base "..result.resource:lower()
    end
  end
end
local function preview(name,m,raw,small)
  local facts=NS.Wiki.spellFacts(m.id) or {}
  local lines={}
  local text=facts.text
  if raw and (not text or text=="" or text:find("$",1,true)) then text=NS.CompendiumDescription.text(raw) end
  if text and text~="" and not text:find("$",1,true) then
    local sentence=""
    local function add()
      entry(lines,sentence)
      lines[#lines].tip={name,text}
    end
    for word in text:gmatch("%S+") do
      if sentence~="" and #sentence+#word>(small and 29 or 54) then add() sentence="" end
      sentence=sentence=="" and word or sentence.." "..word
    end
    if sentence~="" then add() end
  end
  entry(lines,"Cast",W.cast(facts) or W.cast({castMs=m.cast_ms}) or "—")
  entry(lines,"Cost",rankCost(facts,raw) or "—")
  local range=raw and math.max(raw.range_max or 0,raw.range_max_friend or 0)
  entry(lines,"Range",W.range(facts) or range and W.range({maxRange=range}) or "—")
  local cd=W.secs(facts.cooldownMs or raw and math.max(raw.cooldown_ms or 0,raw.category_cooldown_ms or 0) or m.cooldown_ms)
  if cd and cd~="" then entry(lines,"Cooldown",cd) end
  return {title=name,icon=m.icon or {spell=m.id},lines=lines,cast=true}
end
local function talentLink(t,id)
  return {kind="spell",id=id,variant="talent:"..t.id}
end
local talentArt
-- Current Shaman trait points can share one spell. The old rank IDs remain
-- valid links, but their game tooltips can describe a different legacy talent.
local function talentSpell(t,id)
  if not t.studio or t.max_rank==1 then return id end
end
local function talentRank(t,i)
  if (t.studio or t.current) and #t.spells==1 and t.max_rank>1 then return "1–"..t.max_rank end
  return i
end
-- A spell ID alone cannot tell us whether a link came from a class, a
-- racial trait or a creature. Build its trail only after resolving the link.
local function pageTrail(section,kind,owner,title,tab,race)
  if not (owner and owner.name and owner.id) then return end
  local variant=race and "race:"..race
  local trail={
    {text=NS.Wiki.section(section).title,kind=section},
    {text=owner.name,kind=kind,id=owner.id,variant=variant},
  }
  if tab then
    local label=tab=="spells" and "Spells" or "Talents"
    if title then
      trail[3]={text=label,kind=kind,id=owner.id,variant=variant,tab=tab}
    else
      title=label
    end
  end
  trail[#trail+1]={text=title}
  return trail
end
local rankRoad
local function spell(ctx,v)
  local raceId=tonumber(tostring(ctx.variant):match("^race:(%d+)$"))
  if raceId then
    local race=D.race(raceId)
    if not race then return v end
    local rows={}
    for _,trait in ipairs(W.traitRows(raceId)) do
      local id=trait.spell
      if id and not NS.Wiki.hidden("spell",id) then
        local selected=id==tonumber(ctx.id)
        if selected then
          v.title,v.icon,v.subtitle=trait.name,{spell=id},race.name.." · Racial trait"
          v.pageTrail=pageTrail("classes","race",race,v.title)
          v.detail=preview(trait.name,{id=id})
          entry(v.detail.lines,"Race",race.name,{kind="race",id=raceId})
        end
        local f=NS.Wiki.spellFacts(id) or {}
        rows[#rows+1]={label=trait.name,icon={spell=id},spell=id,selected=selected,
          cells={W.secs(f.cooldownMs) or "—",id},tip={trait.name,W.text(id)},
          action={kind="spell",id=id,variant=ctx.variant}}
      end
    end
    if v.detail then v.columns,v.rows=columns("Racial trait","Cooldown","Spell ID"),rows end
    return v
  end
  local source=tonumber(tostring(ctx.variant):match("^talent:(%d+)$"))
  if source then
    for _,c in ipairs(D.classes()) do
      local t=T.resolve(c.id,source,ctx.id)
      if t and t.spells and permits(t.spells,tonumber(ctx.id)) and not NS.Wiki.hidden("spell",tonumber(ctx.id)) then
        v.title,v.icon,v.subtitle=t.name or ("Talent "..t.id),t.art or t.icon or talentArt[t.spell] or {spell=t.spell},c.name.." · "..t.treeName
        v.pageTrail=pageTrail("classes","class",c,v.title,"talents")
        v.columns=columns("Talent","Rank","Spell ID")
        v.detail=preview(v.title,{id=tonumber(ctx.id),icon=v.icon})
        if t.text then
          local lines={}
          for _,line in ipairs(v.detail.lines) do
            if line.value and line.value~="—" then lines[#lines+1]=line end
          end
          local sentence=""
          for word in t.text:gmatch("%S+") do
            if #sentence+#word>40 then entry(lines,sentence) sentence="" end
            sentence=sentence=="" and word or sentence.." "..word
          end
          if sentence~="" then entry(lines,sentence) end
          v.detail.lines=lines
        end
        entry(v.detail.lines,t.treeName,"Tier "..(t.y+1),{kind="talent",id=t.id})
        for i,id in ipairs(t.spells) do
          if not NS.Wiki.hidden("spell",id) then
            local point=talentRank(t,i)
            v.rows[#v.rows+1]={label=v.title,icon=v.icon,spell=talentSpell(t,id),selected=id==tonumber(ctx.id),
              cells={point,id},tip={v.title,"Rank "..point,t.text},action=talentLink(t,id)}
          end
        end
        return v
      end
    end
    return v
  end
  local actor=tonumber(tostring(ctx.variant):match("^actor:(%d+)$"))
  if actor then
    if NS.Wiki.hidden("creature",actor) then return v end
    local npc=D.npc(actor)
    local who=npc and npc.name or ("Creature "..actor)
    local casts=NS.WikiDungeon.castsOf(actor)
    for _,r in ipairs(casts) do
      if r.spell==tonumber(ctx.id) then
        v.title,v.icon,v.subtitle=r.name,r.castIcon or {spell=r.spell},who.." · Spell "..r.spell
        v.pageTrail=pageTrail("creatures","creature",npc,v.title)
        v.detail=preview(r.name,{id=r.spell,cast_ms=r.cast_ms,icon=v.icon})
        local lines=v.detail.lines
        if r.effect then table.insert(lines,1,{label=r.effect,tip=r.effect}) end
        entry(lines,who,nil,{kind="creature",id=actor})
        break
      end
    end
    if not v.detail then return v end
    v.columns=columns("Ability","School","Spell ID")
    for _,r in ipairs(casts) do
      v.rows[#v.rows+1]={label=r.name,icon=r.castIcon or {spell=r.spell},spell=r.spell,
        cells={NS.WikiCreature.CAST_COLUMNS[2].text(r),r.spell},
        selected=r.spell==tonumber(ctx.id),tip={r.name,r.effect},
        action={kind="spell",id=r.spell,variant=ctx.variant}}
    end
    return v
  end
  local a,m=D.ability(ctx.id,ctx.variant)
  if not a and not ctx.variant then
    for _,c in ipairs(D.classes()) do
      local member=D.lessonMembers(c.id)[tonumber(ctx.id)]
      if member then a,m=D.ability(member.base,ctx.id) break end
    end
  end
  if not a then return v end
  local name=W.spellName(m.id) or a.name
  v.title,v.icon,v.subtitle=name,m.icon,NS.SearchKeys.CLASS[a.class].." · "..rank(m).." · Spell "..m.id
  v.pageTrail=pageTrail("classes","class",D.class(a.class),v.title,"spells")
  v.columns=columns("Rank","Level","Training")
  local fees={}
  if not a.activeTalent then
    for _,l in ipairs(D.lessons(a.class)) do fees[l.spell]=l.fee end
  end
  for _,r in ipairs(a.members) do
    if not NS.Wiki.hidden("spell",r.id) then
      v.rows[#v.rows+1]={label=rank(r),icon=r.icon,spell=r.id,member=r,selected=r.id==m.id,tip={name,rank(r)},
        cells={r.level or (r.talentGate and "Talent" or "—"),fee(fees[r.id])},action=abilityLink(a.id,r.id)}
    end
  end
  v.detail=preview(name,m,NS.CompendiumSpellData.get(m.id),ctx.small)
  local lines=v.detail.lines
  entry(lines,"Class",NS.SearchKeys.CLASS[a.class],{kind="class",id=a.class})
  if a.activeTalent then
    for _,node in ipairs(T.talents(a.class)) do
      if node.spell==a.id then
        v.activeTalent={kind="talent",id=node.id}
        entry(lines,"Open talent",node.treeName,v.activeTalent)
        break
      end
    end
    rankRoad(ctx,v,a)
    return v
  end
  local teachers,busy=D.abilityTeachers(m.id)
  entry(lines,busy and "Looking up trainers…" or #teachers==0 and "No trainer for this rank" or "Selected rank trainers")
  for _,r in ipairs(teachers) do entry(lines,r.name or ("Trainer "..r.id),fee(r.fee),{kind="creature",id=r.id}) end
  rankRoad(ctx,v,a)
  return v
end

local function eligibleRank(a,level)
  local best
  for _,r in ipairs(a.members) do
    if r.level and r.level<=level and not NS.Wiki.hidden("spell",r.id)
        and (not best or r.level>best.level or
          (r.level==best.level and (r.rank or 0)>(best.rank or 0))) then
      best=r
    end
  end
  return best
end

-- SkillLineAbility / TalentTab, build 71346 (prototype ds2-class/tree-data.js).
-- Match only the base IDs of actual abilities. New or unclassified spells stay visible.
local spellTree={}
for tree,bases in pairs({
  [41]={133,543,2120,2136,2948,12505,13018,401502},
  [61]={10,116,120,122,168,6143,7302,13031,400640},
  [81]={118,130,475,587,604,759,1008,1449,1459,1463,1953,2139,3552,3561,3563,3566,3567,5143,5504,6117,10053,10054,10059,11417,11418,11420,12051,23028,28270,1239696,1326080},
  [161]={78,100,694,772,1715,2457,6343,7384,20230,21551,402927,1310185},
  [163]={72,355,676,871,2565,2687,6572,7405,23923},
  [164]={845,1160,1161,1680,1719,5246,5308,6552,6673,18499,20616,23892,1240193},
  [181]={53,1752,1766,1776,1966,2983,5277,1329283},
  [182]={408,703,1833,1943,2098,5171,8647,8676,1241582},
  [183]={921,1725,1784,1842,1856,1860,2094,2836,6770,1325756,1328825},
  [201]={17,527,588,1243,1706,8129,9484,14752,19271,19296,21562,27681,1240720},
  [202]={139,528,552,585,596,2006,2050,2054,2060,2061,6346,14914,15430,1240826,1277371},
  [203]={453,586,589,605,976,2096,2944,8092,8122,17311,19261,27683,1277325,1309595},
  [261]={370,403,421,2484,5730,6363,8042,8050,8056,8190,36936,66842,66843,66844,408341},
  [262]={331,526,1064,2008,2870,5675,6375,8004,8143,8166,8170,17354,20608,1239242},
  [263]={131,324,546,556,6196,6495,8017,8024,8033,8075,8154,8177,8181,8184,8227,8232,8512,8835,10595,15107,437009},
  [281]={99,779,783,1822,1850,3029,5209,5211,5221,5225,5229,6783,6785,6808,8998,9005,9492,9634,20719,22842,1238069,1328616,1328618,1328829},
  [282]={740,774,1126,2782,2893,5185,8936,20484,21849,29166,437138,1238214},
  [283]={339,467,770,2637,2908,2912,5176,8921,16689,16864,16914,22812,24974},
  [301]={348,686,1949,5676,5740,6353,18867,1293812,1293818},
  [302]={172,603,689,702,704,980,1120,1454,1714,5138,5484,5782,6789,18879,440892},
  [303]={126,132,687,693,698,706,710,755,1098,1122,2362,5500,5697,6201,6229,6366,18540,437169},
  [361]={136,1002,1462,1513,5118,6197,13159,13161,13163,13165,20043,1293525},
  [362]={781,1494,1495,1499,2973,2974,5384,13795,13809,13813,19878,19879,19880,19882,19883,19884,19885,1242634},
  [363]={75,1130,1510,1543,1978,2643,3034,3043,3044,3045,5116,19434,20736,1221404,1299348,1310785},
  [381]={679,7294,19740,20271,20915,21082,25782},
  [382]={633,635,879,1152,2812,2878,4987,5502,7328,19742,19750,20154,20165,20166,20473,24275,25894,26573,1311590},
  [383]={465,498,642,853,1022,1044,6940,19746,19752,19876,19888,19891,20164,20217,20927,25780,25898,1311649},
}) do for _,base in ipairs(bases) do spellTree[base]=tree end end
for _,t in ipairs(NS.CompendiumSpellData and NS.CompendiumSpellData.active or {}) do
  spellTree[t.id]=t.tree
end
-- First-rank texture IDs from Kobold DB's spell.jsonl joined to talent.jsonl.
talentArt={
  [724]=135980,[5570]=136045,[5923]=135938,[6057]=135463,[9452]=135985,[9453]=135984,[9799]=135904,[10060]=135939,
  [11069]=135812,[11070]=135846,[11071]=135842,[11078]=135819,[11083]=135805,[11094]=135806,[11095]=135827,[11100]=135815,
  [11103]=135821,[11108]=135826,[11113]=135903,[11115]=136115,[11119]=135818,[11124]=135817,[11129]=135824,[11151]=135845,
  [11160]=135860,[11165]=135840,[11170]=135849,[11175]=135864,[11180]=135836,[11185]=135857,[11189]=135850,[11190]=135852,
  [11207]=135855,[11210]=135894,[11213]=136170,[11222]=135892,[11232]=136129,[11237]=136096,[11242]=136116,[11247]=6035311,
  [11252]=136153,[11255]=135856,[11366]=135808,[11426]=135988,[11958]=135841,[12042]=136048,[12043]=136031,[12163]=132400,
  [12281]=135328,[12282]=132282,[12284]=133476,[12285]=132337,[12286]=132155,[12287]=132326,[12289]=132316,[12290]=135275,
  [12292]=132306,[12294]=132355,[12295]=136031,[12296]=135881,[12297]=136056,[12298]=134952,[12299]=135892,[12301]=132277,
  [12302]=136080,[12308]=132363,[12311]=132357,[12312]=132362,[12313]=132343,[12317]=136224,[12318]=132333,[12319]=132152,
  [12320]=132292,[12321]=136075,[12322]=136097,[12323]=136147,[12324]=132366,[12328]=136146,[12329]=132338,[12472]=135865,
  [12700]=132397,[12797]=132353,[12809]=132325,[12834]=132090,[12862]=132340,[12945]=132110,[12975]=135871,[13705]=132222,
  [13706]=135641,[13707]=132938,[13709]=133476,[13712]=136047,[13713]=132269,[13715]=132147,[13732]=136189,[13741]=132155,
  [13742]=136205,[13743]=132307,[13750]=136206,[13754]=132219,[13877]=132350,[13958]=136129,[13960]=135328,[13975]=132320,
  [13976]=136159,[13981]=135994,[13983]=136056,[14057]=132366,[14076]=132310,[14079]=132282,[14082]=136220,[14113]=132273,
  [14128]=132109,[14138]=132277,[14144]=132151,[14156]=132122,[14158]=136147,[14162]=132292,[14165]=132306,[14168]=132354,
  [14171]=135315,[14174]=132298,[14177]=135988,[14179]=132340,[14183]=136183,[14185]=136121,[14186]=136130,[14251]=132336,
  [14278]=136136,[14520]=132156,[14521]=136090,[14522]=135995,[14523]=136053,[14524]=135463,[14531]=136107,[14747]=135926,
  [14748]=135940,[14749]=135987,[14750]=136170,[14751]=135863,[14752]=135898,[14889]=135967,[14892]=135928,[14898]=136057,
  [14901]=135977,[14908]=135953,[14909]=135973,[14912]=135916,[14913]=135918,[14983]=136023,[15058]=136222,[15237]=135922,
  [15257]=136123,[15259]=136223,[15260]=136126,[15268]=136160,[15270]=136188,[15273]=136224,[15274]=135994,[15275]=136207,
  [15286]=136230,[15318]=136205,[15392]=136184,[15407]=136208,[15473]=136200,[15487]=136164,[16035]=136026,[16038]=135817,
  [16039]=136116,[16040]=135850,[16043]=136097,[16086]=135824,[16089]=135830,[16164]=136170,[16166]=136111,[16173]=136057,
  [16176]=136109,[16178]=135865,[16179]=135859,[16180]=135860,[16181]=136043,[16182]=136052,[16184]=136080,[16187]=136053,
  [16188]=136076,[16189]=136069,[16190]=135861,[16194]=136107,[16252]=135892,[16253]=134952,[16254]=136056,[16255]=132325,
  [16256]=132152,[16258]=136098,[16259]=136023,[16261]=136051,[16262]=136095,[16266]=135814,[16268]=132269,[16269]=132401,
  [16462]=132269,[16487]=136218,[16493]=132312,[16511]=136168,[16513]=132293,[16538]=134950,[16578]=135990,[16689]=136063,
  [16757]=136141,[16814]=136006,[16819]=136065,[16821]=136096,[16833]=136116,[16836]=136104,[16845]=136087,[16850]=135753,
  [16858]=132121,[16864]=136017,[16880]=136062,[16896]=136057,[16902]=135138,[16909]=136075,[16918]=136100,[16929]=134355,
  [16934]=132190,[16940]=132114,[16942]=134297,[16947]=132089,[16958]=132152,[16966]=136231,[16972]=132185,[16979]=132183,
  [16998]=132141,[17002]=136095,[17003]=135879,[17007]=136112,[17050]=136078,[17056]=135881,[17063]=136042,[17069]=136041,
  [17074]=136085,[17079]=132126,[17104]=136074,[17106]=135863,[17111]=136081,[17116]=136076,[17118]=132150,[17123]=136107,
  [17245]=134196,[17322]=136130,[17364]=132314,[17485]=136162,[17778]=135831,[17783]=136157,[17788]=136146,[17793]=136197,
  [17804]=136169,[17810]=136118,[17815]=135817,[17877]=136191,[17917]=136133,[17927]=135827,[17954]=135826,[17959]=136207,
  [17962]=135807,[18094]=136223,[18096]=135830,[18119]=135805,[18126]=135809,[18128]=136136,[18130]=135813,[18135]=135819,
  [18174]=136230,[18179]=136138,[18182]=136126,[18218]=136127,[18223]=136162,[18265]=136188,[18271]=136195,[18288]=136132,
  [18310]=136162,[18427]=132275,[18459]=135813,[18462]=136208,[18530]=135971,[18544]=136092,[18551]=136031,[18562]=134914,
  [18692]=135230,[18694]=136218,[18697]=136172,[18703]=136168,[18705]=136221,[18708]=136082,[18709]=136164,[18731]=136150,
  [18754]=4352493,[18767]=132386,[18769]=136206,[18774]=134131,[18788]=136184,[18821]=136154,[18827]=136139,[19028]=136160,
  [19151]=135942,[19159]=132277,[19168]=136047,[19184]=136100,[19228]=132309,[19239]=136106,[19255]=136223,[19263]=132369,
  [19286]=132293,[19290]=132219,[19295]=132269,[19306]=132336,[19370]=135881,[19376]=132149,[19407]=135860,[19416]=135865,
  [19421]=132212,[19426]=132312,[19434]=135130,[19454]=132218,[19461]=132330,[19464]=132204,[19485]=132271,[19498]=132327,
  [19503]=132153,[19506]=132329,[19507]=135615,[19549]=132159,[19552]=136076,[19557]=132150,[19559]=132242,[19572]=132179,
  [19574]=132127,[19577]=132111,[19578]=132121,[19583]=136080,[19590]=136006,[19596]=132120,[19598]=134297,[19609]=134355,
  [19616]=132091,[19621]=134296,[20042]=135906,[20049]=132275,[20060]=132269,[20066]=135942,[20091]=135873,[20096]=135994,
  [20101]=135863,[20111]=133041,[20117]=135957,[20127]=132110,[20138]=135893,[20143]=135892,[20148]=134952,[20174]=135964,
  [20177]=135882,[20189]=132282,[20196]=135321,[20205]=135736,[20210]=135913,[20216]=135915,[20217]=135995,[20218]=135934,
  [20224]=132325,[20237]=135920,[20244]=135970,[20254]=135933,[20257]=136090,[20262]=132154,[20335]=135924,[20359]=135917,
  [20375]=132347,[20468]=135962,[20473]=135972,[20487]=135963,[20500]=136009,[20502]=135358,[20504]=132307,[20711]=132864,
  [20925]=135880,[23584]=132147,[23785]=136203,[23881]=136012,[23922]=134951,[24293]=134154,[24443]=132163,[24858]=136036,
  [24968]=135900,[25956]=135959,[26022]=135937,[26573]=135926,[27789]=135949,[27811]=135877,[27839]=136165,[27900]=135976,
  [28574]=135733,[28996]=136094,[28999]=136099,[29062]=136032,[29074]=135820,[29082]=132215,[29187]=136041,[29192]=135792,
  [29206]=136044,[29438]=135989,[29441]=136011,[30160]=135791,[30892]=132294,[30894]=132089,[30902]=135540,[30919]=135882,
  -- Extra icons for active trait nodes absent from the original tabs.
  [12792]=132347,[12962]=135995,[15326]=136160,[18073]=135830,[20150]=134952,[29787]=132345,[399956]=236270,
  [400574]=135735,[400588]=236221,[400624]=135809,[400647]=236227,[401859]=135944,[402000]=135948,[402174]=237545,
  [403511]=136163,[407995]=132278,[408120]=236153,[408248]=236151,[408258]=132123,[412732]=136165,[412751]=135821,
  [412758]=135789,[415370]=132266,[415405]=132205,[417051]=132091,[425280]=135923,[425464]=5927650,[426065]=236254,
  [426316]=135823,[427712]=136227,[429144]=135950,[431622]=237539,[437032]=132851,[440529]=132207,[440870]=135808,
  [1223081]=135730,[1223082]=135138,[1223083]=136061,[1223242]=132138,[1223246]=236164,[1223755]=135539,[1223984]=132217,
  [1223987]=236201,[1224697]=135896,[1224716]=132090,[1224782]=132310,[1225132]=135969,[1225139]=136213,[1225214]=237564,
  [1225217]=136217,[1225220]=132221,[1225228]=460695,[1235316]=136185,[1237268]=237539,[1238122]=132183,[1289682]=135271,
  [1290261]=1085608,[1293241]=132158,[1293695]=4226151,[1293817]=135807,[1299346]=132329,[1309631]=136037,[1309950]=252996,
  [1309957]=135895,[1309969]=135972,[1310076]=136149,[1310222]=135124,[1310315]=132369,[1310316]=132359,[1310317]=4667427,
  [1310496]=132178,[1310532]=132215,[1310533]=132155,[1310627]=132147,[1310661]=132204,[1310687]=1412205,[1310711]=135345,
  [1310728]=458797,[1310735]=135878,[1310899]=135895,[1310904]=135933,[1310905]=135926,[1310911]=236256,[1310949]=136158,
  [1310994]=236258,[1311015]=236264,[1311034]=135925,[1311074]=236255,[1311084]=236251,[1311087]=135278,[1311606]=135972,
  [1312002]=135844,[1316697]=460687,[1316709]=132094,[1317006]=134943,[1317257]=132198,[1322605]=538514,[1323963]=236309,
  [1323964]=132356,[1323967]=135727,[1326079]=236222,[1326159]=463284,[1328370]=135983,[1328544]=135911,[1328546]=135978,
  [1328548]=135909,[1328550]=236261,[1328569]=135883,[1328613]=1033484,[1328617]=132131,[1328621]=134206,[1329256]=132302,
  [1329265]=132296,[1329284]=458731,[1329286]=135342,[1329328]=135341,[1329555]=132334,
}
local floor,min,max=math.floor,math.min,math.max
local gold,ink,blue,dim={1,.84,.53},{.96,.90,.78},{.64,.82,.98},{.70,.63,.54}
local base,panel,chosen,night={.075,.062,.055},{.135,.11,.092},{.27,.205,.12},{.057,.092,.13}
local function put(f,p,x,y,w,h)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
  f:SetSize(max(1,w),max(1,h))
  f:Show()
end
local function leave(b)
  if b.info and b.info.item then itemActions.leave(b)
  elseif type(b.liveTip)=="table" then b.liveTip:Hide() b.liveTip=nil
  elseif b.showingTip then b.showingTip=nil NS.Skin.tipHide() end
end
local function enter(b)
  local row=b.info
  if not row then return end
  if row.item and itemActions.enter(b) then return end
  local tip=rawget(_G,"GameTooltip")
  if row.spell and tip and type(tip.SetSpellByID)=="function" then
    tip:SetOwner(b,"ANCHOR_RIGHT")
    local ok,res=pcall(tip.SetSpellByID,tip,row.spell)
    if ok and res~=false then tip:Show() b.liveTip=tip return end
    tip:Hide()
  end
  if row.tip then
    b.showingTip=true
    NS.Skin.tipShow(b,type(row.tip)=="table" and row.tip or {row.tip})
  end
end

-- A lesson row's fixed columns: the level ends at 25, the cost starts at 287. The name is between them,
-- at 37 or, in a list with spell icons, after the icon.
local lessonGold={.85,.70,.35}
local function lessonColumns(b,info,w,h)
  local skin=NS.Skin
  if not b.cost then
    b.level=skin.text(b,"pgBody",lessonGold)
    b.level:SetJustifyH("RIGHT")
    b.cost=skin.text(b,"pgBody",ink)
  end
  b.level:SetText(tostring(info.level or "—"))
  b.cost:SetText(info.cost)
  put(b.level,b,3,0,22,h)
  if b.pic:IsShown() then put(b.pic,b,32,1,h-2,h-2) end
  local x=info.icons and 32+h+3 or 37
  put(b.word,b,x,0,281-x,h)
  put(b.cost,b,287,0,w-290,h)
  -- Alpha and not a darker ink, so the coins in the cost dim too.
  local alpha=info.later and .45 or 1
  for _,text in ipairs({b.level,b.word,b.cost}) do text:SetAlpha(alpha) end
end
-- Draw through a bounded pool. Hidden buttons release their selected row and closures.
local function canvas(host,ctx)
  local skin=NS.Skin
  local pool=type(host.spellPool)=="table" and host.spellPool or {count=0}
  host.spellPool=pool
  if pool.unbind then pool.unbind() pool.unbind=nil end
  local used=0
  local function tile(x,y,w,h,info)
    used=used+1
    local b=pool[used]
    if not b then
      b=CreateFrame("Button",nil,host)
      pool[used]=b
      b.back=skin.rect(b,base)
      b.back:SetAllPoints(b)
      b.pic=b:CreateTexture(nil,"ARTWORK")
      b.word=skin.text(b,"pgBody",ink)
      b.badge=skin.text(b,"line",gold)
      b.shade=skin.rect(b,base,"ARTWORK",2,.92)
      b.shine=skin.rect(b,gold,"HIGHLIGHT",0,.18)
      b.shine:SetAllPoints(b)
      b:SetScript("OnEnter",enter)
      b:SetScript("OnLeave",leave)
      b:SetScript("OnHide",leave)
      itemActions.wire(b,function(self)
        if not self.info then return end
        leave(self)
        -- Committing a focused value can repaint and recycle this button.
        -- Keep the click target from before the repaint.
        local activate,action=self.activate,self.info.action
        if action then
          if pool.focused then pool.focused:ClearFocus() end
          activate(action)
        end
      end)
      b:SetScript("OnMouseWheel",function(self,d)
        if self.info.item then itemActions.leave(self) end
        if self.info.wheel then self.info.wheel(d) end
      end)
    end
    -- A search or a different number of ranks can recycle a tree as a plain tile.
    if type(b.paint)=="table" then
      for _,p in ipairs(b.paint) do p:Hide() end
      for _,line in ipairs(b.links) do line:Hide() end
    end
    if b.info and (b.liveTip and b.info.spell~=info.spell or b.showingTip and b.info.tip~=info.tip) then leave(b) end
    if info.item or b.info and b.info.item then itemActions.bind(b,info.item,info.tip,info.itemVariant) end
    b.info,b.activate=info,ctx.activate
    put(b,host,x,y,w,h)
    b:EnableMouseWheel(info.wheel~=nil)
    b:EnableMouse(info.action~=nil or info.tip~=nil or info.spell~=nil or info.item~=nil or info.wheel~=nil)
    b.shine:SetShown(info.action~=nil)
    skin.fill(b.back,info.bg or (info.active and chosen or base))
    local spec=info.icon and NS.WikiPage.icon(info.icon)
    local start=5
    if spec and (spec.file or spec.atlas) then
      if spec.file then b.pic:SetTexture(spec.file) b.pic:SetTexCoord(.07,.93,.07,.93)
      else b.pic:SetAtlas(spec.atlas) end
      local pad=info.active and 2 or 1
      local size=min(w,h)-pad*2
      put(b.pic,b,pad,pad,size,size)
      if type(b.pic.SetDesaturated)=="function" then b.pic:SetDesaturated(info.later==true) end
      b.pic:SetAlpha(info.later and .48 or 1)
      start=size+6
    else b.pic:Hide() end
    if info.label and start<w-2 then
      skin.font(b.word,info.role or "pgBody",info.fontSize)
      skin.ink(b.word,info.color or (info.active and gold or ink))
      b.word:SetJustifyH(info.align or "LEFT")
      b.word:SetWordWrap(info.wrap or false)
      local text=tostring(info.label)
      if info.accent then
        local first,last=text:find(info.accent,1,true)
        if first then text=text:sub(1,first-1).."|cffadf578"..info.accent.."|r"..text:sub(last+1) end
      end
      b.word:SetText(text)
      put(b.word,b,start,0,w-start-3,h)
    else b.word:Hide() end
    if info.cost then lessonColumns(b,info,w,h)
    elseif b.cost then
      b.level:Hide()
      b.cost:Hide()
      b.word:SetAlpha(1)
    end
    if info.badge then
      local n=#tostring(info.badge)>1 and 18 or 12
      put(b.shade,b,w-n,h-14,n,14)
      put(b.badge,b,w-n,h-14,n,14)
      b.badge:SetJustifyH("CENTER")
      b.badge:SetText(tostring(info.badge))
      skin.ink(b.badge,info.later and dim or ink)
    else b.badge:Hide() b.shade:Hide() end
    return b
  end
  local function finish()
    for i=used+1,pool.count do
      pool[i]:Hide()
      if pool[i].info.item then itemActions.bind(pool[i],nil) end
      pool[i].info,pool[i].activate=nil,nil
    end
    pool.count=used
  end
  return pool,tile,finish
end
-- Keep the selected spell preview alongside the entire ability's rank road.
-- A starting spell can have no recorded trainer even when later ranks do.
local taught=setmetatable({},{__mode="k"})
local function teacherRows(v,a)
  local trainers=D.trainers(a.class)
  local cached=taught[trainers]
  if cached and cached.id==a.id then return cached.rows end
  local byId={}
  for i,r in ipairs(v.rows) do byId[r.spell]=i end
  local teachers={}
  for _,id in ipairs(trainers) do
    local ranks={}
    local lessons=D.teaches(id)
    for _,lesson in ipairs(lessons) do
      local i=byId[lesson.spell]
      if i then ranks[i]=true end
    end
    -- An incomplete class trainer record is distinct from a known non-match.
    if next(ranks) or #lessons==0 then
      local person=D.npc(id) or {}
      local first,last,minimum
      local parts={}
      for i,row in ipairs(v.rows) do
        if ranks[i] then
          local number=tonumber(row.member.rank) or i
          minimum=minimum or number
          if last and number~=last+1 then
            parts[#parts+1]=first==last and tostring(first) or first.."-"..last
            first=nil
          end
          first,last=first or number,number
        end
      end
      if first then parts[#parts+1]=first==last and tostring(first) or first.."-"..last end
      teachers[#teachers+1]={id=id,name=person.name or ("Trainer "..id),zone=person.zone or "—",
        faction=person.side=="H" and "Horde" or person.side=="A" and "Alliance" or person.side=="AH" and "Both" or "—",
        ranks=first and table.concat(parts,", ") or "?",first=minimum or 999,
        action={kind="creature",id=id}}
    end
  end
  taught[trainers]={id=a.id,rows=teachers}
  return teachers
end
rankRoad=function(ctx,v,a)
  local state=ctx.state
  local tree=find(D.trees(a.class),spellTree[a.id])
  if tree then v.subtitle=v.subtitle.." · "..tree.name end
  local teachers={}
  if not a.activeTalent then
    for i,r in ipairs(teacherRows(v,a)) do teachers[i]=r end
  end
  local key=state.teacherSort or "zone"
  table.sort(teachers,function(l,r)
    if l[key]==r[key] then
      if l.name==r.name then return l.id<r.id end
      return l.name<r.name
    end
    if state.teacherDesc then return l[key]>r[key] end
    return l[key]<r[key]
  end)
  v.teachers=teachers
  v.detailWidth=ctx.small and .255 or .31
  v.customKey,v.customDetail="spellRanks",true
  v.custom=function(host,w,h)
    local _,tile,finish=canvas(host,ctx)
    local function cell(x,y,width,height,text,action,bg,color,tip,wheel,spell)
      tile(x,y,width,height,{label=text,action=action,bg=bg,color=color,role="line",align="CENTER",
        tip=tip,wheel=wheel,spell=spell})
    end
    local step=h<550 and 23 or 30
    local labels={"Cast","Cost","Rank","Level","Training"}
    local cols=min(#v.rows,max(1,floor((w-76)/60)))
    local selected=1
    for i,r in ipairs(v.rows) do if r.selected then selected=i end end
    local function bound(n) return max(1,min(n,#v.rows-cols+1)) end
    local start=bound(state.rankFirst or selected-floor(cols/2))
    local function move(delta) state.rankFirst=bound(start-delta) ctx.refresh() end
    local function arrows(y,at,count,total,scroll,label)
      local more=count<total
      local span=more and 46 or 0
      if more then
        cell(0,y,span-1,step,"<",at>1 and function() scroll(count) end,panel,at>1 and gold or dim)
        cell(w-span,y,span-1,step,">",at+count<=total and function() scroll(-count) end,panel,at+count<=total and gold or dim)
        label=label.."    "..at.."-"..(at+count-1).." / "..total
      end
      cell(span,y,w-span*2,step,label,nil,panel,gold,nil,scroll)
    end
    arrows(0,start,cols,#v.rows,move,"Ranks  "..#v.rows)
    for i,label in ipairs(labels) do cell(0,i*step,75,step,label,nil,base,dim,nil,move) end
    local stride=(w-76)/cols
    for i=start,start+cols-1 do
      local r=v.rows[i]
      local f=NS.Wiki.spellFacts(r.spell) or {}
      local cost=rankCost(f,NS.CompendiumSpellData.get(r.spell)) or "—"
      local short=cost:gsub("%% of base ","%% ")
      local values={W.cast(f) or W.cast({castMs=r.member.cast_ms}) or "—",short,r.label,r.cells[1],r.cells[2]}
      for j,value in ipairs(values) do
        cell(76+(i-start)*stride,j*step,stride-1,step-1,value,r.action,r.selected and chosen or j==3 and panel or base,
          (r.selected or j==3) and gold or ink,{r.label,labels[j].."  "..(j==2 and cost or tostring(value))},move,r.spell)
      end
    end
    local y=step*6+8
    if a.activeTalent then
      local unlock=tree and tree.name.." talent" or "Active talent"
      cell(0,y,w,step,unlock..(v.activeTalent and "  ·  Open talent" or ""),v.activeTalent,panel,gold)
      finish()
      return
    end
    local count=max(1,floor((h-y)/step)-2)
    local function clip(n) return max(1,min(n,#teachers-count+1)) end
    local top=clip(state.teacherTop or 1)
    local function scroll(delta) state.teacherTop=clip(top-delta) ctx.refresh() end
    arrows(y,top,count,#teachers,scroll,#teachers>0 and "Class trainers  "..#teachers or "No class trainers recorded")
    y=y+step
    local widths={.36,.32,.15,.17}
    local function row(values,trainer)
      local x=0
      for i,label in ipairs(values) do
        local width=floor(w*widths[i])
        local field=({"name","zone","faction","first"})[i]
        local function sort()
          state.teacherDesc=key==field and not state.teacherDesc or false
          state.teacherSort,state.teacherTop=field,1
          ctx.refresh()
        end
        local tip=trainer and {trainer.name,trainer.zone,trainer.ranks=="?" and "Ranks unknown" or "Ranks "..trainer.ranks}
        cell(x,y,width-1,step-1,label,trainer and trainer.action or sort,trainer and base or panel,
          trainer and (i==1 and blue or ink) or field==key and gold or dim,tip,scroll)
        x=x+width
      end
      y=y+step
    end
    row({"Name","Place","Side","Ranks"})
    for i=top,min(#teachers,top+count-1) do
      local t=teachers[i]
      row({t.name,t.zone,t.faction,t.ranks},t)
    end
    finish()
  end
end

local function switchTree(ctx,t)
  return function()
    local s=ctx.state
    s.tree,s.pick,s.query,s.scroll=t.id,nil,"",0
    if ctx.kind=="class" and ctx.tab~="talents" then NS.Wiki.setTab("talents") else ctx.refresh() end
  end
end

-- Client 71542 Talent.csv (ID -> PrereqTalent_0, PrereqRank_0 + 1).
-- No additional prerequisites are populated. Do not infer point or tier rules.
local requires={
  [32]={29,1},[36]={33,3},[67]={62,2},[71]={72,1},[77]={85,1},[87]={421,3},[121]={127,3},[135]={133,1},
  [137]={641,5},[145]={1601,5},[148]={152,1},[153]={142,2},[156]={155,5},[167]={165,1},[221]={181,5},
  [269]={270,5},[283]={280,1},[301]={187,5},[322]={1201,5},[351]={347,3},[381]={284,1},[403]={1181,5},
  [421]={86,1},[521]={484,1},[541]={542,2},[573]={565,1},[590]={588,5},[602]={613,5},[662]={121,3},
  [681]={1123,3},[721]={562,5},[788]={791,5},[790]={789,1},[792]={763,5},[800]={798,3},[801]={798,3},
  [808]={803,3},[828]={827,1},[831]={824,5},[844]={843,5},[901]={611,3},[921]={761,1},[967]={981,5},
  [968]={961,5},[986]={985,2},[1042]={1041,1},[1081]={1061,1},[1082]={1081,1},[1227]={1226,1},
  [1244]={1262,5},[1282]={1281,1},[1312]={1308,1},[1325]={1321,3},[1349]={1344,5},[1361]={1347,3},
  [1386]={1387,1},[1397]={1393,5},[1402]={1411,5},[1424]={1421,5},[1430]={1431,1},[1433]={1461,5},
  [1502]={1433,1},[1637]={1561,1},[1638]={484,1},[1703]={223,1}
}
-- TalentTab.BackgroundFile joined to ManifestInterfaceData in the same build.
-- The four consecutive FileDataIDs start with BottomLeft, BottomRight, TopLeft, TopRight.
local treeArt={
  [41]=136904,[61]=136908,[81]=136900,[161]=136981,[163]=136989,[164]=136985,[181]=136940,[182]=136936,
  [183]=136944,[201]=136924,[202]=136928,[203]=136932,[261]=136948,[262]=136956,[263]=136952,[281]=136880,
  [282]=136884,[283]=136876,[301]=136969,[302]=136965,[303]=136973,[361]=136888,[362]=136896,[363]=136892,
  [381]=136912,[382]=136916,[383]=136920
}
-- TraitEdge connects these current entries by node in the client. Keep one
-- edge per pair, from the earlier tier. It supplies no verified rank cost.
local traitLinks={
  [129570]=129571,[129573]=129574,[129581]=129582,[129588]=129587,[129592]=129591,[129607]=129606,[129609]=129608,
  [129613]=129612,[129616]=129615,[129622]=129625,[129623]=129628,[129625]=129631,[129648]=129649,[129653]=129650,
  [129661]=129668,[129663]=129669,[129666]=129672,[130014]=130017,[130023]=137869,[130421]=130423,[130422]=130425,
  [130438]=130441,[130445]=130451,[130453]=130457,[130455]=130466,[130464]=130467,[130477]=130481,[130491]=130495,
  [130493]=130496,[130510]=130513,[130515]=130519,[130527]=130530,[130532]=130539,[130546]=130549,[130554]=130555,
  [130557]=130561,[130564]=130568,[130565]=130563,[130568]=130575,[130580]=130583,[130586]=130592,[130604]=130606,
  [130607]=130610,[130608]=130612,[130620]=130622,[130622]=130630,[130625]=130628,[130639]=130642,[130643]=130646,
  [130660]=130657,[130671]=130675,[130677]=130680,[130680]=130686,[130681]=130684,[130689]=130695,[130701]=130706,
  [137864]=130475,[137865]=130486,[137872]=130350,[137873]=130352,[137876]=130349,[141188]=129611,[141191]=130664,
  [141289]=130535,[141293]=130017,
}
local function linkedTalent(t,list)
  if t.current then
    local id=traitLinks[t.id]
    if id then return find(list,id) end
  elseif not t.studio then
    local req=requires[t.id]
    if req then return find(list,req[1]),req[2] end
  end
end
local function paintTree(b,tree,list,pick,w,h,step,size)
  b.paint=type(b.paint)=="table" and b.paint or {}
  local art=treeArt[tree.id]
  for i,offset in ipairs({2,3,0,1}) do
    local p=b.paint[i] or b:CreateTexture(nil,"BORDER")
    b.paint[i]=p
    if art and p:SetTexture(art+offset)~=false then
      p:SetAlpha(.26)
      put(p,b,(i-1)%2*w/2,28+floor((i-1)/2)*h/2,w/2,h/2)
    else p:Hide() end
  end
  b.links=type(b.links)=="table" and b.links or {}
  local n=0
  local function line(x,y,width,height,color)
    n=n+1
    local r=b.links[n] or NS.Skin.rect(b,color,"ARTWORK")
    b.links[n]=r
    NS.Skin.fill(r,color)
    put(r,b,x,y,width,height)
  end
  for _,t in ipairs(list) do
    local parent=linkedTalent(t,list)
    if parent then
      local color=(pick==parent.id or pick==t.id) and gold or {.49,.39,.23}
      local x,y=(parent.x+.5)*w/4,29+parent.y*step+size/2
      local tx,ty=(t.x+.5)*w/4,29+t.y*step+size/2
      if x~=tx then line(min(x,tx),y-1,math.abs(tx-x),3,color) end
      if y~=ty then line(tx-1,min(y,ty),3,math.abs(ty-y),color) end
    end
  end
end

local function talentGrid(tile,ctx,c,v,w,h,y)
  local trees=D.trees(c.id)
  local current=ctx.state.tree or trees[1].id
  local hit
  for _,r in ipairs(v.rows) do if r.selected then hit=r break end end
  local banner=w<1100 and 57 or 82
  if hit then
    local t=hit.talent
    current=t.tree
    local text=t.text or W.text(t.spell)
    local label=t.treeName.." · Tier "..(t.y+1).." · "..(t.max_rank or "—")..(t.max_rank==1 and " rank" or " ranks")
    local canSwitch=ctx.kind=="class" and (c.id==7 or D.hasCurrentTalents(c.id))
    tile(0,y,310,canSwitch and banner-20 or banner,{label=hit.label,icon=hit.icon,role="name",bg=chosen,spell=talentSpell(t,t.spell),tip=hit.tip,
      action=t.spell and talentLink(t,t.spell)})
    if canSwitch then
      tile(0,y+banner-20,310,20,{label=v.legacy and "Show current tree" or "Show legacy tree",role="line",color=blue,
        action=function()
          ctx.state.legacyTalents=not v.legacy
          ctx.state.query,ctx.state.pick="",nil
          ctx.refresh()
        end})
    end
    tile(312,y,w-312,banner/2,{label=label..(text and ("    "..text) or ""),wrap=true,tip=text or label,bg=panel})
    local parent,points=linkedTalent(t,T.talents(c.id,t.tree,v.legacy))
    local available=w-312-(parent and 264 or 0)
    local rw=min(112,floor(available/max(1,#(t.spells or {}))))
    for i,id in ipairs(t.spells or {}) do
      if not NS.Wiki.hidden("spell",id) then tile(312+(i-1)*rw,y+banner/2,rw-2,banner/2,{label="Rank "..talentRank(t,i),
        spell=talentSpell(t,id),tip=t.text or W.text(id) or hit.label,
        icon=rw>88 and hit.icon or nil,bg=panel,color=blue,action=talentLink(t,id)}) end
    end
    if parent then
      local name=parent.name or ("Talent "..parent.id)
      local note=points and ("Requires "..name.." "..points) or ("Linked to "..name)
      tile(w-264,y+banner/2,264,banner/2,{label=note,tip=note,bg=night,color=gold,
        action=function()
          ctx.state.pick,ctx.state.tree,ctx.state.query=parent.id,parent.tree,""
          ctx.refresh()
        end})
    end
  else tile(0,y,w,banner,{label=v.empty,bg=panel}) end
  y=y+banner+5
  local tw=floor((w+6)/#trees)
  local step=floor((h-y-30)/7)
  local names=w>=1100 and step>=65
  local size=min(56,step-(names and 30 or 9))
  for i,tree in ipairs(trees) do
    local x=(i-1)*tw
    local active=tree.id==current
    local list=T.talents(c.id,tree.id,v.legacy)
    local bg=tile(x,y,tw-6,h-y,{bg=active and {.105,.085,.063} or base})
    paintTree(bg,tree,list,hit and hit.id,tw-6,h-y-28,step,size)
    tile(x,y,tw-6,27,{label=tree.name.."  "..#list,icon=tree.icon,active=active,
      action=switchTree(ctx,tree),bg=active and chosen or panel})
    for _,t in ipairs(list) do
      local name=t.name or ("Talent "..t.id)
      local selected=hit and hit.id==t.id
      local key=ctx.state.query or ""
      local faded=key~="" and not name:lower():find(key:lower(),1,true) and tonumber(key)~=t.id and tonumber(key)~=t.spell
      local cx,top=x+(t.x+.5)*(tw-6)/4,y+29+t.y*step
      if names and t.name then
        local width=floor((tw-6)/4)-2
        tile(floor(cx-width/2),top+size,width,26,{label=name,wrap=true,role="line",align="CENTER",
          color=selected and gold or faded and dim or ink,tip=name,bg=selected and chosen or base,
          action=t.spell and talentLink(t,t.spell)})
      end
      tile(floor(cx-size/2),top,size,size,{
        icon=t.art or t.icon or talentArt[t.spell] or {spell=t.spell},spell=talentSpell(t,t.spell),tip={W.talentTip(t),t.text},
        badge=t.max_rank,active=selected,later=faded,bg=selected and gold or panel,
        action=function()
          local s=ctx.state
          s.pick,s.tree=t.id,t.tree
          if faded then s.query="" end
          ctx.refresh()
        end})
    end
  end
end

local function abilityGrid(tile,ctx,c,v,w,h,y)
  local s=ctx.state
  local byLevel=s.order=="level"
  local groups,by={},{}
  for _,tree in ipairs(D.trees(c.id)) do
    local group={label=tree.id==261 and "Elemental Combat" or tree.name,tree=tree,rows={}}
    groups[#groups+1]=group by[tree.id]=group
  end
  local rest={label=byLevel and "All levels" or "General",rows={}}
  groups[#groups+1]=rest
  for _,r in ipairs(v.rows) do
    local group=not byLevel and by[spellTree[r.id]] or rest
    group.rows[#group.rows+1]=r
  end
  local roomy=w>=540 and h>=500
  local head=roomy and 32 or h<330 and 17 or 23
  local gap=roomy and 11 or 0
  local first=true
  local side=roomy and 48 or w<500 and 34 or 44
  local function needed(step)
    local height=0
    for _,g in ipairs(groups) do
      if #g.rows>0 then height=height+gap+head+step*math.ceil(#g.rows/floor(w/step)) end
    end
    return height
  end
  while side>19 and needed(side)>h-y do side=side-1 end
  local n=floor(w/side)
  local step=w/n
  for _,g in ipairs(groups) do
    if #g.rows>0 then
      y=y+gap
      tile(0,y,w-(first and 139 or 0),head,{label=g.label.."   "..#g.rows,icon=not roomy and g.tree and g.tree.icon,color=ink,role=roomy and "pgBody" or "line",bg=base,
        tip=g.tree and "Open "..g.label.." talents",action=g.tree and switchTree(ctx,g.tree)})
      if first then
        for k,name in ipairs({"By tree","By level"}) do
          tile(w-138+(k-1)*69,y,68,head-1,{label=name,active=byLevel==(k==2),role="line",
            align="CENTER",action=function()
              s.pick=v.activeSpell.id
              s.order=k==2 and "level" or "tree"
              ctx.refresh()
            end})
        end
        first=false
      end
      y=y+head
      for i,r in ipairs(g.rows) do
        local size=side-(roomy and 5 or 3)
        tile(floor(((i-1)%n)*step),y+floor((i-1)/n)*side,size,size,{
          icon=r.icon,spell=r.spell,tip=r.tip,badge=r.first or (r.ability.activeTalent and "T" or nil),
          active=r.selected,bg=r.selected and gold or {.22,.18,.125},
          later=r.first and r.first>s.level,action=r.action})
      end
      y=y+side*math.ceil(#g.rows/n)
    end
  end
end

local positive,negative={.68,.96,.47},{1,.49,.39}

local schools={[1]="Physical",[2]="Holy",[4]="Fire",[8]="Nature",[16]="Frost",[32]="Shadow",[64]="Arcane"}
local function number(n)
  return tostring(floor(n*100+.5)/100)
end
local function castTime(e)
  if e.channel then return number(e.duration).." s" end
  return e.cast and (e.cast==0 and "Instant" or number(e.cast).." s") or "—"
end
-- The card and hover both retain the full units for compact rank headings.
local smallHeading={
  ["Fire damage per target"]="Fire / target",["Fire damage per bolt"]="Fire / bolt",
  ["Fire damage per pulse"]="Fire / pulse",["Fire damage per hit"]="Fire / hit",
  ["Frost damage per proc"]="Frost / proc",["Nature damage per orb"]="Nature / orb",
  ["Attack power per proc"]="AP / proc",["Health and mana (%)"]="HP / mana %",
  ["Magic effects purged"]="Magic purged",["Physical damage blocked"]="Phys. blocked",
  ["Ranged damage blocked"]="Range blocked",["Slow radius (yd)"]="Radius (yd)",
  ["Diseases cured"]="Diseases",["Mana per pulse"]="Mana / pulse",
  ["Healing per pulse"]="Heal / pulse",["Mana refunded (%)"]="Mana back %",
  ["Health restored"]="HP restored",["Other cooldowns"]="Cooldowns",
  ["Movement speed (%)"]="Speed (%)",["Melee attack power"]="Melee AP",
  ["Fire resistance"]="Fire resist",["Frost resistance"]="Frost resist",["Nature resistance"]="Nature resist",
}
local function shorten(s,width)
  s=tostring(s or "—")
  local n=max(4,floor((width-7)/6))
  if #s<=n then return s end
  -- An en dash in a range occupies one character, even in a compact column.
  local count,cut=0
  for i in s:gmatch("()[^\128-\191]") do
    count=count+1
    if count==n-2 then cut=i end
    if count>n then return s:sub(1,cut-1).."..." end
  end
  return s
end
-- A paired rate reads direct / periodic. Hovering the cell shows the full
-- coefficient with units, including the per-tick or per-wave qualifier.
local function rateLabel(value,width)
  if shorten(value,width)==value then return value end
  local first,second=value:match("^([%d%.]+)%% %+ ([%d%.]+)%%")
  if not first then second,first=value:match("^([%d%.]+)%%/tick %+ ([%d%.]+)%%") end
  if first then return first.."/"..second.."%" end
  return (value:gsub("%% / ","/"):gsub(" per bonus tick","/tick"):gsub(" per ","/")
    :gsub(" Block Value"," BV"):gsub(" max health"," HP"):gsub(" weapon"," wep.")
    :gsub(" spell power"," SP"):gsub(" healing",""):gsub(" full hit"," hit")
    :gsub(" on impact",""):gsub("/block","/blk"):gsub("/tick","/t"):gsub("/wave","/w"))
end

-- The three original Shaman calculators expose the same inputs and units
-- as the other classes but retain their own rounding rules and proc logic.
local function estimate(sim,id)
  if not sim then return end
  local e=sim.estimate(id)
  if not e then return end
  if not sim.universal then
    e.kind=sim.family==331 and "Healing" or "Damage"
    e.numeric,e.cost,e.baseCost,e.resource=true,e.mana,e.baseMana,"Mana"
  end
  return e
end

-- Compare the actual displayed bounds. Some spells supply only a combined
-- change for a hit and a burn. Never treat the burn as the high end of a hit.
local function contribution(e)
  if not e or not e.numeric or e.base==e.total then return end
  local function bounds(value)
    local n=tonumber(value)
    if n then return n,n end
    local lo,hi=tostring(value):match("^([%d%.]+)–([%d%.]+)$")
    return tonumber(lo),tonumber(hi)
  end
  local a,b=bounds(e.base)
  local c,d=bounds(e.total)
  if not (a and b and c and d) then return e.delta and e.delta~="0" and e.delta or nil end
  local low,high=min(c-a,d-b),max(c-a,d-b)
  local function signed(n) return (n>0 and "+" or "")..number(n) end
  if low==high then return signed(low) end
  return signed(low).."–"..number(high)
end

local function effectivePower(sim,e,power)
  if power=="sp" and sim.inputs.heal and e.kind=="Healing" then return "heal" end
  return power
end

local function summaryOf(sim,e)
  local gain=contribution(e)
  local suffix=gain and " ("..gain..")" or ""
  local amount=e.total..suffix
  if sim.family==331 then return "Heals for "..amount.." health." end
  if sim.family==8050 then return "Deals "..amount.." Fire damage (hit + "..e.duration.." s burn)." end
  if sim.family==403 then return "Hurls a bolt of lightning at the target for "..amount.." Nature damage." end
  if sim.family==408341 and e.numeric then
    return "Deals "..amount.." Fire damage per enemy within 10 yd of your active Fire totem."
  end
  local text=e.summary
  if not text or text==sim.raw.name then text=e.description or text or sim.raw.name end
  if gain and not text:find(e.total,1,true) then return text.." · "..e.total..suffix end
  return text..suffix
end

-- The wide guide overlays the right side of the cast. The smaller view
-- temporarily uses the whole preview area so the rank and inputs stay put.
local function breakdown(ctx,tile,sim,e,row,power,x,y,w,h,overlay)
  local s=ctx.state
  local wide=w>=615 and h>=216
  if overlay then
    local width=min(415,floor(w*.55))
    x,y,w,h=x+w-width-16,y+17,width,h-53
  end
  local lines={}
  local function paragraph(s,color)
    if not s or s=="" then return end
    local current=""
    local limit=floor((w-42)/(wide and 7 or 6.6))
    for word in tostring(s):gmatch("%S+") do
      if #current+#word>limit and current~="" then
        lines[#lines+1]={current,color}
        current=""
      end
      current=current=="" and word or current.." "..word
    end
    if current~="" then lines[#lines+1]={current,color} end
  end
  local heading="Base description and preview assumptions"
  if s.coeffGuide then
    local key=effectivePower(sim,e,power)
    local label=NS.CompendiumInputs.label(key)
    heading=label.." coefficient"
    if not overlay then heading=heading.." · "..row.label.." · "..rank(row.member) end
    local value=sim.inputs[key].." "..label:lower()
    local percent=tonumber(e.coeff:match("^([%d%.]+)%%$"))
    if percent then
      local raw=sim.inputs[key]*percent/100
      if wide then
        local unit=e.kind=="Healing" and "healing" or e.kind=="Damage" and "damage" or "to the effect"
        paragraph("Each point adds "..tostring(percent/100).." "..unit.." before bonuses.",ink)
      end
      paragraph(value.." × "..e.coeff.." · +"..number(raw)..(wide and "" or " before bonuses and rounding"),ink)
      if e.gain and math.abs(raw-e.gain)>.01 then
        paragraph("After power modifiers · +"..number(e.gain),ink)
      end
    else
      paragraph(value.." · "..e.coeff,ink)
    end
    paragraph("Base at level "..s.level.." · "..e.base,dim)
  else
    local raw=sim.raw or NS.CompendiumSpellData.get(row.member.id)
    paragraph("Learned rank · "..(e.description or NS.CompendiumDescription.text(raw) or row.label),ink)
    paragraph("Preview at level "..s.level..". Level scaling can change the base amount.",dim)
    if e.coeff and e.coeff~="" then paragraph("Coefficient · "..e.coeff,blue) end
    for _,note in ipairs(e.notes or {}) do paragraph(note,blue) end
  end
  for _,group in ipairs({sim.talents,sim.modifiers}) do
    for _,row in ipairs(group) do
      if sim.enabled and (row.points or 0)>0 then
        local effect=row.describe and row.describe(sim) or row.effect or ""
        paragraph(row.label.." "..row.points.."/"..row.max.." · "..effect,gold)
      end
    end
  end
  paragraph(summaryOf(sim,e),positive)
  local head=overlay and 57 or wide and 38 or 22
  local line=wide and 22 or 18
  local n=max(1,floor((h-head-4)/line))
  local last=max(1,#lines-n+1)
  local top=min(last,max(1,s.effectTop or 1))
  local function scroll(d)
    s.effectTop=min(last,max(1,top-d))
    ctx.refresh()
  end
  local bg=overlay and {.055,.049,.075} or base
  if overlay then tile(x-1,y-1,w+2,h+2,{bg={.50,.39,.22},wheel=scroll}) end
  tile(x,y,w,h,{bg=bg,wheel=scroll})
  local pad=overlay and 57 or wide and 10 or 0
  local span=w-pad-(last>1 and 86 or 4)
  if overlay then
    tile(x+9,y+8,42,42,{icon=row.member.icon,spell=row.member.id,bg=bg,wheel=scroll})
    local name=row.label.." · "..rank(row.member)
    tile(x+pad,y+29,span,21,{label=shorten(name,span),tip=name,color=blue,role="pgBody",bg=bg,wheel=scroll})
  end
  tile(x+pad,y+(overlay and 6 or 0),span,overlay and 23 or head,{label=shorten(heading,span),tip=heading,
    color=gold,role=wide and "pgHead" or "line",bg=overlay and bg or panel,wheel=scroll})
  if last>1 then
    for i,d in ipairs({1,-1}) do
      tile(x+w-84+(i-1)*42,y,41,22,{label=d==1 and "<" or ">",align="CENTER",bg=panel,wheel=scroll,
        action=function() scroll(d*n) end,tip="Page through effect details"})
    end
  end
  for i=top,min(#lines,top+n-1) do
    tile(x+6,y+head+(i-top)*line,w-12,line,{label=lines[i][1],role=wide and "pgBody" or "line",
      bg=bg,color=lines[i][2],wheel=scroll,tip=lines[i][1]})
  end
end

local function spellCard(pool,tile,host,ctx,sim,row,e,status,x,y,w,h,sm,power,other,overlay)
  local s,m=ctx.state,row.member
  local school=sim.raw and schools[sim.raw.school_mask]
  if not sim.raw then school=sim.family==8050 and "Fire" or "Nature" end
  local category=(school and school~=row.group and school.." · " or "")..row.group
  local meta=category..(m.level and " · Level "..m.level or "")
  if status~="Level met" then
    meta=status:find("^Requires level") and category.." · "..status or meta.." · "..status
  end
  local top=sm and 44 or 63
  local inset=sm and 4 or 14
  local icon=top-(sm and 4 or 12)
  local right=x+w-(power and 198 or 0)
  local start=x+inset+icon+5
  local width=right-start
  tile(x,y,w,h,{bg=panel})
  tile(x+inset,y+(top-icon)/2,icon,icon,{icon=m.icon,spell=m.id,action=row.actionLink})
  local name=row.label..(rank(m)=="Unranked" and "" or "   "..rank(m))
  local role=sm and "pgBody" or #name*11<=width-12 and "pgTitle" or "name"
  tile(start,y,width,top-18,{label=shorten(name,width),bg=panel,role=role,color=gold,tip=row.tip,action=row.actionLink})
  tile(start,y+top-20,width,19,{label=shorten(meta,width),bg=panel,role="line",tip=meta,color=blue})
  local dual=power=="sp" and #other==1 and other[1]=="heal"
  local inputH=#other>0 and 26 or 0
  local inputX,inputY,inputW=x+inset,y+top,w-2*inset
  if dual then inputX,inputY,inputW=right,y+24,150 end
  if sim.universal then NS.CompendiumInputs.draw(pool,host,ctx,sim,inputX,inputY,inputW,26,tile,other) end
  if power then
    NS.CompendiumInputs.power(pool,host,ctx,sim,power,x+w,y,tile)
    if e.coeff and e.coeff~="" then
      local cy=dual and effectivePower(sim,e,power)=="heal" and y+24 or y
      if #e.coeff<=8 then
        tile(x+w-48,cy,48,24,{label=e.coeff,role="small",align="CENTER",color=gold,bg=panel,tip="Scaling coefficient"})
      end
      tile(right,y+24+(dual and 24 or 0),198,20,{label="How coefficients work >",role="line",align="RIGHT",
        bg=panel,color=blue,tip={"Scaling coefficient",e.coeff},action=function()
          s.coeffGuide,s.effectDetails,s.effectTop=not s.coeffGuide,nil,1
          ctx.refresh()
        end})
    end
  end
  local facts={}
  if e.cost then
    local change=e.baseCost and e.cost-e.baseCost or 0
    facts[#facts+1]=number(e.cost).." "..e.resource..(change~=0 and string.format(" (%+g)",change) or "")
  elseif e.resource=="Mana" and (sim.inputs.baseMana or 0)==0 then
    for _,cost in ipairs(sim.raw.costs) do
      if (cost.cost_pct or 0)>0 then facts[#facts+1]=number(cost.cost_pct).."% base mana" break end
    end
  end
  if e.cast or e.channel then facts[#facts+1]=castTime(e)..(e.channel and " channel" or "") end
  if e.yards then facts[#facts+1]=number(e.yards).." yd" end
  if (e.cooldown or 0)>0 then facts[#facts+1]=number(e.cooldown).." s cooldown" end
  if not e.channel and (e.duration or 0)>0 then facts[#facts+1]=number(e.duration).." s duration" end
  local stat=table.concat(facts,sm and " | " or "    |    ")
  local at=y+top+inputH
  local bottom=y+h-(sm and 21 or 30)
  local line=sm and 18 or 29
  local summary=summaryOf(sim,e)
  local change=contribution(e)
  local accent
  if change then
    local extra="("..change..")"
    local total=e.total.." "..extra
    accent=summary:find(total,1,true) and total or extra
  end
  local tip={row.label.." · "..rank(m),summary}
  if e.description and e.description~=summary then tip[#tip+1]="Learned rank · "..e.description end
  local span=w-2*inset
  tile(x+inset,at,span,line,{label=shorten(stat,span),bg=panel,role=sm and "line" or "pgBody",tip=stat})
  tile(x+inset,at+line,span,bottom-at-line,{label=shorten(summary,span*(sm and 1.8 or 1.55)),wrap=true,
    bg=panel,role=sm and "line" or #summary<102 and "pgHead" or "pgBody",color=accent and gold or ink,
    accent=accent,tip=tip})
  local note=sim.example and "Example inputs" or ""
  if e.notes and e.notes[1] and not (e.coeff and e.notes[1]:find(e.coeff,1,true)) then
    note=note..(note~="" and " · " or "")..e.notes[1]
  end
  local showing=s.effectDetails or s.coeffGuide
  local function toggle()
    s.effectDetails,s.coeffGuide,s.effectTop=not showing,nil,1
    ctx.refresh()
  end
  if note~="" then
    local caption=note
    if sm and sim.example and shorten(note,span-201)~=note then
      caption=note:gsub("^Example inputs · ","Example · ")
    end
    tile(x+inset,bottom,span-201,y+h-bottom,{label=shorten(caption,span-201),bg=panel,color=dim,role="line",tip=note,action=toggle})
  end
  tile(x+w-inset-200,bottom,110,y+h-bottom,{label=overlay and "Close guide" or showing and "Cast preview" or "Effect details",align="CENTER",
    role="line",bg=panel,color=blue,action=toggle})
  tile(x+w-inset-90,bottom,90,y+h-bottom,{label="Open spell",role="line",align="CENTER",color=blue,bg=panel,action=row.actionLink})
end

local function compare(pool,tile,host,ctx,v,x,y,w,h)
  local selected=v.activeSpell
  local sim=v.simulation
  local power,other=NS.CompendiumInputs.split(sim)
  if not power or not selected then NS.CompendiumInputs.power(pool,host,ctx,sim,nil) end
  if not (sim and sim.universal) then NS.CompendiumInputs.hide(pool) end
  if not selected then
    if pool.cast then pool.cast:Hide() end
    tile(x,y,w,36,{label=v.empty,bg=panel})
    return
  end
  local a,m=selected.ability,selected.member
  local state=ctx.state
  local sm=w<615 or h<545
  local step=sm and 19 or 28
  local title=sm and 23 or 37
  local header=sim and ((sm and 117 or 173)+(#other>0 and 26 or 0)) or (sm and 76 or 106)
  -- Leave room for both rows of inputs, even on a spell with only one. The
  -- next spell will reuse the same power field at precisely the same point.
  local movie=min(floor(w*.39),max(66,h-y-(sm and 143 or 199)-title-step*(sm and 6 or 7)))
  pool.cast=pool.cast or NS.CompendiumArt.preview(host)
  local e=estimate(sim,m.id)
  if not (power and e and e.coeff and e.coeff~="") then state.coeffGuide=nil end
  local detail=e and (state.effectDetails or state.coeffGuide)
  local overlay=state.coeffGuide and pool.cast and not sm and movie>=216
  if pool.cast then
    if detail and not overlay then pool.cast:Hide()
    else
      -- Earlier tiles can be recycled for this guide. Keep the shared cast
      -- below them independently of button allocation order.
      if pool.cast.SetFrameLevel and host.GetFrameLevel then pool.cast:SetFrameLevel(host:GetFrameLevel()) end
      put(pool.cast,host,x,y,w,movie)
    end
  end
  if detail then breakdown(ctx,tile,sim,e,selected,power,x,y,w,movie,overlay) end
  y=y+movie
  local env=NS.env and NS.env() or {}
  local function status(r)
    if r.level and r.level>state.level then return "Requires level "..r.level,negative,"x " end
    if env.spell and env.spell(r.id)==true then return "Learned",positive,"* " end
    if r.talentGate then return "Requires talent",gold,"" end
    return r.level and "Level met" or "Unknown",ink,r.level and "+ " or ""
  end
  if e then
    spellCard(pool,tile,host,ctx,sim,selected,e,status(m),x,y,w,header,sm,power,other,overlay)
  else
    local info=NS.Wiki.spellFacts(m.id) or {}
    local text=selected.skill and "Train Mail armor proficiency at level "..m.level.."." or info.text
    if not text or text=="" or text:find("$",1,true) then text="Spell "..m.id end
    local top=sm and 42 or 56
    local icon=sm and 34 or 43
    local inset=sm and 4 or 12
    local tx=x+inset+icon+2
    local tw=w-112-inset-icon-2
    local meta=selected.group..(m.level and " · Level "..m.level or "")
    local facts=(W.cost(info) or "—").."     |     "..(W.cast(info) or "—").."     |     "..(W.range(info) or "—")
    tile(x,y,w,header,{bg=panel})
    tile(x+inset,y+floor((top-icon)/2),icon,icon,{icon=m.icon,bg=base,spell=m.id,action=selected.actionLink})
    tile(tx,y,tw,top-18,{label=selected.label.."   "..rank(m),role=sm and "pgBody" or "name",
      tip=selected.tip,bg=panel,color=gold,action=selected.actionLink})
    tile(tx,y+top-19,tw,18,{label=meta,role="line",bg=panel,color=blue,tip=meta})
    tile(x+w-112,y,112,top,{label=selected.skill and "Open Skills" or "Open spell",align="CENTER",bg=panel,color=blue,action=selected.actionLink})
    local lineH=floor((header-top)/2)
    tile(x+inset,y+top,w-inset*2,lineH,{label=facts,bg=panel,role=sm and "line" or "pgBody",tip=facts})
    tile(x+inset,y+top+lineH,w-inset*2,lineH,{label=text,bg=panel,role=sm and "line" or "pgBody",tip=text})
  end
  y=y+header+1
  local ranks,index={},1
  for _,r in ipairs(a.members) do
    if not NS.Wiki.hidden("spell",r.id) then
      ranks[#ranks+1]=r
      if r.id==m.id then index=#ranks end
    end
  end
  local count=max(1,floor((h-y-title-step)/step))
  local function limit(i) return max(1,min(i,#ranks-count+1)) end
  local first=limit(state.rankBase==m.id and state.rankTop or index-floor(count/2))
  local function wheel(d)
    state.rankBase,state.rankTop=m.id,limit(first-d)
    ctx.refresh()
  end
  local heading=#ranks==1 and "Rank details" or "Rank comparison"
  if #ranks>count then heading=heading.."    "..first.."–"..(first+count-1).." of "..#ranks end
  tile(x,y,w,title,{label=heading,bg=panel,color=gold,role=sm and "line" or "pgBody",wheel=wheel})
  if sim and #sim.talents+#sim.modifiers>0 then
    tile(x+w-140,y,140,title,{label=(sim.enabled and "[x]" or "[ ]").." Apply bonuses",
      role=sm and "line" or "pgBody",color=gold,bg=panel,align="CENTER",
      action=function() sim.setEnabled(not sim.enabled) state.modifierMenu=nil ctx.refresh() end,
      tip="Toggle optional talents and modifiers. Numeric inputs stay active."})
  end
  y=y+title
  local scale=e and e.coeff and e.coeff~=""
  -- A fixed utility effect such as a teleport destination has no numeric
  -- bonus. Give it the full result column instead of listing it twice.
  local fixed=#ranks==1 and e and not e.numeric and e.base==e.total
  local result=fixed and 6 or 8
  local widths=fixed and {.17,.10,.14,.14,.15,.30}
    or e and {.126,.088,.105,.100,.121,.145,.145,.17} or {.21,.14,.26,.18,.21}
  local function line(at,labels,r,z)
    if fixed then labels={labels[1],labels[2],labels[3],labels[4],labels[5],labels[8]} end
    local active=r and r.id==m.id
    local bg=not r and panel or active and chosen or at%2==0 and base or {.09,.079,.071}
    local left=x
    local mark,color,prefix
    if r then
      mark,color,prefix=status(r)
      labels[1]=prefix..labels[1]
    end
    local function choose()
      state.effectTop=1
      state.pick=selected.id
      state.rankPick,state.rankLevel,state.rankQuery=r.id,state.level,state.query
      state.rankBase,state.rankTop=r.id,first
      ctx.refresh()
    end
    for i,value in ipairs(labels) do
      local width=floor((w-5)*widths[i])
      local improved=z and (i==result and z.total~=z.base or i==7 and contribution(z) or
        i==3 and z.cost and z.baseCost and z.cost<z.baseCost or
        i==4 and z.baseCast and z.cast<z.baseCast or i==5 and not scale and z.baseYards and z.yards>z.baseYards)
      local shown=value
      if not r and i==result and shorten(value,width)~=value then shown=smallHeading[value] or value end
      if r and i==5 and scale then shown=rateLabel(value,width) end
      if r and i==1 then
        if rank(r)=="Unranked" then shown="Unranked"
        elseif rank(r)=="Active talent" then shown=prefix.."Active"
        elseif sm and rank(r)=="Shapeshift" then shown=prefix.."Form" end
      end
      local tip
      if r then
        tip={selected.label,rank(r).." · "..mark,tostring(value)}
        if z and scale and z.yards then tip[#tip+1]="Range "..number(z.yards).." yd" end
        tip[#tip+1]="Click to preview this rank"
      elseif i==7 then tip="Change from base, including numeric inputs and active bonuses."
      elseif shown~=value or shorten(shown,width)~=tostring(shown) then tip=value end
      tile(left,y,width,step-1,{label=shorten(shown,width),bg=bg,role=sm and "line" or "pgBody",align=i==1 and "LEFT" or "CENTER",
        color=not r and gold or i==1 and color or improved and positive or active and gold or ink,
        tip=tip,wheel=wheel,action=r and choose})
      left=left+width
    end
    y=y+step
  end
  line(0,e and {"Rank",sm and "Lv" or "Level",e.resource or "Cost","Cast",scale and "Coeff." or "Range","Base",
      sm and "Bonus" or power and "Power + talents" or "Change",e.kind or "Effect"}
    or {"Rank","Level","Cost","Cast","Range"})
  local start=y
  for i=first,min(#ranks,first+count-1) do
    local r=ranks[i]
    local z=r.id==m.id and e or estimate(sim,r.id)
    if z then
      local cost=z.cost and number(z.cost) or "—"
      if not sm and z.cost and z.baseCost and z.cost~=z.baseCost then cost=cost.." ("..number(z.cost-z.baseCost)..")" end
      local extra=scale and (z.coeff or "—") or z.yards and number(z.yards).." yd" or "—"
      line(i,{rank(r),r.level or (r.talentGate and "Talent" or "—"),cost,castTime(z),extra,z.base or "—",
        contribution(z) or (z.numeric and z.total==z.base and "0" or "—"),z.total or "—"},r,z)
    else
      local f=NS.Wiki.spellFacts(r.id) or {}
      line(i,{rank(r),r.level or "—",W.cost(f) or "—",W.cast(f) or W.cast({castMs=r.cast_ms}) or "—",W.range(f) or "—"},r)
    end
  end
  if count<#ranks then
    local track=count*step
    tile(x+w-4,start,4,track,{bg=panel,wheel=wheel})
    tile(x+w-4,start+floor((first-1)*track/#ranks),4,floor(track*count/#ranks),{bg=gold,wheel=wheel})
  end
end

local function trainerMap(pool,tile,host,ctx,v,w,h,y)
  local s=ctx.state
  local left=floor(w*.57)
  local right=w-left-6
  local row=pick(ctx,v)
  if pool.world then pool.world:Hide() end
  if not row then
    if pool.map then pool.map:Hide() end
    tile(0,y,w,34,{label=v.empty})
    return
  end
  local function scroll(key,total,count)
    local function bound(n) return max(1,min(n,total-count+1)) end
    local first=bound(s[key] or 1)
    return first,function(d) s[key]=bound(first-d) ctx.refresh() end
  end
  local step=ctx.small and 30 or 36
  local count=max(1,floor((h-y-28)/step))
  local first,wheel=scroll("trainerTop",#v.rows,count)
  tile(left+6,y,right,26,{label="Trainers   "..#v.rows,bg=panel,color=gold,wheel=wheel})
  for i=first,min(#v.rows,first+count-1) do
    local r=v.rows[i]
    local top=y+28+(i-first)*step
    local bg=r.selected and chosen or i%2==0 and panel or base
    local half=floor(right*.55)
    tile(left+6,top,half,step-1,{label=r.label,icon=W.BANNER[r.side],active=r.selected,tip=r.tip,
      bg=bg,action=r.action,wheel=wheel})
    tile(left+6+half,top,right-half,step-1,{label=r.zone or "—",color=blue,bg=bg,tip=r.tip,action=r.action,wheel=wheel})
  end
  local lines=v.detail.lines
  tile(0,y,left-255,28,{label=row.label,color=gold,role="name",bg=panel,action=lines[1].action})
  tile(left-254,y,125,28,{label=s.localMap and "World map" or "Zone map",bg=night,
    action=function() s.localMap=not s.localMap s.lessons=false ctx.refresh() end})
  tile(left-128,y,128,28,{label=s.lessons and "Show map" or "Lessons",bg=chosen,
    action=change(ctx,"lessons",not s.lessons)})
  y=y+30
  if s.lessons then
    if pool.map then pool.map:Hide() end
    local n=floor((h-y)/22)
    local start,move=scroll("lessonTop",#lines-1,n)
    -- Asked once for the list, so every name starts at the same place.
    local art=lines[2].icon and NS.WikiPage.icon(lines[2].icon)
    local icons=art~=nil and (art.file or art.atlas)~=nil
    for i=start,min(#lines-1,start+n-1) do
      local line=lines[i+1]
      tile(0,y+(i-start)*22,left,21,{label=line.label,level=line.level,cost=line.value,later=line.later,icons=icons,
        icon=line.icon,spell=line.spell,action=line.action,tip=line.label,bg=i%2==0 and panel or base,wheel=move})
    end
    return
  end
  local marks,zones,byMap={},{},{}
  for i,r in ipairs(v.rows) do
    if r.map then
      local zone=byMap[r.map]
      if not zone then
        zone={map=r.map,key="m"..r.map,name=r.zone or ("Map "..r.map),count=0}
        zone.action=function()
          s.trainerTop=max(1,i-3)
          r.action()
        end
        zones[#zones+1]=zone
        byMap[r.map]=zone
      end
      zone.count=zone.count+1
      zone.tip=zone.count.." trainers"
    end
    if r.map and r.map==row.map then
      local npc=NS.DB.npc(r.id,NS.WikiCreature.side())
      for _,p in ipairs(npc and npc.spawns and npc.spawns[r.map] or {}) do
        if p[1] and p[2] then
          marks[#marks+1]={x=p[1],y=p[2],id=r.id,name=r.label,tip=r.label}
        end
      end
    end
  end
  local spec={map=row.map,label=row.zone,zone=row.zone}
  local loc=row.zone or "Location unavailable"
  for _,p in ipairs(marks) do
    if p.id==row.id then loc=loc..("   %.1f, %.1f"):format(p.x,p.y) break end
  end
  tile(0,h-29,left,28,{label=loc,bg=panel,color=blue,tip="Open trainer",action=lines[1].action})
  pool.map=pool.map or CreateFrame("Frame",nil,host)
  if not s.localMap and NS.CompendiumHomeMap then
    pool.map:Hide()
    pool.world=pool.world or CreateFrame("Frame",nil,host)
    put(pool.world,host,0,y,left,h-y-31)
    NS.CompendiumHomeMap.draw(pool.world,left,h-y-31,{zones=zones,zone=byMap[row.map],countOnly=true},ctx)
    return
  end
  if pool.world then pool.world:Hide() end
  put(pool.map,host,0,y,left,h-y-31)
  NS.WikiMap.embed(spec,marks,{mapChoice={id=row.id}},"Trainers")
  if row.map and NS.WikiMap.thumb(pool.map,spec) and NS.CompendiumPlaces then
    pool.unbind=NS.CompendiumPlaces.bind(pool.map,function(pin)
      for _,r in ipairs(v.rows) do if pin.id==r.id then r.action() return end end
    end)
  else
    pool.map:Hide()
    tile(0,y,left,30,{label="Map unavailable"})
  end
end

local function custom(ctx,v,c,section)
  local s=ctx.state
  v.customKey="Class"..section
  v.custom=function(host,w,h)
    local pool,tile,finish=canvas(host,ctx)
    local y=0
    if section=="talents" then talentGrid(tile,ctx,c,v,w,h,y)
    elseif section=="trainers" then trainerMap(pool,tile,host,ctx,v,w,h,y)
    else
      local left=floor(w*.436)
      local controls=v.simulation and min(202,max(116,floor(h*.285))) or 0
      abilityGrid(tile,ctx,c,v,left,h-controls-5,y)
      if controls>0 then NS.CompendiumModifiers.draw(ctx,0,h-controls,left,controls,v.simulation,tile) end
      compare(pool,tile,host,ctx,v,left+10,y,w-left-10,h)
    end
    finish()
  end
  v.onKey=function(key)
    local i=1
    for at,r in ipairs(v.rows) do if r.selected then i=at break end end
    local row=v.rows[i]
    if not row then return end
    if key=="ENTER" then
      ctx.activate(section=="talents" and (row.spell and talentLink(row.talent,row.spell)
        or {kind="talent",id=row.id}) or v.detail.lines[1].action)
    elseif key=="UP" or key=="DOWN" then
      i=max(1,min(#v.rows,i+(key=="UP" and -1 or 1)))
      if section=="trainers" then s.trainerTop=max(1,i-3) end
      v.rows[i].action()
    end
  end
end

local function abilities(ctx,v,c)
  local matches=query(ctx,v,"Spell or ID")
  v.columns=columns("Spell","Requires","Ranks")
  local wanted=tonumber(ctx.state.query)
  local headers=D.abilityHeaders()
  if not headers then v.empty="Spell index unavailable." return end
  local s=ctx.state
  local function add(a,m,skill)
    if not a then return end
    local name=a.name
    if not wanted and not matches(name,a.id) then return end
    if not wanted then m=eligibleRank(a,s.level) or m end
    if s.rankPick and s.rankLevel==s.level and s.rankQuery==s.query then
      m=find(a.members,s.rankPick) or m
    end
    local row={id=a.id,label=name,spell=m.id,icon=m.icon,tip={name,rank(m)},level=m.level,
      first=a.members[1].level,ability=a,member=m,skill=skill,
      cells={m.level or "—",#a.members}}
    selected(ctx,v,row)
    row.action=function()
      if s.pick~=row.id then
        s.rankPick,s.modifierMenu,s.modifierTop,s.coeffGuide=nil,nil,nil,nil
      end
      s.pick=row.id
      ctx.refresh()
    end
  end
  for base,cid in headers do
    if cid==c.id then add(D.ability(base,wanted)) end
  end
  -- Armor training is a skill in the database, separate from ability headers.
  if c.id==7 and (not wanted or wanted==8737) and not NS.Wiki.hidden("spell",8737) then
    for _,r in ipairs(D.armour(c.id)) do
      if r.skill==413 and r.min_level then
        local m={id=8737,icon=132627,level=r.min_level,subtext="Proficiency"}
        add({id=m.id,name="Mail",members={m}},m,true)
      end
    end
  end
  local order={}
  if ctx.state.order~="level" then
    for i,t in ipairs(D.trees(c.id)) do order[t.id]=i end
  end
  table.sort(v.rows,function(a,b)
    local ta,tb=order[spellTree[a.id]] or 99,order[spellTree[b.id]] or 99
    if ta~=tb then return ta<tb end
    if a.first~=b.first then return (a.first or 999)<(b.first or 999) end
    if a.label~=b.label then return a.label<b.label end
    return a.id<b.id
  end)
  local row=pick(ctx,v)
  if not row then return end
  local a,m=row.ability,row.member
  row.group="General"
  for _,tree in ipairs(D.trees(c.id)) do
    if spellTree[row.id]==tree.id then row.group=tree.id==261 and "Elemental Combat" or tree.name end
  end
  row.actionLink=row.skill and function() NS.Wiki.setTab("skills") end or abilityLink(a.id,m.id)
  v.activeSpell=row
  if not row.skill then v.simulation=NS.CompendiumSimulation.build(c.id,a.id,m.id,s,s.race) end
  if s.effectFamily~=row.id then
    s.effectFamily,s.effectTop,s.modifierTop,s.modifierMenu=row.id,1,1,nil
    s.coeffGuide,s.effectDetails=nil,nil
    local sim=v.simulation
    if sim then s.modifierTab=#sim.talents>0 and 1 or #sim.modifiers>0 and 2 or #sim.other>0 and 3 or 1 end
  end
  v.detail=preview(row.label,m)
  if row.skill then
    table.insert(v.detail.lines,1,{label="Open Skills",action=row.actionLink})
    return
  end
  local lines=v.detail.lines
  table.insert(lines,1,{label="Open spell",value=rank(m),action=abilityLink(a.id,m.id),spell=m.id})
  table.insert(lines,2,{label=m.talentGate and "Requires talent" or m.level and ("Requires level "..m.level) or "Unknown level",
    value="Preview only",tip=m.talentGate and "Select this talent to learn the spell." or "Level requirement only. Learned status unknown."})
  for _,r in ipairs(a.members) do
    if not NS.Wiki.hidden("spell",r.id) then
      entry(lines,rank(r),r.level and "Level "..r.level or r.talentGate and "Talent" or "Unknown",abilityLink(a.id,r.id),r.icon)
      lines[#lines].spell=r.id
    end
  end
end
local function skills(ctx,v,c)
  local s=ctx.state
  v.columns=columns("Skill","Type","Requires")
  v.rows=S.skills(c.id,s.race,s.level)
  v.empty="Skill requirements unavailable."
  local lines={}
  v.detail={title="Preview level "..s.level,lines=lines}
  for _,n in ipairs({-10,-1,1,10}) do
    local level=math.min(60,math.max(1,s.level+n))
    entry(lines,n>0 and "+"..n or tostring(n),"Level "..level,change(ctx,"level",level))
  end
  local races=D.racesOfClass(c.id)
  table.sort(races,NS.CompendiumClasses.raceOrder)
  for _,r in ipairs(races) do
    entry(lines,r.name..(s.race==r.id and " · Selected" or ""),nil,change(ctx,"race",r.id),
      NS.CompendiumClasses.portrait(r) or W.raceIcon(r))
  end
end
local function trainers(ctx,v,c)
  local s=ctx.state
  v.sides=NS.CompendiumShell.sides(s.side,function(side)
    s.side,s.trainerTop,s.lessonTop,s.pick=side,1,1,nil
    ctx.refresh()
  end)
  local matches=query(ctx,v,"Trainer or zone")
  v.columns=columns("Trainer","Zone","Side")
  if D.trainersMissing() then v.empty="Training information unavailable." end
  for _,id in ipairs(D.trainers(c.id)) do
    local n=D.npc(id) or {}
    local name=n.name or "Trainer "..id
    if (not s.side or s.side=="both" or s.side==n.side or n.side=="AH") and matches(name.." "..(n.zone or ""),id) then
      local r={id=id,label=name,map=n.map,zone=n.zone,side=n.side,cells={n.zone or "—",n.side or "—"},tip={name,n.zone or "Unknown zone"}}
      r.action=function()
        s.pick,s.localMap,s.lessonTop=id,true,1
        ctx.refresh()
      end
      v.rows[#v.rows+1]=r
    end
  end
  local row=pick(ctx,v)
  if not row then return end
  local lines,members={},D.trainerMembers(c.id)
  v.detail={title=row.label,lines=lines}
  entry(lines,"Open trainer",nil,{kind="creature",id=row.id})
  local lessons={}
  for _,l in ipairs(D.teaches(row.id)) do
    local member=members[l.spell]
    local name=W.spellName(l.spell) or (member and member.name) or ("Spell "..l.spell)
    local lesson={spell=l.spell,name=name,rank=member and tonumber(tostring(member.rank):match("%d+")) or 0}
    if member and member.rank and member.rank~="" then name=name.." · "..member.rank end
    local level=l.level or (member and member.level)
    local target
    if member then
      if member.skillsClass then target={kind="class",id=member.skillsClass,tab="skills",variant=ctx.variant}
      elseif member.base then target=abilityLink(member.base,l.spell) end
    end
    lesson.line={label=name,level=level,value=fee(l.fee),later=level~=nil and level>s.level,
      action=target,icon={spell=l.spell},spell=l.spell}
    lessons[#lessons+1]=lesson
  end
  -- An unknown level comes after every known one.
  table.sort(lessons,function(a,b)
    local x,y=a.line.level or 999,b.line.level or 999
    if x~=y then return x<y end
    if a.name~=b.name then return a.name<b.name end
    if a.rank~=b.rank then return a.rank<b.rank end
    return a.spell<b.spell
  end)
  for _,lesson in ipairs(lessons) do lines[#lines+1]=lesson.line end
  if #lines==1 then entry(lines,"No lessons recorded") end
end
local function talents(ctx,v,c,direct)
  local s=ctx.state
  local trees=D.trees(c.id)
  local tree=find(trees,s.tree or (direct and direct.tree)) or trees[1]
  if not tree then v.empty="Talent trees unavailable." return end
  v.columns=columns("Talent","Tier","Ranks")
  if ctx.kind~="class" then
    for _,t in ipairs(trees) do
      v.tabs[#v.tabs+1]={label=t.name or "Tree "..t.id,active=tree==t,action=change(ctx,"tree",t.id)}
    end
  end
  local matches=query(ctx,v,"Talent or ID")
  local branch=tree.id
  if s.query and s.query~="" then branch=nil end
  for _,t in ipairs(T.talents(c.id,branch,v.legacy)) do
    local name=t.name or ("Talent "..t.id)
    if matches(name,t.id) or (t.spell and tonumber(s.query)==t.spell) then
      selected(ctx,v,{id=t.id,label=name,spell=t.spell,icon=t.art or t.icon or talentArt[t.spell] or {spell=t.spell},
        tip={name,t.text or W.text(t.spell) or W.talentTip(t)},cells={t.y+1,t.max_rank or "—"},talent=t})
    end
  end
  local row=pick(ctx,v)
  if not row then return end
  local t=row.talent
  local lines={}
  v.detail={title=row.label,lines=lines,icon=row.icon}
  entry(lines,t.treeName or tree.name,"Tier "..(t.y+1))
  entry(lines,"Open talent",nil,{kind="talent",id=t.id})
  if t.text then entry(lines,t.text) end
  for i,id in ipairs(t.spells or {}) do
    local text=not t.studio and W.text(id)
    entry(lines,"Rank "..talentRank(t,i),"Spell "..id,nil,t.icon or {spell=id})
    lines[#lines].spell=talentSpell(t,id)
    if text and not text:find("$",1,true) then entry(lines,text) end
  end
  if not t.spells or #t.spells==0 then entry(lines,"Rank data unavailable") end
end

function S.build(ctx)
  local s=ctx.state
  local v={title=ctx.model.title or "Class",rows={},tabs={},empty="Record unavailable."}
  if not D.has() then v.empty="Class data unavailable." return v end
  if ctx.kind=="spell" then return spell(ctx,v) end
  local c,direct
  if ctx.kind=="talent" then
    for _,candidate in ipairs(D.classes()) do
      direct,v.legacy=T.resolve(candidate.id,ctx.id)
      if direct then c=candidate break end
    end
    if direct and not s.tree then s.tree,s.pick=direct.tree,direct.id end
  else c=D.class(tonumber(ctx.id)) end
  if not c then return v end
  local env=NS.env and NS.env() or {}
  local races=D.racesOfClass(c.id)
  local rid=tonumber(tostring(ctx.variant):match("^race:(%d+)$")) or env.raceId
  local race=find(races,s.race or rid) or races[1]
  s.race=race and race.id
  s.level=s.level or env.level or 1
  local section=ctx.tab
  if ctx.kind~="class" then section="talents" end
  if not section or section=="over" then section="spells" end
  if section=="quests" or section=="items" then
    v=NS.CompendiumModel.make(ctx)
    if v.mode then NS.CompendiumClassViews.gallery(ctx,v,canvas) end
    v.tabs={}
  else
    v.empty="No matching records."
    v.title,v.icon=c.name,{key="class:"..c.id}
    v.subtitle=(race and race.name or "Unknown race").." · Level "..s.level
  end
  -- A talent reached by a direct link has the same class and race choices
  -- as the Talents tab. Its tree tabs remain local to this history entry.
  local banner=ctx
  if ctx.kind~="class" then
    banner={kind=ctx.kind,id=c.id,state=s,tab="talents",refresh=ctx.refresh,activate=ctx.activate}
  end
  v.headerHeight=(ctx.w or 0)>=1100 and (ctx.h or 0)>=650 and 80 or 55
  v.customHeaderKey="class"
  v.customHeader=function(host,x,y,w,h) NS.CompendiumBanner.draw(host,banner,x,y,w,h,c.id) end
  if ctx.kind=="class" then
    v.legacy=s.legacyTalents
    local scan=D.byClass()
    local counts={trainers=#D.trainers(c.id),talents=#T.talents(c.id,nil,v.legacy)}
    if scan.ready then
      for _,key in ipairs({"quests","items"}) do counts[key]=#(scan[key][c.id] or {}) end
    end
    local iter=D.abilityHeaders()
    if iter then
      counts.spells=0
      for _,cid in iter do if cid==c.id then counts.spells=counts.spells+1 end end
      if c.id==7 and not NS.Wiki.hidden("spell",8737) then counts.spells=counts.spells+1 end
    end
    for _,key in ipairs({"spells","trainers","talents","skills","quests","items"}) do
      local function action()
        if section==key then return end
        s.query,s.pick,s.scroll,s.listQuery="",nil,0,nil
        NS.Wiki.setTab(key)
      end
      v.tabs[#v.tabs+1]={label=key:gsub("^%l",string.upper),count=counts[key],active=section==key,action=action}
    end
  else
    v.tabs[1]={label="Open class",action={kind="class",id=c.id,variant=s.race and "race:"..s.race}}
  end
  if section=="talents" then talents(ctx,v,c,direct)
  elseif section=="trainers" then trainers(ctx,v,c)
  elseif section=="skills" then skills(ctx,v,c)
  elseif section=="spells" then abilities(ctx,v,c) end
  if ctx.kind=="talent" or ctx.kind=="talents" then
    local name=direct and v.detail and v.detail.title
    v.pageTrail=pageTrail("classes","class",c,name,"talents",s.race)
  end
  if section=="spells" or section=="trainers" or (section=="talents" and #D.trees(c.id)>0) then
    custom(ctx,v,c,section)
  end
  return v
end
NS.Redesign.register("Spells",S.build)
