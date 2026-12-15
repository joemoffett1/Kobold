-- Kobold's Candle: type labels of a quest (PLAN.md 4.4). Logic layer: plain Lua 5.1, no game call.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Labels = {}
NS.Labels = Labels

local floor = math.floor
local function hasBit(v, b) return type(v) == "number" and floor(v / b) % 2 == 1 end
local function list(t)
  if type(t) == "table" then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end

-- the Escort label's second sentence: whether the map can draw the walk (the original game's; the hover of the
-- path's end says so too)
-- Both "draws the path" sentences name the Marks menu switch the path hangs on (Marks.LAYERS "spots"; review fix
-- 2026-11-24: with that layer off no path is drawn). escort_mock.lua holds the words to the menu's.
Labels.ESCORT_PATH = "The map draws the path while the quest is tracked or open, if \"Where your quests' objectives are\" is on in the Marks menu: the original game's path, which may differ here."
Labels.ESCORT_NO_PATH = "No path is known for this one, so the map draws none."
-- a path recorded in Forever (ticket P2-047, notes/trail.md): the data addon marks it `recorded`
Labels.ESCORT_PATH_RECORDED = "The map draws the path while the quest is tracked or open, if \"Where your quests' objectives are\" is on in the Marks menu: recorded in Forever from one player's own walk, so it is rough."
Labels.FLAG_RAID, Labels.FLAG_DAILY, Labels.FLAG_WEEKLY, Labels.FLAG_MONTHLY = 64, 4096, 32768, 65536
Labels.SPECIAL_REPEATABLE = 1

-- Quest sort groups (zoneOrSort < 0), from QuestieDB's src/corrections/enum/quests.lua (sortKeys, commit 4dbb824),
-- see notes/rules.md. Keyed by the negative sort number. DB may also answer through DB.sortGroup(sort) or a
-- category zone's `group` field; those win.
-- Groups taken from the file's own comments: "Classes", "Professions and skills", "Holidays and recurring
-- events", and BATTLEGROUNDS (the only battleground key) as PvP. Any other negative sort (general, campaigns,
-- seasonal realms, Forever's NIGHT_ELF -676, CAMPING -666, THE_HIGH_ORDER -660) is a plain category.
local CLASS_SORTS = { -395, -372, -263, -262, -261, -162, -161, -141, -82, -81, -61 }
local PROF_SORTS = { -398, -377, -373, -371, -324, -304, -264, -201, -182, -181, -121, -101, -24 }
local HOLIDAY_SORTS = { -404, -402, -378, -376, -375, -374, -370, -369, -366, -364, -41, -22, -21 }
local PVP_SORTS = { -25 }
Labels.SORTS = {}
for _, v in ipairs(CLASS_SORTS) do Labels.SORTS[v] = "class" end
for _, v in ipairs(PROF_SORTS) do Labels.SORTS[v] = "profession" end
for _, v in ipairs(HOLIDAY_SORTS) do Labels.SORTS[v] = "seasonal" end
for _, v in ipairs(PVP_SORTS) do Labels.SORTS[v] = "pvp" end

function Labels.sortGroup(sort)
  if type(sort) ~= "number" or sort >= 0 then return nil end
  local DB = NS.DB
  if DB and type(DB.sortGroup) == "function" then
    local ok, g = pcall(DB.sortGroup, sort)
    if ok and g then return g end
  end
  if DB and type(DB.zone) == "function" then
    local z = DB.zone("s" .. (-sort))
    if z and z.group then return z.group end
  end
  return Labels.SORTS[sort]
end

function Labels.isRepeatable(q)
  return hasBit(q.special, Labels.SPECIAL_REPEATABLE) or hasBit(q.flags, Labels.FLAG_DAILY)
    or hasBit(q.flags, Labels.FLAG_WEEKLY) or hasBit(q.flags, Labels.FLAG_MONTHLY)
end

function Labels.isSeasonal(q)
  return Labels.sortGroup(q.sort) == "seasonal"
end

local function zoneOf(q)
  local DB = NS.DB
  if not DB or type(DB.zone) ~= "function" or not q.home then return nil end
  return DB.zone(q.home)
end

-- Buyable (estimate): every objective is an item, and each is sold by a vendor or is of item class 2, 4, 5 or 7.
local BUY_CLASS = { [2] = true, [4] = true, [5] = true, [7] = true }
function Labels.isBuyable(q)
  local objs = list(q.objectives)
  if #objs == 0 then return false end
  local DB = NS.DB
  for _, o in ipairs(objs) do
    if o.kind ~= "item" then return false end
    local it = DB and DB.item and DB.item(o.id)
    if not it then return false end
    if not (#list(it.vendors) > 0 or BUY_CLASS[it.class]) then return false end
  end
  return true
end

local function escort(q)
  local function m(s) return type(s) == "string" and s:lower():find("escort", 1, true) ~= nil end
  if m(q.text) then return true end
  for _, o in ipairs(list(q.objectives)) do if m(o.text) then return true end end
  return false
end

-- Objective types (owner, 2026-11-16: "Objective types definitely should be a tag"): one label per kind of
-- objective a quest has, from q.objectives (QuestieDB's objective groups; PLAN 3.4). Each carries group =
-- "objective", so a page can show or filter them apart from the type labels. Labels.OBJECTIVE lists them all, in
-- the order they are given: a query can offer exactly these keys.
--   npc, credit -> kill        item -> collect       object -> useobject     area -> explore (an escort is the
--   rep -> standing            spell -> cast                                 Escort label's, by the text)
--   no objective at all: deliver (the quest hands you an item to carry, q.sourceItem) or talk
-- "standing" is the OBJECTIVE of reaching a standing; the reputation a quest gives or needs is a field, not a label.
-- A quest that is new in Forever and has no objective is a guess (~): QuestieDB is still filling those in.
Labels.OBJECTIVE = {
  { key = "kill", text = "Kill", tip = "It names a creature to kill. For a few quests the creature is freed, healed or spoken to instead: the data does not say which." },
  { key = "collect", text = "Collect", tip = "It asks for items: looted, gathered, bought or made." },
  { key = "useobject", text = "Use an object", tip = "It has an object in the world to use, open or destroy." },
  { key = "explore", text = "Explore or event", tip = "It is done by reaching a place or seeing an event through." },
  { key = "standing", text = "Reach a standing", tip = "Its objective is a standing with a faction." },
  { key = "cast", text = "Cast a spell", tip = "It asks you to cast a spell or use an ability." },
  { key = "deliver", text = "Deliver", tip = "No objective but to carry the item you are handed to whoever it ends with." },
  { key = "talk", text = "Talk to", tip = "No objective but to go to whoever it ends with." },
}
local KIND_KEY = { npc = "kill", credit = "kill", item = "collect", object = "useobject", area = "explore",
  rep = "standing", spell = "cast" }
local function mentionsEscort(s) return type(s) == "string" and s:lower():find("escort", 1, true) ~= nil end

-- Labels.objectiveTypes(q) -> { [key] = true }, guess   (guess = true: no objective recorded for a quest new in Forever)
function Labels.objectiveTypes(q)
  local has, n = {}, 0
  for _, o in ipairs(list(q.objectives)) do
    if type(o) == "table" then
      n = n + 1
      local key = KIND_KEY[o.kind]
      if key == "explore" and mentionsEscort(o.text) then key = nil end   -- the Escort label says it
      if key then has[key] = true end
    end
  end
  if n == 0 then
    local item = type(q.sourceItem) == "number" and q.sourceItem ~= 0
    has[item and "deliver" or "talk"] = true
    return has, q.new and true or false
  end
  return has, false
end

-- The quest's own type tag: q.tag as shipped is a string ("elite" | "dungeon" | "raid" | "pvp" | "world event" |
-- "legendary" | "life"), from Wowhead or, when q.src.tag == "game", read in game (DB lays the player's own
-- readings over the record). The older table form { elite = true, group = n } is still read.
local function tagOf(q)
  local t = q.tag
  if type(t) == "string" then return t:lower() end
  return nil
end
local function tagFrom(q)
  local src = type(q.src) == "table" and q.src.tag or nil
  if src == "game" then return "your game" end
  return "Wowhead's Forever quest page"
end

-- Labels.of(q [, side [, env]]) -> { {key, text, tip, estimate, group}, ... } in a fixed order (group = "objective" on
-- the objective types and Escort, nil on the rest). env: the character (its race and class decide which variants
-- of a chain's step the quest page shows, so the chain label's numbers are the page's: Chains.pos); a side alone
-- stands for it.
function Labels.of(q, side, env)
  local out = {}
  local function add(key, text, tip, est, group)
    out[#out + 1] = { key = key, text = text, tip = tip, estimate = est or false, group = group }
  end
  local z = zoneOf(q)
  local group = Labels.sortGroup(q.sort)
  local tag = tagOf(q)

  -- Dungeon / Raid: the quest's own tag first (it names the quest, not the zone it is filed under), then the
  -- kind of its home zone, then questFlags 64.
  if tag == "raid" then
    add("raid", "Raid", "Done in a raid: tagged so by " .. tagFrom(q) .. ".")
  elseif tag == "dungeon" then
    add("dungeon", "Dungeon", "Done in a dungeon: tagged so by " .. tagFrom(q) .. ".")
  elseif z and z.kind == "raid" then
    add("raid", "Raid", "Part of a raid instance (from the quest's zone in the data).")
  elseif z and z.kind == "dungeon" then
    add("dungeon", "Dungeon", "Part of a dungeon (from the quest's zone in the data).")
  elseif hasBit(q.flags, Labels.FLAG_RAID) then
    add("raid", "Raid", "Flagged as a raid quest in the data.")
  end
  -- q.elite false is the game saying "not elite": it beats Wowhead's tag
  local elite = q.elite == true or (q.elite ~= false and (tag == "elite" or (type(q.tag) == "table" and q.tag.elite)))
  if elite then
    add("elite", "Elite", q.elite == true and "The game calls this quest elite."
      or ("Elite: tagged so by " .. tagFrom(q) .. "."))
  end
  local gs = q.groupSize or (type(q.tag) == "table" and q.tag.group)
  if type(gs) == "number" and gs > 1 then
    add("group", "Group (" .. gs .. ")", "The game suggests a group of " .. gs .. ".")
  end
  if group == "class" or next(type(q.classes) == "table" and q.classes or {}) ~= nil
     or (type(q.classes) == "number" and q.classes ~= 0) then
    add("class", "Class", "Only some classes can take it (its class restriction or quest category).")
  end
  if group == "profession" or (type(q.skill) == "table" and q.skill[1]) then
    add("profession", "Profession", "Needs a profession skill or belongs to a profession's quests.")
  end
  if group == "seasonal" then
    add("seasonal", "Seasonal", "Belongs to a holiday or event. Candle cannot tell whether the event is running.")
  elseif tag == "world event" then
    add("event", "World event", "Part of a world event: tagged so by " .. tagFrom(q)
      .. ". Candle cannot tell whether the event is running.")
  end
  if group == "pvp" then add("pvp", "PvP", "Belongs to a battleground or PvP category.")
  elseif tag == "pvp" then add("pvp", "PvP", "A player-versus-player quest: tagged so by " .. tagFrom(q) .. ".")
  elseif z and z.kind == "battleground" then
    add("pvp", "PvP", "Belongs to a battleground (from the quest's zone in the data).")
  end
  if hasBit(q.flags, Labels.FLAG_DAILY) then add("daily", "Daily", "Can be done once a day.")
  elseif hasBit(q.flags, Labels.FLAG_WEEKLY) then add("weekly", "Weekly", "Can be done once a week.")
  elseif hasBit(q.flags, Labels.FLAG_MONTHLY) then add("monthly", "Monthly", "Can be done once a month.")
  elseif hasBit(q.special, Labels.SPECIAL_REPEATABLE) then add("repeatable", "Repeatable", "Can be done again.") end
  if NS.Chains and type(NS.Chains.pos) == "function" then
    -- the quest's step on its line, the numbers its quest page shows (Chains.pos, M1-056's review: this label said
    -- the old group's "Chain 2 of 12" under the page's "Step 1 of 8")
    local e = type(env) == "table" and env or { side = side }
    local c = NS.Chains.pos(q.id, e)
    if c then
      add("chain", "Chain " .. c.index .. " of " .. c.count,
        "Step " .. c.index .. " of a chain of " .. c.count .. " steps: " .. c.name .. ".")
    end
  end
  if type(q.breadcrumbFor) == "number" and q.breadcrumbFor ~= 0 then
    add("breadcrumb", "Breadcrumb", "Leads you to another quest; gone once you take that one.")
  end
  if #list(q.exclusive) > 0 then
    add("choice", "Choice", "Taking it locks out another quest, and the other way round.")
  end
  if q.starts and #list(q.starts.item) > 0 then
    add("item", "Starts from an item", "Begins by using an item, not by talking to someone.")
  end
  if Labels.isBuyable(q) then
    add("buyable", "Buyable", "Every item it asks for can be bought or is a common trade item: a guess.", true)
  end
  if escort(q) then
    -- whether the data has the walk of the person escorted (ticket P2-032): the map draws it, or says nothing
    local DB = NS.DB
    local okR, route = false, nil
    if DB and type(DB.escortRoute) == "function" and type(q.id) == "number" then okR, route = pcall(DB.escortRoute, q.id) end
    add("escort", "Escort", "Its objective text mentions an escort: a guess. " .. ((okR and type(route) == "table")
      and (route.recorded == true and Labels.ESCORT_PATH_RECORDED or Labels.ESCORT_PATH) or Labels.ESCORT_NO_PATH),
      true, "objective")
  end
  if q.new then add("new", "New", "Not in the original game: new in WoW Forever.") end
  -- where it ends and whether its chain comes back: baked by the build from where the givers stand (q.endsIn,
  -- q.returns; make_data.quest_geometry)
  if type(q.endsIn) == "number" then
    local DB = NS.DB
    local z = DB and type(DB.zone) == "function" and DB.zone("m" .. q.endsIn) or nil
    local zn = type(z) == "table" and type(z.name) == "string" and z.name or nil
    add("elsewhere", zn and ("Ends in " .. zn) or "Ends in another zone",
      "It is turned in " .. (zn and ("in " .. zn) or "in another zone") .. ", not where it starts (from where its givers stand in the data).")
  end
  if q.returns == true then
    add("returns", "Returns", "A later quest of its chain starts or ends back where this one starts, after the chain "
      .. "has been to someone elsewhere: you will be back here (from where the givers stand in the data).")
  end
  local types, guess = Labels.objectiveTypes(q)
  for _, t in ipairs(Labels.OBJECTIVE) do
    if types[t.key] then
      add(t.key, t.text, t.tip .. (guess and " No objective is recorded for this new quest yet: a guess." or ""), guess, "objective")
    end
  end
  return out
end

-- "Dungeon, Elite, Chain 2 of 5"
function Labels.text(labels)
  local t = {}
  for _, l in ipairs(labels) do t[#t + 1] = (l.estimate and "~" or "") .. l.text end
  return table.concat(t, ", ")
end
