-- NS.Query (work item Q1): every filter alone and combined, every column's cell and sort key, nil handling, the
-- step-wise job against Query.run, cancel and replace, unknown keys, describe. Made-up quests only (ids 901-912 laid
-- over the logic fixture, which is narrowed to them). Run: luajit tests/lua/query_test.lua KoboldsCandle
local here = (arg and arg[0] or ""):match("^(.*)[/\\]") or "tests/lua"
local F = dofile(here .. "/fixtures_logic.lua")
local NS = F.load(F.dir and F.dir() or (arg[1] or "KoboldsCandle"), { "Rules", "Xp", "Labels", "Chains", "Model", "Query" })
local Q, R = NS.Query, NS.Rules
local check, eq = F.check, F.eq

check(type(Q) == "table" and type(Q.start) == "function", "Query loads with only KoboldsCandleNS and NS.DB")

-- ---------------------------------------------------------------- the made-up quests
local ALLY = { [1] = true, [3] = true, [4] = true, [7] = true, [9] = true }
local DB = F.extend(NS.DB, {
  [901] = { name = "Wolf Pelts", level = 12, minLevel = 10, xp = 900, text = "Bring wolf pelts to the camp.",
            objectives = { { kind = "item", id = 950, n = 8 } },
            reward = { money = 1500, items = { { 951, 1 } }, choices = { { 952, 1 }, { 953, 2 } } },
            repReward = { { 76, 250 } } },
  [902] = { name = "Ore Run", level = 18, minLevel = 15, xp = 1400, home = "m1426", starts = { npc = { 4 }, object = {}, item = {} },
            objectives = { { kind = "item", id = 954, n = 5, text = "Mine iron ore" }, { kind = "item", id = 950, n = 2 } },
            reward = { money = 0, items = {}, choices = {} }, repReward = { { 77, 100 }, { 76, -50 } },
            src = { name = "base", level = "base", minLevel = "base", home = "classic" } },
  [903] = { name = "Alliance Only", level = 14, minLevel = 12, side = "A", races = ALLY },
  [904] = { name = "Scaling Rift", level = -1, minLevel = 1, home = "m1426", starts = { npc = { 4 }, object = {}, item = {} } },
  [905] = { name = "Unknown Needs", level = 22, src = { level = "classic", name = "base" } },
  [906] = { name = "Tusks Again", level = 16, minLevel = 14, starts = { npc = {}, object = { 1 }, item = {} },
            endsIn = 1426, returns = true },
  [907] = { name = "Follow Up", level = 23, minLevel = 21, preAll = { 906 } },
  [908] = { name = "Escort Duty", level = 20, minLevel = 18, text = "Escort the scout." },
  [909] = { name = "Item Starter", level = 10, minLevel = 8, home = "d717", starts = { npc = {}, object = {}, item = { 1 } } },
  [910] = { name = "Same Name", level = 12, minLevel = 10 },
  [911] = { name = "Same Name", level = 12, minLevel = 10 },
  [912] = { name = "same name", level = 12, minLevel = 10 },
})
DB.quest(905).minLevel = nil           -- F.extend fills a default level needed; this one is not recorded
local MINE = {}
for id = 901, 912 do MINE[#MINE + 1] = id end
function DB.questIds() local o = {} for i, v in ipairs(MINE) do o[i] = v end return o end
local baseItem = DB.item
local ITEMS = {
  [950] = { name = "Wolf Pelt", class = 15, drops = { 8, 2 }, chance = { [8] = 35, [2] = 12 } },
  [951] = { name = "Camp Badge", class = 4 }, [952] = { name = "Axe Of Tests", class = 2 },
  [953] = { name = "Bread Of Tests", class = 0 },
  [954] = { name = "Iron Lump", class = 15, drops = { 9 }, chance = { [9] = 4.5 } },
}
function DB.item(id, side)
  local r = ITEMS[id]
  if not r then return baseItem(id, side) end
  return { id = id, name = r.name, class = r.class, vendors = {}, drops = r.drops or {}, objects = {}, chance = r.chance or {} }
end
function DB.faction(id) if id == 76 then return "Camp Traders" elseif id == 77 then return "River Folk" end return nil end
local baseZone = DB.zone
function DB.zone(key, side)
  local z = baseZone(key, side)
  if key == "m1426" and z then
    local c = {}
    for k, v in pairs(z) do c[k] = v end
    c.startsHere = { 901 }
    return c
  end
  return z
end
NS.Chains.reset(); NS.Model.clearCache(); NS.Model.resetHubs()

local env = F.env({ done = { [906] = true }, log = { [908] = "active" }, mark = { [910] = "ignore" }, level = 20 })

local function ids(spec, e)
  local rows = Q.run(spec, e or env)
  local out = {}
  for i, r in ipairs(rows) do out[i] = r.id end
  table.sort(out)
  return table.concat(out, ",")
end
local function f(filters, e) return ids({ filters = filters }, e) end
local function q(id) return DB.quest(id, env.side) end
local function state(id) return (R.state(q(id), env)) end

-- every row, judged by the rules themselves (the query must not judge differently)
local ALLROWS = {}
for _, id in ipairs(MINE) do ALLROWS[id] = Q.row(q(id), env) end
-- brute force: the ids whose row satisfies pred, in id order
local function brute(pred)
  local out = {}
  for _, id in ipairs(MINE) do if pred(ALLROWS[id], q(id)) then out[#out + 1] = id end end
  return table.concat(out, ",")
end

-- ---------------------------------------------------------------- the states these quests have (sanity)
eq(state(901), "open", "901 open")
eq(state(903), "never", "903 never (Alliance races)")
eq(state(906), "done", "906 done")
eq(state(907), "soon", "907 soon (level 21, prerequisite done)")
eq(state(908), "active", "908 in the log")
eq(f({}), "901,902,903,904,905,906,907,908,909,910,911,912", "no filter: every quest")

-- ---------------------------------------------------------------- every filter alone
eq(f({ zone = "m1426" }), "902,904", "zone: one key")
eq(f({ zone = { "m1426", "d717" } }), "902,904,909", "zone: several")
eq(f({ zone = { "m1426", startsHere = true } }), "901,902,904", "zone: with the quests that start there")
eq(f({ zone = {} }), f({}), "zone: an empty list is off")
eq(f({ level = { 10, 13 } }), "901,909,910,911,912", "level range (a scaling quest counts at your level: 20)")
eq(f({ level = { min = 19, max = 21 } }), "904,908", "level range: a scaling quest at level 20")
eq(f({ level = 12 }), "901,910,911,912", "level: one number")
eq(f({ level = { 13, 10 } }), f({ level = { 10, 13 } }), "level: min and max swapped")
eq(f({ level = { 10, 13 } }, F.env({ level = 12 })), "901,904,909,910,911,912", "level: scaling quest at level 12")
eq(f({ needs = { 15 } }), "902,907,908", "needs: from 15 (905 has none recorded: never matches)")
eq(f({ needs = { max = 8 } }), "904,909", "needs: up to 8")
eq(f({ xpNow = 450 }), brute(function(r) return (r.xp or -1) >= 450 end), "xpNow: brute force")
eq(f({ xpNow = 450 }), "901,902,905,906,907,908", "xpNow at least 450 at level 20 (901: 900 at half = 450)")
eq(f({ xpNow = { min = 900, level = 10 } }), "901,902", "xpNow at another level")
eq(f({ xpNow = 1 }, F.env({ level = F.NIL })), "", "xpNow: no player level, nothing is known")
eq(f({ xpFull = 900 }), "901,902", "xpFull at least 900")
eq(f({ xpFull = 500 }), brute(function(r) return (r.xpFull or -1) >= 500 end), "xpFull: brute force")
eq(f({ state = "open" }), brute(function(r) return r.state == "open" end), "state open: brute force")
eq(f({ state = { "soon", "active" } }), "907,908", "state: several")
eq(f({ state = "never" }), "903", "state never")
eq(f({ ignored = true }), "910", "ignored only")
eq(f({ ignored = false }), "901,902,903,904,905,906,907,908,909,911,912", "ignored hidden")
eq(f({ labels = "collect" }), "901,902", "labels: an objective kind")
eq(f({ labels = "elsewhere" }), "906", "labels: Ends in another zone")
eq(f({ labels = "returns" }), "906", "labels: Returns")
eq(f({ labels = { "collect", "elsewhere" } }), "901,902,906", "labels: any (default)")
eq(f({ labels = { "collect", "elsewhere", match = "all" } }), "", "labels: all")
eq(f({ labels = { "chain", "returns", match = "all" } }), "906", "labels: all, one quest has both")
eq(f({ labels = { none = { "collect" } } }), "903,904,905,906,907,908,909,910,911,912", "labels: none")
eq(f({ labels = { "talk", none = { "escort" } } }), brute(function(r)
  return r.labelKeys.talk and not r.labelKeys.escort end), "labels: any and none together")
eq(f({ labels = "escort" }), "908", "labels: Escort (an estimate, group objective)")
eq(f({ labels = "item" }), "909", "labels: Starts from an item")
eq(f({ side = "A" }), "903", "side Alliance")
eq(f({ side = "both" }), "901,902,904,905,906,907,908,909,910,911,912", "side both")
eq(f({ side = { "A", "H" } }), "903", "side: several")
eq(f({ giver = "o:1" }), "906", "giver: an object")
eq(f({ giver = "i:1" }), "909", "giver: an item")
eq(f({ giver = { "n:4", "o:1" } }), "902,904,906", "giver: several")
local hub1 = ALLROWS[901].hubKey
check(type(hub1) == "string", "901 has a hub in its own zone (" .. tostring(hub1) .. ")")
eq(f({ hub = hub1 }), brute(function(r) return r.hubKey == hub1 end), "hub: brute force")
check(f({ hub = hub1 }):find("901", 1, true) ~= nil, "hub: 901 is in its hub")
eq(f({ rewardItem = 952 }), "901", "reward item: a choice")
eq(f({ rewardItem = 951 }), "901", "reward item: fixed")
eq(f({ rewardItem = 999 }), "", "reward item: nobody gives it")
eq(f({ money = 1000 }), "901", "money at least 10s")
eq(f({ money = 0 }), "901,902", "money at least 0: a known reward of nothing counts, a reward not known does not")
eq(f({ rep = 76 }), "901,902", "rep: a faction (a loss counts)")
eq(f({ rep = { 76, min = 1 } }), "901", "rep: a faction, at least 1")
eq(f({ rep = 77 }), "902", "rep: the other faction")
eq(f({ rep = true }), "901,902", "rep: any")
eq(f({ chain = true }), "906,907", "chain: in any chain")
eq(f({ chain = false }), "901,902,903,904,905,908,909,910,911,912", "chain: in none")
local ckey = NS.Chains.of(906, "H").key
eq(f({ chain = ckey }), "906,907", "chain: by key " .. ckey)
eq(f({ unseen = true }), "905", "not yet seen in Forever")
eq(f({ unseen = false }), "901,902,903,904,906,907,908,909,910,911,912", "only values seen in Forever")
eq(f({ unseen = "all" }), "902,905", "not yet seen in Forever, any field (902: only its home is ~)")
eq(f({ unseen = { on = false, all = true } }), "901,903,904,906,907,908,909,910,911,912", "no ~ in any field")
eq(f({ text = "wolf" }), "901", "text: name")
eq(f({ text = "PELTS TO THE" }), "901", "text: objective text, any case")
eq(f({ text = "iron ore" }), "902", "text: an objective's own text")
eq(f({ text = "907" }), "907", "text: an id")
eq(f({ text = "  " }), f({}), "text: blank is off")
eq(f({ text = "no such words" }), "", "text: nothing")

-- ---------------------------------------------------------------- "quests to consider": absent, then present
check(Q.filter("consider") == nil, "consider: absent without a Consider module")
local listed = false
for _, d in ipairs(Q.filters()) do if d.key == "consider" then listed = true end end
check(not listed, "consider: not in Query.filters() without the module")
check(Q.values("consider") == nil, "consider: no values without the module")
local _, cj = Q.run({ filters = { consider = "bring" } }, env)
eq(#cj:rows(), 12, "consider without the module: left out, every quest")
check(#cj.notes == 1, "consider without the module: a note says so")
NS.Consider = { KINDS = { { key = "bring", text = "Picked up elsewhere" }, "spot" },
  forQuest = function(id) if id == 901 then return { { kind = "bring" } } elseif id == 902 then return { { kind = "spot" } } end return {} end }
check(Q.filter("consider") ~= nil, "consider: present with the module")
eq(f({ consider = "bring" }), "901", "consider: one kind")
eq(f({ consider = { "bring", "spot" } }), "901,902", "consider: two kinds")
eq(#Q.values("consider"), 2, "consider: the module's own kinds")
eq((Q.describe({ filters = { consider = "bring" } })), "To consider: Picked up elsewhere", "consider: described")
NS.Consider = { forQuest = function() error("broken") end }
eq(f({ consider = "bring" }), "", "consider: a failing module matches nothing, no error")
NS.Consider = nil

-- ---------------------------------------------------------------- combined
eq(f({ zone = "m1411", state = "open", level = { 10, 13 } }), brute(function(r)
  return r.zoneKey == "m1411" and r.state == "open" and r.level >= 10 and r.level <= 13 end), "combined: zone, state, level")
eq(f({ zone = "m1411", state = "open", level = { 10, 13 }, ignored = false }), "901,911,912", "combined: and not ignored")
eq(f({ labels = "collect", money = 1, rep = 76, text = "wolf" }), "901", "combined: four at once")
eq(f({ side = "both", chain = true, state = "done" }), "906", "combined: side, chain, state")

-- ---------------------------------------------------------------- the columns
local COLS = Q.columns()
check(#COLS >= 18, "at least 18 columns (" .. #COLS .. ")")
local seen, defaults = {}, 0
for _, c in ipairs(COLS) do
  check(type(c.key) == "string" and not seen[c.key], "column key unique: " .. tostring(c.key))
  seen[c.key] = true
  check(type(c.title) == "string" and c.title ~= "", c.key .. ": a title")
  check(c.align == "left" or c.align == "right", c.key .. ": an alignment")
  check(c.sortable == true and type(c.sort) == "function" and type(c.cell) == "function", c.key .. ": cell and sort")
  if c.default then defaults = defaults + 1 end
  for _, id in ipairs(MINE) do
    local ok1, text = pcall(c.cell, ALLROWS[id])
    check(ok1 and type(text) == "string", c.key .. " cell of " .. id .. " is text (" .. tostring(text) .. ")")
    local ok2, key = pcall(c.sort, ALLROWS[id])
    check(ok2 and (key == nil or type(key) == "number" or type(key) == "string"), c.key .. " sort key of " .. id)
    if c.tip then
      local ok3, tip = pcall(c.tip, ALLROWS[id])
      check(ok3 and (tip == nil or type(tip) == "table"), c.key .. " tip of " .. id)
    end
  end
end
for _, k in ipairs({ "name", "level", "needs", "xpNow", "xpFull", "money", "reward", "rep", "giver", "hub", "zone",
                     "type", "labels", "chain", "state", "endsIn", "opens", "chance" }) do
  check(seen[k], "the column the brief asks for: " .. k)
end
eq(table.concat(Q.defaultColumns(), ","), "name,level,needs,xpNow,money,reward,rep,giver,type,state",
  "default columns: the mockup's ten")

local function cell(key, id) return Q.column(key).cell(ALLROWS[id]) end
local function sk(key, id) return Q.column(key).sort(ALLROWS[id]) end
eq(cell("name", 901), "Wolf Pelts", "name cell")
check(cell("name", 905):find("~", 1, true) ~= nil, "name cell carries ~ for an original-game value: " .. cell("name", 905))
eq(sk("name", 901), "wolf pelts", "name sort: lower case")
eq(cell("level", 901), "12", "level cell"); eq(sk("level", 901), 12, "level sort")
eq(cell("level", 904), "scales", "level cell: scaling"); eq(sk("level", 904), -1, "level sort: scaling")
eq(cell("needs", 901), "10", "needs cell"); eq(cell("needs", 905), "?", "needs cell: not recorded")
eq(sk("needs", 905), nil, "needs sort: nil when not recorded")
eq(cell("xpNow", 901), "450", "xpNow cell: half at 8 above"); eq(sk("xpNow", 901), 450, "xpNow sort")
eq(cell("xpNow", 904), "?", "xpNow cell: scaling quest not known"); eq(sk("xpNow", 904), nil, "xpNow sort: nil")
eq(cell("xpFull", 902), "1,400", "xpFull cell"); eq(sk("xpFull", 902), 1400, "xpFull sort")
eq(cell("money", 901), "15s", "money cell"); eq(sk("money", 901), 1500, "money sort")
eq(cell("money", 902), "-", "money cell: none"); eq(sk("money", 902), 0, "money sort: none is 0")
eq(cell("money", 904), "?", "money cell: not known"); eq(sk("money", 904), nil, "money sort: not known is nil")
eq(cell("reward", 901), "1 of 2 + 1 item", "reward cell"); eq(cell("reward", 902), "-", "reward cell: none")
eq(cell("reward", 904), "?", "reward cell: not known")
eq(sk("reward", 901), "axe of tests\1bread of tests\1camp badge", "reward sort: item names, choices first")
local rtip = Q.column("reward").tip(ALLROWS[901])
eq(rtip[1] .. "|" .. rtip[3] .. "|" .. rtip[5], "Choose one:|  Bread Of Tests x2|  Camp Badge", "reward tip: the items")
eq(cell("rep", 901), "+250 Camp Traders", "rep cell"); eq(cell("rep", 902), "+100 River Folk (+1)", "rep cell: two")
eq(sk("rep", 902), 100, "rep sort: the largest"); eq(cell("rep", 903), "-", "rep cell: none")
eq(#Q.column("rep").tip(ALLROWS[902]), 2, "rep tip: every faction")
eq(cell("giver", 901), "Camp Leader", "giver cell"); eq(cell("giver", 906), "Notice Board", "giver cell: object")
eq(cell("giver", 909), "item: Strange Note", "giver cell: item")
eq(cell("hub", 901), ALLROWS[901].hub, "hub cell")
eq(cell("zone", 901), "Dusty Plains", "zone cell"); eq(cell("zone", 909), "Old Mine", "zone cell: a dungeon")
eq(cell("type", 901), "Collect", "type cell"); eq(cell("type", 908), "~Escort, Talk to", "type cell: escort is a guess")
check(cell("labels", 906):find("Ends in Snowy Peaks", 1, true) and cell("labels", 906):find("Returns", 1, true),
  "labels cell: " .. cell("labels", 906))
eq(cell("labels", 901), "-", "labels cell: none")
eq(cell("chain", 906), "1 of 2", "chain cell"); eq(cell("chain", 907), "2 of 2", "chain cell: step 2")
eq(cell("chain", 901), "-", "chain cell: none"); eq(sk("chain", 901), nil, "chain sort: nil")
check(sk("chain", 906) < sk("chain", 907), "chain sort: steps in order")
eq(cell("state", 901), "Can take", "state cell"); eq(cell("state", 907), "Soon", "state cell: soon")
eq(sk("state", 908), NS.Model.STATE_ORDER.active, "state sort: Model.STATE_ORDER")
eq(Q.column("state").tip(ALLROWS[907])[1], R.stateLine(q(907), env), "state tip: the state line")
eq(cell("endsIn", 906), "Snowy Peaks", "ends in cell"); eq(cell("endsIn", 901), "-", "ends in cell: none")
eq(cell("opens", 906), "1", "opens cell"); eq(cell("opens", 901), "-", "opens cell: none"); eq(sk("opens", 901), 0, "opens sort")
eq(cell("chance", 901), "~35%", "chance cell: the best dropper"); eq(sk("chance", 901), 35, "chance sort")
eq(cell("chance", 902), "~4.5%", "chance cell: the worst objective")
eq(cell("chance", 903), "-", "chance cell: no item to collect"); eq(sk("chance", 903), nil, "chance sort: nil")
eq(cell("side", 903), "Alliance", "side cell"); eq(cell("side", 901), "Both factions", "side cell: both")
eq(cell("id", 901), "901", "id cell")

-- ---------------------------------------------------------------- order
local function order(spec, e)
  local rows = Q.run(spec, e or env)
  local out = {}
  for i, r in ipairs(rows) do out[i] = r.id end
  return table.concat(out, ",")
end
eq(order({ sort = { key = "level" } }), "904,909,910,911,912,901,903,906,902,908,905,907",
  "level up: ties by name then id (Same Name x3 before Wolf Pelts)")
eq(order({}), order({ sort = { key = "level" } }), "no sort: level, name, id")
eq(order({ sort = { key = "level", desc = true } }), "907,905,908,902,906,903,910,911,912,901,909,904",
  "level down: ties still by name then id")
eq(order({ sort = { key = "money" } }), "902,901,904,909,910,911,912,903,906,908,905,907",
  "money up: nil values last, in level order")
eq(order({ sort = { key = "money", desc = true } }), "901,902,904,909,910,911,912,903,906,908,905,907",
  "money down: nil values still last")
eq(order({ sort = { key = "needs", desc = true } }):sub(-3), "905", "needs down: the unknown one last")
eq(order({ sort = { key = "needs" } }):sub(-3), "905", "needs up: the unknown one last")
eq(order({ sort = { key = "name" }, filters = { text = "same name" } }), "910,911,912", "name: equal names by id")
-- a total order: the same rows in any input order sort the same
local rows1 = Q.run({}, env)
local shuffled = {}
for i = #rows1, 1, -1 do shuffled[#shuffled + 1] = rows1[i] end
for _, key in ipairs({ "name", "money", "reward", "chain", "state", "chance", "rep" }) do
  local a, b = {}, {}
  for i, r in ipairs(rows1) do a[i] = r end
  for i, r in ipairs(shuffled) do b[i] = r end
  Q.sortRows(a, { key = key, desc = true }); Q.sortRows(b, { key = key, desc = true })
  local sa, sb = {}, {}
  for i = 1, #a do sa[i] = a[i].id; sb[i] = b[i].id end
  eq(table.concat(sa, ","), table.concat(sb, ","), "total order whatever the input order: " .. key)
end

-- ---------------------------------------------------------------- the job
local spec = { filters = { state = { "open", "soon", "done" } }, sort = { key = "xpFull", desc = true } }
local whole = order(spec)
local job = Q.start(spec, env)
local steps = 0
check(job:rows() == nil, "a job has no rows before it is done")
while not job:step(3) do steps = steps + 1 end
eq(table.concat(job:ids(), ","), whole, "step-wise job gives the same rows as run")
eq(steps, 4, "12 quests at 3 a step: 4 steps of judging, then one that sorts")
check(job.stats.most <= 3, "never more than the budget in one step")
eq(select(1, job:progress()), 12, "progress: all judged")
check(job:step() == true, "a finished job stays finished")
local realOf = NS.Chains.of
local jm = Q.start({}, env)
while not jm:step(4) do check(NS.Chains.of == realOf, "Chains.of is put back after every step") end
for _, r in ipairs(jm:rows()) do
  -- the row's group (the chain filter's) from the memo equals Chains.of; its numbers are the quest page's (Chains.pos)
  local c = realOf(r.id, env.side)
  eq(r.group and (r.group.key .. ":" .. r.group.index .. "/" .. r.group.count .. ":" .. r.group.name) or "none",
     c and (c.key .. ":" .. c.index .. "/" .. c.count .. ":" .. c.name) or "none", "the step's chain memo equals Chains.of: " .. r.id)
  local p = NS.Chains.pos(r.id, env)
  eq(r.chain and (r.chain.key .. ":" .. r.chain.index .. "/" .. r.chain.count) or "none",
     p and (p.key .. ":" .. p.index .. "/" .. p.count) or "none", "the row's chain is the page's (Chains.pos): " .. r.id)
  eq(r.labelText, NS.Labels.text(Q.row(q(r.id), env).labels), "labels inside a step equal labels outside: " .. r.id)
end
local before = job.stats.judged
job:sort("name")
eq(table.concat(job:ids(), ","), "907,909,902,910,911,912,904,906,905,901", "job:sort re-sorts by name")
eq(job.stats.judged, before, "job:sort judges nothing again")
-- cancel
local jc = Q.start({}, env)
jc:step(2)
jc:cancel()
local judged = jc.stats.judged
check(jc:step() == true and jc:rows() == nil, "cancelled: step answers done, no rows")
eq(jc.stats.judged, judged, "cancelled: no more work")
-- replaced
local j1 = Q.start({}, env)
j1:step(2)
local j2 = Q.start({ filters = { text = "wolf" } }, env)
check(j1:step() == true and j1.cancelled == true and j1:rows() == nil, "replaced: the old job stops")
eq(j1.stats.judged, 2, "replaced: no more work on the old job")
while not j2:step() do end
eq(table.concat(j2:ids(), ","), "901", "the new job runs")
local jk = Q.start({}, env, { keep = true })
local j3 = Q.start({}, env)
check(jk:step(1) == false, "keep = true: not replaced by a later start")
-- opts.ids: the queue is those ids, in that order (Panel.judge's list); an empty table judges nothing
local ji = Q.start({}, env, { keep = true, ids = { 912, 901 } })
eq(table.concat(ji.queue, ","), "912,901", "opts.ids: the queue is the ids given")
while not ji:step() do end
eq(ji.stats.judged, 2, "opts.ids: only those are judged")
local jn = Q.start({}, env, { keep = true, ids = {} })
check(jn:step() == true and #(jn:rows() or {}) == 0, "opts.ids = {}: nothing judged, no rows")
local jall = Q.start({}, env, { keep = true, ids = "not a table" })
check(#jall.queue > 2, "opts.ids not a table: every quest as before")
-- errors in one quest do not stop the job
local realRow = NS.Model.questRow
NS.Model.questRow = function(qq, ...) if qq.id == 912 then error("broken row") end return realRow(qq, ...) end
local rowsE, jobE = Q.run({}, env)
NS.Model.questRow = realRow
eq(#rowsE, 11, "a quest whose row fails is left out")
eq(#jobE.errors, 1, "and listed in job.errors"); eq(jobE.errors[1] and jobE.errors[1].id, 912, "the failing id")
-- job:values
local _, jv = Q.run({}, env)
local gv = jv:values("giver")
eq(gv[1].value, "n:1", "values: the commonest giver first"); eq(gv[1].text, "Camp Leader", "values: its name")
local zv = jv:values("zone")
eq(zv[1].value, "m1411", "values: zones")
eq(#jv:values("rep"), 2, "values: two factions")
eq(#jv:values("rewardItem"), 3, "values: three reward items")

-- ---------------------------------------------------------------- unknown keys, values, filters()
local _, jn = Q.run({ filters = { bogus = 1, zone = "m1426" }, sort = { key = "nope" }, columns = { "name", "zzz" } }, env)
eq(#jn:rows(), 2, "an unknown filter is ignored at run time")
eq(#jn.notes, 3, "one note per unknown key (filter, sort, column)")
eq(table.concat(jn.columns, ","), "name", "unknown columns are left out")
Q.strict = true
check(not pcall(Q.run, { filters = { bogus = 1 } }, env), "strict: an unknown filter is an error")
check(not pcall(Q.run, { sort = { key = "nope" } }, env), "strict: an unknown sort is an error")
check(not pcall(Q.run, { columns = { "zzz" } }, env), "strict: an unknown column is an error")
check(pcall(Q.run, { filters = { zone = "m1426" }, columns = { "name" } }, env), "strict: known keys run")
Q.strict = false
local KINDS = { set = true, range = true, number = true, text = true, flag = true }
for _, d in ipairs(Q.filters()) do
  check(KINDS[d.kind] and type(d.title) == "string" and type(d.value) == "string", "filter definition: " .. d.key)
end
for _, k in ipairs({ "zone", "level", "needs", "xpNow", "xpFull", "state", "labels", "side", "giver", "hub",
                     "rewardItem", "money", "rep", "chain", "unseen", "text", "ignored" }) do
  check(Q.filter(k) ~= nil, "the filter the brief asks for: " .. k)
end
eq(#Q.values("state"), 9, "values: nine states")
eq(#Q.values("side"), 3, "values: three sides")
eq(#Q.values("labels"), #Q.labels(), "values: every label")
local objective = 0
for _, l in ipairs(Q.labels()) do if l.group == "objective" then objective = objective + 1 end end
eq(objective, #NS.Labels.OBJECTIVE + 1, "labels: the objective kinds and Escort carry group objective")
check(#Q.values("zone", env) >= 8, "values: the zones")
check(Q.values("giver") == nil, "values: a searched filter has none")

-- ---------------------------------------------------------------- describe
eq((Q.describe({ filters = { zone = "m1411", level = { 10, 18 }, state = "open" } }, env)),
  "Zone: Dusty Plains \194\183 Level 10 to 18 \194\183 Can take", "describe: the brief's example")
eq((Q.describe({})), "Every quest", "describe: no filter")
local _, parts = Q.describe({ filters = { text = "wolf", money = 10000, side = { "A", "both" } } }, env)
eq(#parts, 3, "describe: one part per filter")
eq(parts[1].key, "side", "describe: in the order of Query.filters()")
eq(parts[1].text, "Side: Alliance or Both factions", "describe: side")
eq(parts[2].text, "Money at least 1g", "describe: money")
eq(parts[3].text, 'Text: "wolf"', "describe: text")
local function d1(filters) return (Q.describe({ filters = filters }, env)) end
eq(d1({ zone = { "m1411", "m1426", startsHere = true } }), "Zones: Dusty Plains or Snowy Peaks (and quests that start there)", "describe: zones")
eq(d1({ level = { min = 10 } }), "Level 10 and up", "describe: level from"); eq(d1({ needs = { max = 18 } }), "Needs level up to 18", "describe: needs")
eq(d1({ xpNow = 1000 }), "XP at least 1,000", "describe: xp now"); eq(d1({ xpFull = 2450 }), "Full XP at least 2,450", "describe: full xp")
eq(d1({ state = { "open", "soon" } }), "Can take or Soon", "describe: states")
eq(d1({ ignored = false }), "Not ignored", "describe: ignored")
eq(d1({ labels = { "elite", "dungeon", match = "all", none = { "repeatable" } } }), "Elite and Dungeon, not Repeatable", "describe: labels")
eq(d1({ giver = "n:1" }), "Giver: Camp Leader", "describe: giver")
eq(d1({ hub = hub1, zone = "m1411" }):match("Hub: (.*)$"), ALLROWS[901].hub, "describe: hub by its name in the zone")
eq(d1({ rewardItem = 952 }), "Reward: Axe Of Tests", "describe: reward item")
eq(d1({ rep = { 76, min = 100 } }), "Reputation: Camp Traders, at least 100", "describe: rep")
eq(d1({ rep = true }), "Gives reputation", "describe: any rep")
eq(d1({ chain = ckey }), "Chain group: " .. NS.Chains.of(906, "H").name, "describe: chain (a group: no step count)")
eq(d1({ chain = true }), "In a chain", "describe: in a chain")
eq(d1({ unseen = true }), "Not yet seen in Forever (~)", "describe: unseen")
eq(d1({ unseen = "all" }), "Not yet seen in Forever (~), any field", "describe: unseen, any field")
eq(d1({ bogus = 1, text = "" }), "Every quest", "describe: unknown and empty filters say nothing")

F.finish("query_test")
