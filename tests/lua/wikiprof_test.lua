-- tests/lua/wikiprof_test.lua: the Compendium's profession pages (WikiProf.lua, WikiProfData.lua, ticket M1-045,
-- notes/wiki-prof.md) through the stand-in client, the whole addon in .toc order with every Kobold DB part loaded.
--   luajit tests/lua/wikiprof_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
-- needs: kobold-db (every part built, the Compendium part too)
--
-- What it holds:
--   1. Both files are logic: no game call in either.
--   2. The page kinds are registered; the Browse tree lists the twelve professions under Professions.
--   3. A dozen professions, recipes and nodes against the HTML prototype's data (docs/work/kobolds-compendium/
--      prototype/data: recipes.js, professions.js, gather.js, nodes.js, the shots profs_0 .. profs_4), loosely (the
--      prototype's snapshot is older than Kobold DB today): counts within 15 %, names and skills exactly.
--   4. The page models: the splash, a crafting page, a gathering page, a zone picked (its list and its map: Show on
--      map), the recipes page and its "Learned from" picker, every node; the blocks in the prototype's order and words.
--   5. A part not installed: the blocks it fills say "no data yet" (the Compendium part, then the Crafts part).
--   6. Data that fills in slices: the page opens at once with loading lines, fills over several pumps, keeps its scroll
--      and pick; leaving it cancels its work (nothing late), a let-go state is never filled by an old page's work.
--   7. Memory and time: the slices' longest, the state kept, and let go after leaving.
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shown = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shown = shown + 1
    if shown <= 60 then say("FAIL: " .. tostring(what)) end
  end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
local function near(a, b, what, tol)
  tol = tol or 0.15
  return ok(type(a) == "number" and math.abs(a - b) <= math.max(1, b * tol), what .. ": got " .. tostring(a) .. ", the prototype " .. tostring(b))
end
local function finish()
  say(("wikiprof_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only ------------------------------------------------------------------------------------------------------
for _, name in ipairs({ "WikiProf.lua", "WikiProfData.lua" }) do
  local h = assert(io.open(ADDON .. "/" .. name, "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "C_TooltipInfo",
    "C_Item", "C_Spell", "GetItemInfo", "GetSpellInfo", "UnitFactionGroup", "debugprofilestop", "SetScript",
    "CastSpell", "BuyMerchantItem", "PickupItem", "DoTradeSkill", "SetMapID" }) do
    ok(not code:find(g, 1, true), name .. " makes no game call (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), name .. ": no goto, no bit")
end

-- the addon with every Kobold DB part (a part mid-rebuild: wait and retry)
local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end
client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text",
  "KoboldDB_Compendium" }
local loadedDb, why
for attempt = 1, 6 do
  loadedDb, why = client.kdb.load(true)
  if loadedDb then break end
  say("wikiprof_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
  local t = os.clock() + 10
  while os.clock() < t do end
end
if not ok(loadedDb, "Kobold DB loads with every part: " .. tostring(why)) then finish() end
client.install()
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
local Wiki, WP, Comp, PF, PD = NS.Wiki, NS.WikiPage, NS.Compendium, NS.WikiProf, NS.WikiProfData
if not ok(type(PF) == "table" and type(PD) == "table", "WikiProf and WikiProfData exist") then finish() end
local caughtLog = {}
do
  local real = NS.caught
  NS.caught = function(where, e) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(e) return real(where, e) end
end
-- the character: a level 40 with Enchanting 300 and Tailoring 300, First Aid 300 and Cooking 225, in The Barrens
local realEnv = NS.env
local ENV = { skill = { [333] = 300, [197] = 300, [129] = 300, [185] = 225 }, skillAll = true, map = 1413, side = "H" }
NS.env = function(k) if k then return realEnv(k) end return ENV end

-- 2. registered, the tree --------------------------------------------------------------------------------------------
ok(Wiki.registered("profession") and Wiki.registered("profs"), "the page kinds profession and profs are registered")
eq(Wiki.registered("profession").section, "profs", "a profession page is in Professions")
Wiki.reset()
Wiki.open("profs")
local tree = Wiki.tree()
local under = {}
for _, r in ipairs(tree.rows) do if r.depth == 1 and r.key == "profs" then under[#under + 1] = r.title end end
eq(#under, 12, "the Browse tree lists twelve professions under Professions")
eq(under[1], "Alchemy", "the tree's first profession (the prototype's order)")
eq(under[12], "Fishing", "the tree's last profession")

-- 3. the data against the prototype's ---------------------------------------------------------------------------------
PD.reset()
local t0 = os.clock()
local D, steps = PD.now()
say(("wikiprof_test: every profession read in %d slices, %.0f ms"):format(steps, (os.clock() - t0) * 1000))
ok(D.ready, "the professions' facts are read")
-- the prototype's counts (profs_0.png): recipes, trainers; gathering: sources, items
local PROTO = {
  [171] = { r = 195, t = 17 }, [164] = { r = 476, t = 10 }, [333] = { r = 260, t = 9 }, [202] = { r = 270, t = 13 },
  [165] = { r = 568, t = 22 }, [197] = { r = 458, t = 13 }, [185] = { r = 132, t = 18 }, [129] = { r = 31, t = 13 },
  [182] = { r = 3, t = 9, s = 35, i = 30 }, [186] = { r = 17, t = 7, s = 38, i = 41 }, [356] = { r = 3, t = 14, s = 28, i = 52 },
  [393] = { r = 3, t = 12, i = 25 },
}
for id, want in pairs(PROTO) do
  local of = D.of[id]
  near(#of.recipes, want.r, PD.name(id) .. ": recipes")
  near(#of.trainers, want.t, PD.name(id) .. ": trainers", 0.25)
  if want.s then near(#of.sources, want.s, PD.name(id) .. ": sources") end
  if want.i then
    local x = PF.derived(D, id)
    near(#x.items, want.i, PD.name(id) .. ": items gathered", 0.8)
  end
end
-- Skinning: the prototype counted EG Link's skinning lines only (269 creatures); the part's dropsBy.s holds every source
ok(#D.of[393].sources >= 269, "Skinning: at least the prototype's 269 creatures (" .. #D.of[393].sources .. ")")
-- Enchanting (profs_1.png): 52 by trainers, 193 by recipe items, 81 items made; the first band
local xe = PF.derived(D, 333)
near(xe.byT, 52, "Enchanting: taught by trainers")
near(xe.byI, 193, "Enchanting: learned from a recipe item")
-- the prototype's 81 counted products the game client has no record of (Season of Discovery's leftovers, review
-- 2026-12-13): 60 had a record. Which of the rest stay is the data part's decision (crafts seen in WoW Forever are
-- kept: re-pinned 2026-12-13 by rule, between the two)
ok(xe.made >= 57 and xe.made <= 85, "Enchanting: items made, between the client-known 60 and the prototype's 81 (" .. xe.made .. ")")
do
  -- (re-pinned 2026-12-13: which crafts stay is the data part's decision when it answers, PD.partDecides; some of
  -- these are crafts the owner's character knows, which the database's next round keeps. By rule, not by name.)
  local K = _G.KoboldDB
  local itemsT = K.raw.items and K.raw.items.item
  local listed, shipped, bad = {}, 0, {}
  local riHidden = {}   -- spell -> true when every recipe item teaching it is hidden
  for item, s in pairs(K.raw.crafts.recipeItem or {}) do
    local sp = tonumber(tostring(s):match("^%[(%d+),"))
    if sp then riHidden[sp] = (riHidden[sp] ~= false) and Wiki.hidden("item", item) or false end
  end
  for _, p in ipairs(PD.PROFS) do
    for _, r in ipairs(D.of[p.id].recipes) do listed[r.spell] = r end
  end
  for spell, s in pairs(K.raw.crafts.recipe) do
    local sl = tonumber(s:match("^%[(%d+),"))
    if sl and PD.prof(sl) then
      local v = K.decode(s)
      local out = Wiki.hidden("spell", spell) or (v[3] and Wiki.hidden("item", v[3]))
      local noRecord = v[3] and itemsT and itemsT[v[3]] == nil
      for _, m in ipairs(type(v[14]) == "table" and v[14] or {}) do
        out = out or Wiki.hidden("item", m[1])
        noRecord = noRecord or (itemsT and itemsT[m[1]] == nil)
      end
      if not PD.partDecides() then out = out or noRecord end
      if not out then shipped = shipped + 1 end
      -- (one learned only from left-out recipe items may be left out by the page's other rule)
      local riOut = riHidden[spell] == true
      if ((out and listed[spell]) or (not out and not listed[spell] and not riOut)) and #bad < 5 then
        bad[#bad + 1] = tostring(spell)
      end
    end
  end
  ok(PD.partDecides(), "the shipped parts are of one build: the Compendium part decides which crafts stay")
  -- crafts the owner's character knows (seen by Kobold's Shiny in his profession windows): listed whenever the
  -- Crafts part ships them, whatever the client's record of their items
  local SEEN = { [12720] = "Goblin \"Boom\" Box", [1213593] = "Speedstone", [25659] = "Dirge's Chops",
    [22795] = "Core Marksman Rifle" }
  local missing = {}
  for spell, nm in pairs(SEEN) do
    if K.raw.crafts.recipe[spell] and not listed[spell] then missing[#missing + 1] = nm end
  end
  eq(table.concat(missing, ", "), "", "the crafts the owner's character knows are listed when shipped")
  eq(table.concat(bad, ", "), "", "every recipe the Crafts part ships and the part does not hide is listed, and only those ("
    .. shipped .. ")")
  local mmp
  for _, r in ipairs(D.of[171].recipes) do if r.spell == 17580 then mmp = r end end
  local got = {}
  for _, m in ipairs(mmp and mmp.mats or {}) do got[#got + 1] = m.count .. "x" .. m.item end
  eq(table.concat(got, " "), "1x8925 2x13463 1x13467", "Major Mana Potion: 1 Crystal Vial, 2 Dreamfoil, 1 Icecap")
end
eq(xe.bands[1].lo, 0, "Enchanting: the first band starts at 0")
near(xe.bands[1].n, 7, "Enchanting 0 to 74: recipes")
eq(xe.bands[1].first[1], "Runed Copper Rod", "Enchanting 0 to 74: the first recipe")
-- recipes (profs_3.png): learn / yellow / grey and where learned
local function recipe(id, name)
  for _, r in ipairs(D.of[id].recipes) do if r.name == name then return r end end
end
local REC = {
  { 333, "Runed Copper Rod", 1, 5, 10, "client" }, { 333, "Enchanted Lute", 20, 20, 20, "trainer" },
  { 333, "Minor Wizard Oil", 5, 30, 65, "item" }, { 333, "Enchant Chest - Minor Intellect", 20, 80, 120 },
  { 333, "Lesser Magic Wand", 10, 75, 115, "trainer" },
}
for _, w in ipairs(REC) do
  local r = recipe(w[1], w[2])
  if ok(r ~= nil, w[2] .. " is listed") then
    eq(r.learnAt, w[3], w[2] .. ": learn at")
    eq(r.yellow, w[4], w[2] .. ": yellow")
    eq(r.grey, w[5], w[2] .. ": grey")
    if w[6] then eq(r.learnFrom, w[6], w[2] .. ": learned from") end
  end
end
local lute = recipe(333, "Enchanted Lute")
if lute then near(lute.trainers, 9, "Enchanted Lute: taught by 9 trainers") end
local oil = recipe(333, "Minor Wizard Oil")
if oil then
  local txt = PF.learnText(oil)
  ok(txt:find("Formula: Minor Wizard Oil", 1, true) and txt:find("sold by", 1, true), "Minor Wizard Oil: learned from its formula, sold by a vendor (" .. txt .. ")")
end
-- the nodes (profs_4.png, nodes.js): the skill, marked "~" (the original game's), and where they stand
local function node(id, name)
  for _, s in ipairs(D.of[id].sources) do if s.name == name and #s.zones > 0 then return s end end
end
local NODES = { { 182, "Peacebloom", 1 }, { 182, "Briarthorn", 70 }, { 182, "Goldthorn", 170 }, { 182, "Arthas' Tears", 220 },
  { 182, "Silverleaf", 1 }, { 186, "Small Thorium Vein", 245 }, { 186, "Copper Vein", 1 } }
for _, w in ipairs(NODES) do
  local s = node(w[1], w[2])
  if ok(s ~= nil, w[2] .. " is a node with places") then
    eq(s.skill, w[3], w[2] .. ": skill")
    eq(s.skillMark, "~", w[2] .. ": the skill is the original game's (~)")
    ok(s.points > 0 and s.zones[1].count > 0, w[2] .. ": counted places by zone")
  end
end
local silver = node(182, "Silverleaf")
if silver then near(silver.points, 851, "Silverleaf: places", 0.3) end
-- no left-out thing anywhere: every recipe, material, trainer, node item, zone
local leak = 0
for _, p in ipairs(PD.PROFS) do
  local of = D.of[p.id]
  for _, r in ipairs(of.recipes) do
    if Wiki.hidden("spell", r.spell) or (r.item and Wiki.hidden("item", r.item)) then leak = leak + 1 end
    for _, m in ipairs(r.mats) do if Wiki.hidden("item", m.item) then leak = leak + 1 end end
  end
  for _, t in ipairs(of.trainers) do if Wiki.hidden("creature", t.npc) then leak = leak + 1 end end
  for _, s in ipairs(of.sources or {}) do
    for _, d in ipairs(s.items) do if Wiki.hidden("item", d.item) then leak = leak + 1 end end
    for _, z in ipairs(s.zones) do if PD.zoneName(z.map) and Wiki.hidden("place", "m" .. z.map) then leak = leak + 1 end end
  end
end
eq(leak, 0, "nothing the Compendium leaves out is listed")

-- 4. the page models -------------------------------------------------------------------------------------------------
local function titles(m)
  local out = {}
  for _, s in ipairs(m.sections) do out[#out + 1] = s.title or (s.kind == "map" and "(map)") or "-" end
  return table.concat(out, " | ")
end
local function sec(m, title) for _, s in ipairs(m.sections) do if s.title == title then return s end end end
local function cell(col, row)
  if type(col.text) == "function" then return col.text(row) end
  if type(col.value) == "function" then return col.value(row) end
  return row[col.key]
end
local function col(s, key) for _, c in ipairs(s.columns or {}) do if c.key == key then return c end end end
local function info(m, label)
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
    for _, r in ipairs(g.rows) do if r.label == label then return r end end
  end
end
local function fact(m, label)
  for _, l in ipairs(m.facts or {}) do for _, f in ipairs(l) do if f.label == label then return f end end end
end
local function model(kind, id, variant, picks)
  return Wiki.normalise(Wiki.registered(kind).build(id, variant, { picks = picks or {} }))
end
-- the splash (profs_0.png)
local ms = model("profs")
eq(ms.title, "Professions", "the splash's title")
eq(ms.sub, "9 primary professions, 3 secondary", "the splash's sub line")
ok(ms.lead:find("^The professions in the database, with [%d,]+ recipes and what the gathering professions pick, mine, skin and fish%.$"), "the splash's lead (" .. ms.lead .. ")")
eq(titles(ms), "Your professions | All professions", "the splash's blocks")
local yours = sec(ms, "Your professions")
eq(#yours.rows, 5, "Your professions: the two learned primaries and the three secondaries")
eq(yours.rows[1].name, "Enchanting", "Your professions: Enchanting first")
eq(cell(col(yours, "skill"), yours.rows[1]), "skill 300", "Enchanting: skill 300")
eq(cell(col(yours, "skill"), yours.rows[5]), "not learned", "Fishing: not learned")
local doors = sec(ms, "All professions")
eq(#doors.groups, 3, "All professions: Crafting, Gathering, Secondary")
eq(doors.groups[1].title .. "/" .. doors.groups[2].title .. "/" .. doors.groups[3].title, "Crafting/Gathering/Secondary", "the groups' heads")
eq(#doors.groups[1].rows .. "/" .. #doors.groups[2].rows .. "/" .. #doors.groups[3].rows, "6/3/3", "six crafting, three gathering, three secondary")
ok(doors.groups[2].rows[1].line1:find("nodes in the data", 1, true), "Herbalism's door: nodes in the data (" .. doors.groups[2].rows[1].line1 .. ")")
eq(doors.groups[1].rows[3].mine, "learned \194\183 300", "Enchanting's door: learned 300")
eq(doors.note, PF.COUNTS_NOTE, "the counts note")
eq(doors.link(doors.groups[1].rows[1]).kind, "profession", "a door opens its profession")
-- with no skill read from the game: Your professions says no data yet
ENV.skill = nil
eq(#sec(model("profs"), "Your professions").rows, 0, "no skill read: Your professions is empty (no data yet)")
ENV.skill = { [333] = 300, [197] = 300, [129] = 300, [185] = 225 }
-- a crafting profession (profs_1.png)
local me = model("profession", 333)
eq(me.title, "Enchanting", "Enchanting's title")
eq(me.tag, "Profession", "its tag")
ok(me.sub:find("^primary \194\183 crafting \194\183 [%d,]+ recipes$"), "its sub line (" .. me.sub .. ")")
ok(me.lead:find("Enchanting is a primary crafting profession. The database holds", 1, true), "its lead")
eq(titles(me), "Recipes, by skill | Materials | Trainers", "a crafting page's blocks")
eq(fact(me, "Type").value, "primary, crafting", "its Type fact")
ok(fact(me, "Items made") and fact(me, "Trainers"), "its fact line: Items made, Trainers")
local bands = sec(me, "Recipes, by skill")
eq(cell(col(bands, "at"), bands.rows[1]), "0 to 74", "the first band's words")
eq(bands.link(bands.rows[1]).variant, "recipes", "a band opens the recipes page")
local mats = sec(me, "Materials")
eq(#mats.rows, 10, "Materials: the ten most used")
ok(mats.note:find("^The 10 of %d+ materials"), "Materials: its note")
local trs = sec(me, "Trainers")
ok(#trs.rows >= 5, "Trainers listed (" .. #trs.rows .. ")")
eq(trs.link(trs.rows[1]).kind, "creature", "a trainer links to its creature page")
ok(trs.picker and trs.picker.label == "Zone" and #trs.picker.options == 2, "the zone tool: All zones, My zone")
eq(info(me, "Skill line").value, "333", "the info box: skill line")
eq(info(me, "Recipes").link.variant, "recipes", "the info box's Recipes opens the recipes page")
-- a gathering profession (profs_2.png)
local mh = model("profession", 182)
eq(mh.title, "Herbalism", "Herbalism's title")
ok(mh.sub:find("^primary \194\183 gathering \194\183 %d+ nodes$"), "its sub line (" .. mh.sub .. ")")
ok(mh.lead:find("^Herbalism is a primary gathering profession%. The database holds what %d+ nodes give, %d+ items in all, and 3 recipes%.$"), "its lead (" .. mh.lead .. ")")
eq(titles(mh), "What it gathers | By zone | Trainers", "a gathering page's blocks")
local wg = sec(mh, "What it gathers")
eq(cell(col(wg, "name"), wg.rows[1]), "Root Sample", "What it gathers: Root Sample first (the prototype's)")
ok(wg.note:find("^The 12 of %d+ items that the most nodes give%.$"), "What it gathers: its note")
local bz = sec(mh, "By zone")
eq(#bz.rows, 12, "By zone: the twelve zones with the most nodes")
eq(bz.link(bz.rows[1], "zone").kind, "place", "a zone's name opens its place page")
local zv = bz.link(bz.rows[1])
ok(zv.kind == "profession" and zv.variant:find("^@%d+$"), "a zone's row opens the profession in that zone")
ok(info(mh, "Skill to gather").value:find("^~ 1 to %d+$"), "Skill to gather: the original game's range (" .. tostring(info(mh, "Skill to gather").value) .. ")")
eq(info(mh, "Nodes").link.variant, "nodes", "the info box's Nodes opens every node")
-- a zone picked: its nodes and its map (Show on map)
local mz = model("profession", 182, "@1413")
eq(titles(mz), "What it gathers | Herbalism in The Barrens | (map) | Trainers", "a zone picked: its list and its map")
local hz = sec(mz, "Herbalism in The Barrens")
ok(#hz.rows >= 5, "Herbalism in The Barrens: nodes (" .. #hz.rows .. ")")
eq(hz.picker.selected, "mine", "the zone tool says My zone (the character stands in The Barrens)")
local mapSec
for _, s in ipairs(mz.sections) do if s.kind == "map" then mapSec = s end end
eq(mapSec and mapSec.map.map, 1413, "the map block shows The Barrens (its click: Show on map)")
local tz = sec(mz, "Trainers")
for _, r in ipairs(tz.rows) do
  local inZone = false
  for _, m in ipairs(r.maps or {}) do if m == 1413 then inZone = true end end
  ok(inZone, "a trainer listed in The Barrens stands there (" .. tostring(r.name) .. ")")
end
-- the zone tool's pick opens the variant
Wiki.reset()
Wiki.open("profession", 182)
sec(Wiki.model(), "By zone").picker.onPick("mine")
eq(Wiki.current().variant, "@1413", "My zone opens the page with The Barrens picked")
Wiki.model().sections[2].picker.onPick("all")
eq(Wiki.current().variant, nil, "All zones opens the page again")
-- the recipes page (profs_3.png)
local mr = model("profession", 333, "recipes")
eq(mr.title, "Enchanting recipes", "the recipes page's title")
eq(mr.tag, "Recipes", "its tag")
ok(mr.sub:find("^[%d,]+ recipes in the database, by the skill they turn yellow$"), "its sub line")
local rl = mr.sections[1]
eq(rl.limit, 50, "fifty a page, then show all")
eq(rl.picker.label, "Learned from", "the Learned from picker")
local keys = {}
for _, c in ipairs(rl.columns) do keys[#keys + 1] = c.title end
eq(table.concat(keys, ","), "Recipe,Learn,Yellow,Grey,Makes,Materials,Learned from", "the recipes table's columns")
eq(cell(col(rl, "name"), rl.rows[1]), "Runed Copper Rod", "sorted by yellow: Runed Copper Rod first")
eq(cell(col(rl, "mats"), rl.rows[1]), "1 Copper Rod, 1 Mote of Magic", "its materials")
local enchRow
for _, r in ipairs(rl.rows) do if r.name == "Enchant Bracer - Inferior Stamina" then enchRow = r end end
ok(enchRow and cell(col(rl, "makes"), enchRow) ~= nil, "an enchant makes no item: the enchantment's name (" .. tostring(enchRow and cell(col(rl, "makes"), enchRow)) .. ")")
local mt = model("profession", 333, "recipes", { from = "trainer" })
for _, r in ipairs(mt.sections[1].rows) do ok(r.trainers > 0, "Trainer: only recipes a trainer teaches") break end
near(#mt.sections[1].rows, 52, "Trainer: the recipes trainers teach")
local mn = model("profession", 333, "recipes", { from = "none" })
for _, r in ipairs(mn.sections[1].rows) do ok(r.trainers == 0 and not r.ri, "Not known: neither trainer nor recipe item") break end
-- every node (profs_4.png)
local mv = model("profession", 182, "nodes")
eq(mv.title, "Every node", "every node's title")
eq(mv.tag, "Herbalism", "its tag is the profession")
keys = {}
for _, c in ipairs(mv.sections[1].columns) do keys[#keys + 1] = c.title end
eq(table.concat(keys, ","), "Node,Skill,Found in,Gives,Places", "every node's columns")
eq(cell(col(mv.sections[1], "name"), mv.sections[1].rows[1]), "Arthas' Tears", "named first, by name")
eq(cell(col(mv.sections[1], "skill"), mv.sections[1].rows[1]), "~ 220", "Arthas' Tears: ~ 220")
local last = mv.sections[1].rows[#mv.sections[1].rows]
ok(last.name == nil, "the unnamed nodes last")
local mk = model("profession", 393, "nodes")
keys = {}
for _, c in ipairs(mk.sections[1].columns) do keys[#keys + 1] = c.title end
eq(table.concat(keys, ","), "Creature,Level,Found in,Gives", "Skinning: every creature's columns")
eq(mk.sections[1].link(mk.sections[1].rows[1]).kind, "creature", "a skinned creature opens its page")
local gv = cell(col(mk.sections[1], "gives"), mk.sections[1].rows[1])
ok(gv and gv:find("%%"), "Skinning: what a creature gives, with its chance (" .. tostring(gv) .. ")")
local mf = model("profession", 356, "nodes")
eq(mf.title, "Every water", "Fishing: every water")
-- CMaNGOS' fishing keys are area ids: 300 is Misty Reed Strand, never map 300 (Razorfen Downs)
for _, s in ipairs(D.of[356].sources) do
  if s.src == 300 or s.src == 301 then
    ok(s.name == nil and #s.zones == 0, "fishing area " .. s.src .. " is not named as a map (" .. tostring(s.name) .. ")")
  end
end
-- a fishing water's name: the part's area(id) (fourth round), not "area <id>"; the id only without the call
do
  local Cp = KoboldDB.part("Compendium")
  local nameCol = PF.WATER_COLUMNS[1]
  local named, total, wrong = 0, 0, 0
  for _, s in ipairs(D.of[356].sources) do
    if s.kind == "water" and not s.name then
      total = total + 1
      local a = Cp.area(s.src)
      local shown = nameCol.value(s)
      if a and a.name then
        named = named + 1
        if shown ~= a.name then wrong = wrong + 1 end
      elseif shown ~= "area " .. s.src then wrong = wrong + 1 end
    end
  end
  ok(total > 0 and named * 10 >= total * 9 and wrong == 0,
    "fishing waters named from the part's areas (" .. named .. " of " .. total .. ", " .. wrong .. " wrong)")
  local w300
  for _, s in ipairs(D.of[356].sources) do if s.kind == "water" and s.src == 300 then w300 = s end end
  if ok(w300 ~= nil, "area 300 is a fishing water") then
    eq(nameCol.value(w300), Cp.area(300).name, "area 300 named " .. tostring(Cp.area(300) and Cp.area(300).name))
    local realArea = rawget(Cp, "area")
    rawset(Cp, "area", nil)
    eq(nameCol.value(w300), "area 300", "without the area call: its id")
    rawset(Cp, "area", function() error("broken") end)
    eq(nameCol.value(w300), "area 300", "a failing area call: its id, no error")
    rawset(Cp, "area", realArea)
  end
end
local mnz = model("profession", 182, "nodes@1413")
eq(mnz.sections[2] and mnz.sections[2].kind, "map", "every node in a zone: the zone's map")
-- a crafting profession has no nodes; an unknown id
eq(model("profession", 333, "nodes").lead, "Enchanting gathers nothing in the database.", "a crafting profession gathers nothing")
eq(model("profession", 99999).title, "Not in the database", "an unknown profession")

-- 5. a part not installed --------------------------------------------------------------------------------------------
do
  local K = _G.KoboldDB
  local keepC = K.raw.compendium
  K.raw.compendium = nil
  PD.reset()
  PD.now()
  local m = model("profession", 182)
  local wgx = sec(m, "What it gathers")
  ok(#wgx.rows == 0 and wgx.empty == nil, "without the Compendium part: What it gathers, no data yet")
  eq(fact(m, "Nodes").value, nil, "without the part: Nodes, no data yet")
  local mc = model("profession", 333)
  ok(#sec(mc, "Trainers").rows > 0, "without the Compendium part a crafting page is whole")
  K.raw.compendium = keepC
  local keepK = K.raw.crafts
  K.raw.crafts = nil
  PD.reset()
  PD.now()
  local mx = model("profession", 333)
  local bx = sec(mx, "Recipes, by skill")
  ok(#bx.rows == 0 and bx.empty == nil and not bx.loading, "without the Crafts part: Recipes, by skill, no data yet")
  eq(fact(mx, "Recipes").value, nil, "without the Crafts part: Recipes, no data yet")
  local rx = model("profession", 333, "recipes")
  ok(#rx.sections[1].rows == 0 and rx.sections[1].empty == nil, "without the Crafts part: the recipes page says no data yet")
  K.raw.crafts = keepK
  PD.reset()
end

-- 6. in the window, data in slices ----------------------------------------------------------------------------------
local function page() return Comp.built and Comp.built.page end
local function pumpAll(max)
  local n = 0
  for i = 1, max or 4000 do
    if not Wiki.work() then return n end
    WP.pump(page(), 0.3)
    n = n + 1
  end
  return n
end
PD.reset()
Wiki.reset()
ok(Comp.open("profession", 333), "a profession page opens in the window")
eq(Comp.view.page.title, "Enchanting", "it opens at once with its name")
ok((Comp.view.page.loading or 0) > 0, "its blocks show the quiet loading line (" .. tostring(Comp.view.page.loading) .. ")")
ok(Wiki.work() ~= nil, "the page has work waiting")
local Dw = PD.data()
WP.pump(page(), 0.01)
ok(not Dw.ready and Dw.progress > 0, "one pump: part of the facts (" .. tostring(Dw.ready) .. " " .. tostring(Dw.progress) .. ")")
local p = page()
p:ScrollTo(60)
local before = p.scroll
local n = pumpAll()
ok(Dw.ready, "the facts are read after " .. n .. " pumps")
ok(n >= 2, "the page fills over several pumps (" .. n .. ")")
eq(Wiki.work(), nil, "no work left")
eq(page().scroll, before, "the page's scroll is kept over the refreshes")
eq(Comp.view.page.loading, 0, "no loading line once read")
eq(Comp.view.page.title, "Enchanting", "still the same page")
-- the recipes page's pick is kept over a refresh
Comp.open("profession", 333, "recipes")
Wiki.pick("from", "item")
Wiki.refresh()
eq(Wiki.picks().from, "item", "the Learned from pick is kept over a refresh")
local rows = Wiki.model().sections[1].rows
ok(#rows > 0 and rows[1].ri ~= nil, "the recipes shown are learned from a recipe item")
-- leaving the page cancels its work; nothing late reaches another page
PD.reset()
Wiki.reset()
Comp.open("profession", 182)
local D1 = PD.data()
WP.pump(page(), 0.01)
local prog = D1.progress
Comp.open("creature", 3715)
local w = Wiki.work()
ok(w == nil or w.facts ~= D1, "the work now is not the profession page's")
pumpAll()
eq(D1.progress, prog, "the profession facts were not filled further after leaving")
eq(Comp.view.page.title, "Wrathtail Sea Witch", "the creature page is shown")
-- back to Herbalism: the same facts go on from where they were
Wiki.back()
ok(Wiki.work() ~= nil, "back on Herbalism: its work again")
pumpAll()
ok(D1.ready, "and the facts finish")
eq(Comp.view.page.title, "Herbalism", "Herbalism is shown")
-- stale: an old page's work never fills a let-go state
local oldWork = PF.workOf(D1)
PD.reset()
eq(oldWork.step(), false, "a let-go state is never stepped by an old page's work")
ok(PD.data() ~= D1, "a new state is read when asked again")
-- the facts are let go after leaving the professions pages
Comp.open("profession", 182)
pumpAll()
local Dk = PD.data()
Comp.open("creature", 3715)
PF.left(true)
ok(PD.data() ~= Dk, "leaving the professions pages lets their facts go")
-- the map block in the window: WikiPage's map slot (its click is Show on map, WikiMap.show)
Comp.open("profession", 182, "@1413")
pumpAll()
local maps = page().view.maps or {}
ok(#maps == 1 and maps[1].zone == "The Barrens", "the zone's map is drawn (" .. tostring(maps[1] and maps[1].zone) .. ")")

-- 7. memory and time -------------------------------------------------------------------------------------------------
PD.reset()
jit.flush()
collectgarbage() collectgarbage()
local m0 = collectgarbage("count")
-- the slices COUNTED (a wall clock check failed at random on a loaded machine): a walked phase reads PD.SLICE[its kind]
-- entries a slice, so it takes at least ceil(entries / slice) slices; the trainers' phase at most PD.SLICE.npc a
-- slice; the wall clock is printed only
local worst, slices = 0, 0
local perPhase, trainersMost = {}, 0
local c0 = os.clock()
while true do
  local d = PD.data()
  local ph, pos0 = d.phase, d.pos
  local a = os.clock()
  local busy = PD.step()
  worst = math.max(worst, os.clock() - a)
  perPhase[ph] = (perPhase[ph] or 0) + 1
  if ph == 4 and d.phase == 4 then trainersMost = math.max(trainersMost, d.pos - pos0) end
  slices = slices + 1
  if not busy then break end
end
local total = os.clock() - c0
do
  local raw = KoboldDB.raw
  local function size(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
  local WALKED = {
    { 1, raw.crafts and raw.crafts.recipe, PD.SLICE.recipes, "recipes" },
    { 2, raw.crafts and raw.crafts.recipeItem, PD.SLICE.scan, "recipe items" },
    { 3, raw.crafts and raw.crafts.teaches, PD.SLICE.teach, "lessons" },
    { 5, raw.compendium and raw.compendium.node, PD.SLICE.source, "nodes" },
    { 6, raw.compendium and raw.compendium.nodesIn, PD.SLICE.source, "nodes' maps" },
    { 7, raw.compendium and raw.compendium.dropsBy and raw.compendium.dropsBy.s, PD.SLICE.source, "skinning" },
    { 8, raw.compendium and raw.compendium.dropsBy and raw.compendium.dropsBy.f, PD.SLICE.source, "fishing" },
  }
  local short = {}
  for _, w in ipairs(WALKED) do
    local need = math.ceil(size(w[2]) / w[3])
    if (perPhase[w[1]] or 0) < need then short[#short + 1] = w[4] .. " " .. (perPhase[w[1]] or 0) .. " < " .. need end
  end
  ok(#short == 0 and (perPhase[1] or 0) > 3, "each walked phase takes a slice a PD.SLICE of its entries, never more read in"
    .. " one (counted: " .. (#short > 0 and table.concat(short, "; ") or "every phase") .. ")")
  ok((perPhase[4] or 0) >= 2 and trainersMost <= PD.SLICE.npc, "the trainers are read PD.SLICE.npc a slice (the most "
    .. trainersMost .. ", " .. tostring(perPhase[4]) .. " slices; counted)")
end
for _, p in ipairs(PD.PROFS) do model("profession", p.id) end
model("profs")
collectgarbage() collectgarbage()
local kept = (collectgarbage("count") - m0) / 1024
say(("wikiprof_test: %d slices, %.0f ms in all, the longest %.1f ms (wall clock, information only); %.1f MB kept while shown")
  :format(slices, total * 1000, worst * 1000, kept))
ok(kept < 8, "the state kept stays under 8 MB (" .. string.format("%.1f", kept) .. ")")
PD.reset()
jit.flush()
collectgarbage() collectgarbage()
local after = (collectgarbage("count") - m0) / 1024
say(("wikiprof_test: %.1f MB after letting go"):format(after))
ok(after < 1.5, "let go: back near the start (" .. string.format("%.1f", after) .. " MB)")

-- 8. fix round (review of M1-045): the node marks' data, the head links, the map panel's bosses -----------------------
-- (slice S10, 2026-12-13: the Herbs and Ore dots and their chips came off the game's map; their new home is our own
-- map, slice S13. What stays here is the data a map layer is made from, and the page's map carrying the layer's key.)
local WMap = NS.WikiMap
ok(WMap.addLayer == nil and WMap.setLayer == nil and WMap.layerOn == nil and PF.addLayers == nil,
  "no layer of dots on the game's map any more (WikiMap.addLayer, setLayer, layerOn, PF.addLayers are gone)")
eq(PF.layerOf(PD.prof(182)), "prof:182", "Herbalism's node layer key")
eq(PF.layerOf(PD.prof(393)), nil, "Skinning has no node layer (creatures, not nodes)")
-- the note under a gathering profession's zone map promises nothing that is not there
do
  local hn, mn0 = PF.mapNote(PD.prof(182)), PF.mapNote(PD.prof(186))
  ok(type(hn) == "string" and hn:find("Candle's map", 1, true) and not hn:find("game's map", 1, true)
    and not hn:find("chip", 1, true) and hn:find("not drawn on it yet", 1, true),
    "Herbalism's map note names Candle's map and says the nodes are not drawn on it yet (" .. tostring(hn) .. ")")
  ok(type(mn0) == "string" and mn0:find("ore nodes", 1, true) ~= nil, "Mining's names the ore nodes (" .. tostring(mn0) .. ")")
  eq(PF.mapNote(PD.prof(171)), nil, "a crafting profession has no map note")
  -- with the new layout on and its picked layer built, the note promises the dots (S13); off again, it does not
  local keepHub, keepPicks = NS.Hub, NS.HubPicks
  NS.Hub, NS.HubPicks = { on = function() return true end }, { showLayer = function() end }
  local hd = PF.mapNote(PD.prof(182))
  ok(type(hd) == "string" and hd:find("every herb node listed here as dots (at most 300", 1, true) ~= nil
    and not hd:find("not drawn", 1, true), "hub on: the note promises the dots (" .. tostring(hd) .. ")")
  NS.Hub = { on = function() return false end }
  ok(tostring(PF.mapNote(PD.prof(182))):find("not drawn on it yet", 1, true) ~= nil, "hub off: no dots promised")
  NS.Hub, NS.HubPicks = { on = function() return true end }, nil
  ok(tostring(PF.mapNote(PD.prof(182))):find("not drawn on it yet", 1, true) ~= nil, "no picked layer: no dots promised")
  NS.Hub, NS.HubPicks = keepHub, keepPicks
end
-- the nodes of a zone, read for that map only
PD.reset()
local tN = os.clock()
local herbs = PD.nodePoints(182, 1413)
local nodeMs = (os.clock() - tN) * 1000
ok(type(herbs) == "table" and #herbs > 3, "the Barrens' herb nodes are read (" .. tostring(herbs and #herbs) .. ")")
local names, pts, allIn = {}, 0, true
for _, n in ipairs(herbs or {}) do
  names[n.name or "?"] = n
  pts = pts + #n.points
  for _, p in ipairs(n.points) do if not (p[1] >= 0 and p[1] <= 100 and p[2] >= 0 and p[2] <= 100) then allIn = false end end
end
ok(names.Peacebloom and names.Silverleaf and names.Earthroot, "Peacebloom, Silverleaf and Earthroot grow in the Barrens")
ok(names.Peacebloom and #names.Peacebloom.points > 10 and names.Peacebloom.skill == 1 and names.Peacebloom.skillMark == "~",
  "Peacebloom: its places in the Barrens and its skill ~ 1")
ok(allIn and pts > 50, "every point inside the map (" .. pts .. " points)")
local ores = PD.nodePoints(186, 1413)
local oreOnly = true
for _, n in ipairs(ores or {}) do if names[n.name or "?"] then oreOnly = false end end
ok(#(ores or {}) > 0 and oreOnly, "Mining's nodes on the same map are its own (" .. #(ores or {}) .. ")")
eq(#PD.nodePoints(171, 1413), 0, "a crafting profession has no nodes")
-- a hidden node is left out
local realHidden = Wiki.hidden
local pb = names.Peacebloom and names.Peacebloom.object
Wiki.hidden = function(kind, id) if kind == "object" and id == pb then return true end return realHidden(kind, id) end
local without = PD.nodePoints(182, 1413)
local still = false
for _, n in ipairs(without) do if n.object == pb then still = true end end
ok(pb and not still and #without == #herbs - 1, "a hidden node is left out")
Wiki.hidden = realHidden
-- the layer's marks: x, y as map fractions, the tooltip (name, skill with ~, places in the zone), the link
local marks = PF.layerMarks(182, 1413)
eq(#marks, pts, "a mark per place")
local m1 = marks[1]
ok(m1.x >= 0 and m1.x <= 1 and m1.y >= 0 and m1.y <= 1, "a mark's place is a map fraction")
ok(type(m1.tip) == "table" and #m1.tip == 3 and m1.tip[2].text:find("Herbalism skill ~ ", 1, true)
  and m1.tip[3].text:find(" in The Barrens$"), "the tooltip: name, Herbalism skill ~ N, places in The Barrens (" .. tostring(m1.tip[2].text) .. "; " .. tostring(m1.tip[3].text) .. ")")
ok(m1.link.kind == "profession" and m1.link.id == 182 and m1.link.variant == "nodes@1413", "a click opens Herbalism's nodes in the Barrens")
say(("wikiprof_test: herb nodes of the Barrens read in %.1f ms"):format(nodeMs))
-- the page models: the zone's map carries the layer's key (our own map acts on it from slice S13)
PD.now()                         -- the facts read whole (the models below are built from them)
local mz = model("profession", 182, "@1413")
local mapSec
for _, s in ipairs(mz.sections) do if s.kind == "map" then mapSec = s end end
ok(mapSec and mapSec.map.layer == "prof:182", "Herbalism in the Barrens: its map carries the Herbs layer's key")
ok(mapSec and mapSec.note == PF.mapNote(PD.prof(182)), "and the map note of our map")
local mn = model("profession", 186, "nodes@1413")
ok(mn.sections[2] and mn.sections[2].map.layer == "prof:186", "every Mining node in the Barrens: its map carries the Ore layer's key")
local msk = model("profession", 393, "@1413")
local skMap
for _, s in ipairs(msk.sections) do if s.kind == "map" then skMap = s end end
ok(skMap and skMap.map.layer == nil, "Skinning's zone map has no layer")
-- (map layer review 2026-12-13) the nodes can be read only with the Compendium part installed
do
  local K = _G.KoboldDB
  ok(PF.nodesReadable(182) and PF.nodesReadable(186), "with the Compendium part: the nodes can be read")
  local keepP = K.parts.Compendium
  K.parts.Compendium = nil
  PD.reset()
  ok(not PF.nodesReadable(182) and not PF.nodesReadable(186), "without the Compendium part: the nodes cannot be read")
  K.parts.Compendium = keepP
  PD.reset()
  ok(PF.nodesReadable(182) and PF.nodesReadable(186), "the part back: readable again")
end
-- the head links (the prototype's "all recipes ›" and "every node ›")
local mc = model("profession", 171)
local hl = mc.sections[1].headLink
ok(hl and hl.text:find("^all recipes") and hl.kind == "profession" and hl.id == 171 and hl.variant == "recipes",
  "Alchemy's Recipes, by skill has the head link all recipes > (the recipes page)")
local mg = model("profession", 182)
local g1, g2, g3 = sec(mg, "What it gathers"), sec(mg, "By zone"), sec(mg, "Trainers")
ok(g1.headLink and g1.headLink.text:find("^every node") and g1.headLink.variant == "nodes", "What it gathers: every node >")
ok(g2.headLink and g2.headLink.variant == "nodes", "By zone: every node >")
ok(g3.headLink == nil, "Trainers has none (the prototype's)")
local mf = model("profession", 356)
ok(sec(mf, "What it gathers").headLink.text:find("^every water"), "Fishing: every water >")
Comp.open("profession", 333)
pumpAll()
local HL = page().view.headLinks or {}
ok(#HL == 1 and HL[1].variant == "recipes", "the drawn page has its head link (" .. #HL .. ")")
if HL[1] then
  HL[1].button.scripts.OnClick(HL[1].button, "LeftButton")
  local c = Wiki.current()
  ok(c and c.kind == "profession" and c.variant == "recipes", "a click on it opens the recipes page")
end

-- the map panel's bosses: the same creature as the dungeon page, for every boss of every open instance
local WG = NS.WikiDungeon
if ok(type(WG) == "table" and type(WG.instances) == "function", "the dungeon pages are loaded") then
  local function compare(tag)
    WMap.npcOf = {}
    local n, same, diffs = 0, 0, {}
    for _, rec in ipairs(WG.instances().list) do
      local d = WG.gather(rec.key, {})
      d.job.work.step()
      local d2 = WG.gather(rec.key, { job = d.job })
      local panel = WMap.bossCreatures(rec.key, NS.Dungeon.bossList(rec.key).rows)
      for _, b in ipairs(d2.bosses) do
        n = n + 1
        if (b.npc or false) == (panel[b.name] or false) then same = same + 1
        elseif #diffs < 5 then diffs[#diffs + 1] = rec.key .. ":" .. b.name .. " page " .. tostring(b.npc) .. " panel " .. tostring(panel[b.name]) end
      end
      -- and the panel's own lines (a map key: through WikiMap.summary)
      local mid = tonumber(rec.key:match("^m(%d+)$"))
      if mid then
        local s = WMap.summary(mid)
        for _, ln in ipairs(s.lines) do
          local nm = ln.text and ln.text:match("^%d+%. (.*)$")
          if nm then
            local want = panel[nm]
            if (ln.link and ln.link.id or false) ~= (want or false) and #diffs < 5 then
              diffs[#diffs + 1] = rec.key .. ":" .. nm .. " summary " .. tostring(ln.link and ln.link.id) .. " want " .. tostring(want)
            end
          end
        end
      end
    end
    say(("wikiprof_test: bosses, %s: the panel and the page agree on %d of %d"):format(tag, same, n))
    eq(same, n, "every boss of every open instance resolves the same on the map panel and the dungeon page (" .. tag .. "; " .. table.concat(diffs, " | ") .. ")")
    eq(#diffs, 0, "the panel's lines link the same creatures (" .. tag .. ")")
  end
  compare("the shipped tie, else names")
  -- with a stand-in of the database's tie (the encounter number must reach it from the panel too)
  local Cp = KoboldDB.part("Compendium")
  local realTie = Cp.bossNpc
  local asked = {}
  Cp.bossNpc = function(enc) asked[enc] = true if enc == 3301 then return 14689 end return realTie and realTie(enc) or nil end
  compare("with a stand-in tie")
  WMap.npcOf = {}
  local panelMana = WMap.bossCreatures("d16544", NS.Dungeon.bossList("d16544").rows)["Mana Elemental"]
  eq(panelMana, 14689, "the panel asks the tie with the encounter number: Mana Elemental is 14689")
  Cp.bossNpc = realTie
  WMap.npcOf = {}
end

-- 9. which crafts stay: the data part's decision, Candle's own "no record" rule only as the fallback (2026-12-13) ----
-- A stand-in craft whose product and one material the client has no record of (not in the Items part), as the
-- 57 crafts the owner's character knows (Goblin "Boom" Box, Speedstone ...) will ship in the database's next round.
do
  local K = _G.KoboldDB
  local Cp = K.part("Compendium")
  local SPELL, PRODUCT, MAT = 990001, 990101, 990102
  ok(K.raw.items.item[PRODUCT] == nil and K.raw.items.item[MAT] == nil, "the stand-in's items are not in the Items part")
  K.raw.crafts.recipe[SPELL] = "[171,~," .. PRODUCT .. ",1,1,~,310,350,1,1,2621,0,~,[[8925,1],[" .. MAT .. ",2]]]"
  K.raw.crafts.spell[SPELL] = "[17'Seen Test Draught,3000,~,~,~,136235]"
  local realCurrent, realSeen, realPart, realHidden = Cp.listsCurrent, Cp.seenItem, K.part, K.hidden
  local seenName = "Seen Test Draught"
  Cp.listsCurrent = function() return true end
  Cp.seenItem = function(id)
    if id == PRODUCT then return { item = id, name = seenName, craft = SPELL, mark = "F" } end
    if id == MAT then return { item = id, craft = SPELL, mark = "F" } end
    return realSeen and realSeen(id) or nil
  end
  local function row()
    PD.reset()
    local D2 = PD.now()
    for _, x in ipairs(D2.of[171].recipes) do if x.spell == SPELL then return x, D2 end end
    return nil, D2
  end
  local function col(key) for _, c in ipairs(PF.RECIPE_COLUMNS) do if c.key == key then return c end end end
  -- the part answers and keeps it
  local r = row()
  ok(PD.partDecides(), "the stand-in part answers for crafts (lists current)")
  ok(r ~= nil, "a craft the part keeps stays, though the client has no record of its items")
  if r then
    local mk = col("makes").value(r)
    ok(tostring(mk):find(seenName, 1, true) ~= nil, "its product shows the name the part ships (" .. tostring(mk) .. ")")
    local mt = col("mats").value(r)
    ok(tostring(mt):find("item " .. MAT, 1, true) ~= nil and tostring(mt):find("|c", 1, true) ~= nil,
      "a material with no name yet: \"item <id>\" in the no-data style, never blank (" .. tostring(mt) .. ")")
    ok(tostring(mt):find("Crystal Vial", 1, true) ~= nil, "the known material keeps its name")
    local list = model("profession", 171, "recipes").sections[1].rows
    local inList = false
    for _, x in ipairs(list) do if x.spell == SPELL then inList = true end end
    ok(inList, "it is on the Alchemy recipes page")
  end
  seenName = nil
  r = row()
  local mk = r and col("makes").value(r)
  ok(r ~= nil and tostring(mk):find("item " .. PRODUCT, 1, true) ~= nil and tostring(mk):find("|c", 1, true) ~= nil,
    "a product with no name yet: \"item <id>\" in the no-data style (" .. tostring(mk) .. ")")
  -- the part hides it: out
  K.hidden = function(kind, id) if kind == "item" and id == PRODUCT then return true, "closed" end return realHidden(kind, id) end
  ok(row() == nil, "a craft whose product the part hides is left out")
  K.hidden = realHidden
  -- the part cannot answer (its lists are of another build): Candle's own rule, left out
  Cp.listsCurrent = function() return false, "Crafts" end
  ok(not PD.partDecides() and row() == nil, "the part cannot answer: the fallback rule leaves the no-record craft out")
  -- without the part
  Cp.listsCurrent = realCurrent
  K.part = function(name, ...) if name == "Compendium" then return nil end return realPart(name, ...) end
  ok(not PD.partDecides() and row() == nil, "without the Compendium part: the fallback rule leaves it out")
  K.part = realPart
  Cp.seenItem = realSeen
  K.raw.crafts.recipe[SPELL], K.raw.crafts.spell[SPELL] = nil, nil
  PD.reset()
  ok(row() == nil and PD.partDecides(), "the stand-in removed, the real parts decide again")
  PD.reset()
  -- the fifth round: a seen item's name carries its mark F on the page (the stand-in above, checked again)
  K.raw.crafts.recipe[SPELL] = "[171,~," .. PRODUCT .. ",1,1,~,310,350,1,1,2621,0,~,[[8925,1],[" .. MAT .. ",2]]]"
  K.raw.crafts.spell[SPELL] = "[17'Seen Test Draught,3000,~,~,~,136235]"
  seenName = "Seen Test Draught"
  Cp.listsCurrent = function() return true end
  Cp.seenItem = function(id)
    if id == PRODUCT then return { item = id, name = seenName, craft = SPELL, mark = "F" } end
    return realSeen and realSeen(id) or nil
  end
  local rF = row()
  ok(rF and tostring(col("makes").value(rF)):find(seenName .. " F", 1, true) ~= nil,
    "a seen item's name carries its mark F (" .. tostring(rF and col("makes").value(rF)) .. ")")
  Cp.listsCurrent, Cp.seenItem = realCurrent, realSeen
  K.raw.crafts.recipe[SPELL], K.raw.crafts.spell[SPELL] = nil, nil
  PD.reset()
  -- serviceInfo (fifth round): a trainer the Quests part lacks takes level, side and title from it, marked F. Every
  -- profession trainer of 13f has a Quests-part record (none needs it); Murak Winterborn 373 (a class trainer) does
  local si = Cp.serviceInfo and Cp.serviceInfo(373)
  ok(si and si.title, "the part's serviceInfo answers for 373")
  local n373 = PD.npc(373)
  ok(n373 and n373.title == si.title and n373.minLevel == si.level_lo and n373.side == si.side and n373.infoMark == "F",
    "PD.npc takes serviceInfo's title, level and side (" .. tostring(n373 and n373.title) .. ")")
  local function tcol(key) for _, c in ipairs(PF.TRAINER_COLUMNS) do if c.key == key then return c end end end
  local trow = { npc = 373, name = n373 and n373.name, title = n373 and n373.title, minLevel = n373 and n373.minLevel,
    maxLevel = n373 and n373.maxLevel, side = n373 and n373.side, nameMark = "F", infoMark = "F" }
  ok(tostring(tcol("level").value(trow)):find(" F$") ~= nil, "a serviceInfo level is marked F (" .. tostring(tcol("level").value(trow)) .. ")")
  ok(tostring(tcol("side").value(trow)):find("Alliance F", 1, true) ~= nil, "its faction, marked F (" .. tostring(tcol("side").value(trow)) .. ")")
  local D3 = PD.now()
  local lacking = 0
  for _, p in ipairs(PD.PROFS) do
    for _, t in ipairs(D3.of[p.id].trainers) do if not t.minLevel then lacking = lacking + 1 end end
  end
  eq(lacking, 0, "every profession trainer row has a level (Quests part or serviceInfo)")
  PD.reset()
end

-- no error caught
ok(#caughtLog == 0, "no error caught: " .. table.concat(caughtLog, " | "))
NS.env = realEnv
finish()
