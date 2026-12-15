-- Tips.lua / TipIndex.lua ("Needed for" and "Starts" in the game's tooltips; notes/tips.md) against the shared
-- stand-in client with the synthetic data of fixtures_logic.lua plus a few quests, items, creatures and objects of
-- this test. The tooltip and TooltipDataProcessor stand-ins are STRICT: any call on the tooltip other than AddLine
-- and the getters, and any key written on either, is a failure. A tooltip gets lines only when it IS the global of
-- one of the game's tooltip names (review MT3): show() puts the test's tooltip in _G.GameTooltip for the call (and
-- puts the boot's one back), unless told otherwise. The index and the counts are read on events, 0.2 s later
-- (review MT13): settle() runs the timers. Every id, name and number here is made up; the
-- shapes of the tooltip data (data.id, data.guid, data.hyperlink) and the Enum values are from the API documentation
-- only, never seen on Forever.
--   luajit tests/lua/tips_mock.lua KoboldsCandle
local dir = (arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local F = dofile(here .. "fixtures_logic.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local FILES = { "Core", "Rules", "Xp", "Labels", "Chains", "Model", "Where", "View", "Game", "TipIndex", "Tips" }

-- ---------------------------------------------------------------- data of this test
local EXTRA = {
  [700] = { name = "Gather Tusks", objectives = { { kind = "item", id = 9001, n = 10 } } },
  [701] = { name = "Hunt Prowlers", objectives = { { kind = "npc", id = 9101, n = 8 }, { kind = "item", id = 9002, n = 5 } } },
  [702] = { name = "Open Crates", objectives = { { kind = "object", id = 9201, n = 3 } } },
  [703] = { name = "Ready Tusks", objectives = { { kind = "item", id = 9001, n = 2 } } },
  [704] = { name = "Gather Tusks", level = 14, minLevel = 11, objectives = { { kind = "item", id = 9001, n = 4 } } },
  [706] = { name = "Slay Brutes", objectives = { { kind = "npc", id = 9103, n = 4 } } },
  [707] = { name = "Pelts For Coats", objectives = { { kind = "item", id = 9008, n = 6 } } },
  [710] = { name = "Token A", objectives = { { kind = "item", id = 9003, n = 1 } } },
  [711] = { name = "Token B", objectives = { { kind = "item", id = 9003, n = 1 } } },
  [712] = { name = "Token C", objectives = { { kind = "item", id = 9003, n = 1 } } },
  [713] = { name = "Token D", objectives = { { kind = "item", id = 9003, n = 1 } } },
  [714] = { name = "Token E", objectives = { { kind = "item", id = 9003, n = 1 } } },
  [715] = { name = "Letter Errand", objectives = { { kind = "item", id = 9004, n = 1 } } },
  [716] = { name = "Later Errand", objectives = { { kind = "item", id = 9009, n = 2 } } },
  [730] = { name = "No Lines Kill", objectives = { { kind = "npc", id = 9110, n = 8 } } },
  -- a kill objective and an item objective with ONE id (no quest of the data has it; it makes the kind count, MT4)
  [731] = { name = "Two Things", objectives = { { kind = "npc", id = 9111, n = 3 }, { kind = "item", id = 9111, n = 7 } } },
  -- wave B: an item only a quest ready to hand in needs (the status's "ready" reason)
  [732] = { name = "Ready Only", objectives = { { kind = "item", id = 9010, n = 1 } } },
  [720] = { name = "Token Reward" },
  [721] = { name = "Read The Letter" },
  [722] = { name = "Follow The Map" },
  [723] = { name = "Sealed Business", level = 32, minLevel = 30 },
}
local ITEMS = {
  [9001] = { name = "Ruby Tusk", objects = { 9202, 9204 } },   -- 9204 shares 9202's name (wave B, by name)
  [9010] = { name = "Ready Thing" },
  [9002] = { name = "Prowler Fang", drops = { 9102 } },
  [9003] = { name = "Shared Token", startsQuest = 720 },
  [9004] = { name = "Odd Letter", startsQuest = 721 },
  [9005] = { name = "Torn Map", startsQuest = 722 },
  [9006] = { name = "Old Note", startsQuest = 102 },
  [9007] = { name = "Sealed Orders", startsQuest = 723 },
  [9008] = { name = "Wolf Pelt" },
  [9009] = { name = "Held Item", startsQuest = 716 },
  [9111] = { name = "Thing Pelt", drops = { 9111 } },
}
local NPCS = { [9101] = "Prowler", [9102] = "Prowler Alpha", [9103] = "Brute", [9110] = "Quiet Mob", [9111] = "Thing" }
local OBJECTS = { [9201] = "Supply Crate", [9202] = "Tusk Pile", [9204] = "Tusk Pile", [9205] = "Lonely Chest" }

local function gameObj(text, typ, have, need)
  return { text = text, type = typ, numFulfilled = have, numRequired = need, finished = have >= need }
end

-- ---------------------------------------------------------------- strict stand-ins
local bad = {}
local GETTERS = { GetItem = true, GetUnit = true, IsForbidden = true, GetName = true, NumLines = true }
local function tooltip(name, o)
  o = o or {}
  local T = { lines = {} }
  local methods = {
    AddLine = function(self, text, r, g, b)
      if o.addErr then error("stand-in AddLine broke") end
      self.lines[#self.lines + 1] = text
      self.colour = { r, g, b }
    end,
    GetItem = function() if o.item then return o.item[1], o.item[2] end end,
    GetUnit = function() if o.unit then return o.unit[1], o.unit[2] end end,
    IsForbidden = function() return o.forbidden == true end,
    GetName = function() if not o.noName then return name end end,
    NumLines = (not o.noNumLines) and function(self) return #self.lines end or nil,
  }
  return setmetatable(T, {
    __index = function(_, k)
      if methods[k] then return methods[k] end
      if k == "NumLines" then return nil end      -- o.noNumLines: a tooltip without the getter
      return function() bad[#bad + 1] = name .. ":" .. tostring(k) end
    end,
    __newindex = function(tbl, k, v)
      if k == "colour" then rawset(tbl, k, v) return end
      bad[#bad + 1] = name .. " key written: " .. tostring(k)
      rawset(tbl, k, v)
    end,
  })
end

local posts                 -- [type value] = { fn, ... }
local procKeys
local function boot(o)
  o = o or {}
  local S = client.install()
  bad = {}
  S.completed = { 102 }
  S.player.level = 12
  S.log = {
    { header = true, title = "Dusty Plains" },
    { id = 700, title = "Gather Tusks", level = 10 },
    { id = 701, title = "Hunt Prowlers", level = 10 },
    { id = 702, title = "Open Crates", level = 10 },
    { id = 703, title = "Ready Tusks", level = 10, complete = true },
    { id = 704, title = "Gather Tusks", level = 14 },
    { id = 706, title = "Slay Brutes", level = 10 },
    { id = 707, title = "Pelts For Coats", level = 10 },
    { id = 710, title = "Token A", level = 10 }, { id = 711, title = "Token B", level = 10 },
    { id = 712, title = "Token C", level = 10 }, { id = 713, title = "Token D", level = 10 },
    { id = 714, title = "Token E", level = 10 },
    { id = 715, title = "Letter Errand", level = 10 },
    { id = 716, title = "Later Errand", level = 10 },
    { id = 730, title = "No Lines Kill", level = 10 },
    { id = 731, title = "Two Things", level = 10 },
    { id = 732, title = "Ready Only", level = 10, complete = true },
  }
  S.quests[732] = { title = "Ready Only", level = 10, objectives = { gameObj("0/1 Ready Thing", "item", 0, 1) } }
  S.quests[700] = { title = "Gather Tusks", level = 10, objectives = { gameObj("3/10 Ruby Tusk", "item", 3, 10) } }
  S.quests[701] = { title = "Hunt Prowlers", level = 10, objectives = { gameObj("8/8 Prowler slain", "monster", 8, 8),
    gameObj("2/5 Prowler Fang", "item", 2, 5) } }
  S.quests[702] = { title = "Open Crates", level = 10, objectives = { gameObj("1/3 Supply Crate opened", "object", 1, 3) } }
  -- 703 is ready to hand in while the game still counts its item short: only the ready rule hides it (MT4)
  S.quests[703] = { title = "Ready Tusks", level = 10, objectives = { gameObj("1/2 Ruby Tusk", "item", 1, 2) } }
  S.quests[704] = { title = "Gather Tusks", level = 14, objectives = { gameObj("0/4 Ruby Tusk", "item", 0, 4) } }
  S.quests[706] = { title = "Slay Brutes", level = 10, objectives = { gameObj("1/4 Brute slain", "monster", 1, 4) } }
  -- 707: the game gives no objective lines, so the count comes from the bags (View.objectives)
  S.quests[707] = { title = "Pelts For Coats", level = 10, objectives = {} }
  for id = 710, 714 do S.quests[id] = { title = "Token", level = 10, objectives = { gameObj("0/1 Shared Token", "item", 0, 1) } } end
  S.quests[715] = { title = "Letter Errand", level = 10, objectives = { gameObj("0/1 Odd Letter", "item", 0, 1) } }
  S.quests[716] = { title = "Later Errand", level = 10, objectives = { gameObj("0/2 Held Item", "item", 0, 2) } }
  -- 730: a kill quest the game gives no objective lines for (MT11: the need alone, never "? / 8")
  S.quests[730] = { title = "No Lines Kill", level = 10, objectives = {} }
  S.quests[731] = { title = "Two Things", level = 10, objectives = { gameObj("1/3 Thing slain", "monster", 1, 3),
    gameObj("4/7 Thing Pelt", "item", 4, 7) } }
  S.bags = { [9008] = 2 }
  S.mouseover = nil
  client.events.BAG_UPDATE_DELAYED = true
  client.events.UNIT_QUEST_LOG_CHANGED = true
  -- the client parts this item reads (made up here, each from the API documentation)
  _G.C_Item.GetItemCount = function(id) return S.bags[id] or 0 end
  local baseGuid = _G.UnitGUID
  _G.UnitGUID = function(u)
    if u == "mouseover" then return S.mouseover end
    if type(u) == "string" and S.units and S.units[u] then return S.units[u] end
    return baseGuid(u)
  end
  posts = {}
  _G.Enum = { TooltipDataType = { Item = 0, Unit = 2, Object = 33, Quest = 23 } }
  if o.noEnum then _G.Enum = nil end
  if o.noProc then
    _G.TooltipDataProcessor = nil
  else
    _G.TooltipDataProcessor = { AddTooltipPostCall = function(typ, fn)
      if o.refuse == typ then error("refused by the stand-in") end
      posts[typ] = posts[typ] or {}
      table.insert(posts[typ], fn)
    end }
  end
  procKeys = {}
  for k in pairs(_G.TooltipDataProcessor or {}) do procKeys[#procKeys + 1] = k end
  _G.GameTooltip = tooltip("GameTooltip")
  for _, nm in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "OtherAddonScanTooltip", "KoboldsCandleSurveyTip" }) do
    for i = 1, 40 do
      _G[nm .. "TextLeft" .. i] = { GetText = function() local tp = rawget(_G, nm) return tp and rawget(tp, "lines")[i] end }
    end
  end
  local NS = F.load(dir, FILES)
  F.extend(NS.DB, EXTRA)
  local D = NS.DB
  local bItem, bNpc, bObj = D.item, D.npc, D.object
  D.item = function(id, side)
    local r = ITEMS[id]
    if r then return { id = id, name = r.name, class = 12, vendors = {}, drops = r.drops or {}, objects = r.objects or {},
      startsQuest = r.startsQuest } end
    return bItem(id, side)
  end
  D.npc = function(id, side)
    if NPCS[id] then return { id = id, name = NPCS[id], minLevel = 10, maxLevel = 11, rank = 0, flags = 0, spawns = {} } end
    return bNpc(id, side)
  end
  D.object = function(id, side)
    if OBJECTS[id] then return { id = id, name = OBJECTS[id], spawns = {} } end
    return bObj(id, side)
  end
  NS.Model.clearCache()
  client.fire("ADDON_LOADED", "KoboldsCandle")
  client.login()
  client.tick(1)
  client.chat = {}
  return NS, S
end
-- the refresh that follows the log's events (Tips.DELAY = 0.2 s)
local function settle() client.tick(0.3) end

-- show one tooltip of a type: every post call registered for it runs, as the processor would. The tooltip is the
-- game's global `as` ("GameTooltip" unless given; false = no global is it) for the call.
local function show(typeName, data, tip, as)
  tip = tip or tooltip("GameTooltip")
  if as == nil then as = "GameTooltip" end
  local prev = as and rawget(_G, as)
  if as then rawset(_G, as, tip) end
  local v = _G.Enum.TooltipDataType[typeName]
  for _, fn in ipairs(posts[v] or {}) do
    local okC, err = pcall(fn, tip, data)
    ok(okC, "a post call never raises (" .. tostring(err) .. ")")
  end
  if as then rawset(_G, as, prev) end
  return tip.lines, tip
end
local function guid(kind, id) return client.guid(kind, id) end
local function line(lines, i) return lines[i] end
-- the status lines in chat, as /candle tips status printed them (the word was removed by M1-055; Tips.status stays)
local function tipsStatus()
  local N = _G.KoboldsCandleNS
  for _, l in ipairs(N.Tips.status()) do N.print(l) end
end

-- ============================================================ 1. registration and the index
local NS, S = boot()
local Tips, TI = NS.Tips, NS.TipIndex
ok(type(Tips) == "table" and type(TI) == "table", "Tips and TipIndex are set")
eq(Tips.reg.Item, "registered", "the item post call is registered")
eq(Tips.reg.Unit, "registered", "the unit post call is registered")
eq(Tips.reg.Object, "registered", "the object post call is registered")
ok(posts[0] and #posts[0] == 1 and posts[2] and #posts[2] == 1 and posts[33] and #posts[33] == 1 and posts[23] == nil,
  "one post call each for Item, Unit, Object; none for Quest")
ok(Tips.on() == true, "tooltip lines are on by default")

-- ============================================================ 2. an item that is needed
local lines, tip = show("Item", { type = 0, id = 9002 })
eq(#lines, 1, "Prowler Fang: one line")
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "Prowler Fang: the count from the game's objective line")
ok(tip.colour and tip.colour[1] == 1 and math.abs(tip.colour[2] - 0.722) < 1e-9, "the line is in Candle's colour")

-- two held quests of the same name each named apart (Model.taggedName); the ready one (703) gives no line
lines = show("Item", { type = 0, id = 9001 })
eq(#lines, 2, "Ruby Tusk: two lines (703 is ready to hand in: none)")
ok(lines[1] and lines[2] and lines[1]:find("^Needed for Gather Tusks") and lines[2]:find("^Needed for Gather Tusks")
  and lines[1] ~= lines[2], "same-named quests are told apart (" .. tostring(lines[1]) .. " | " .. tostring(lines[2]) .. ")")
ok((lines[1] .. lines[2]):find("3 / 10", 1, true) and (lines[1] .. lines[2]):find("0 / 4", 1, true),
  "each with its own count")
for _, l in ipairs(lines) do ok(not l:find("Ready Tusks", 1, true), "the quest ready to hand in has no line") end

-- the count from the bags when the game gives no objective line
lines = show("Item", { type = 0, id = 9008 })
eq(line(lines, 1), "Needed for Pelts For Coats 2 / 6", "Wolf Pelt: the count from the bags")

-- an item nothing needs: nothing added
lines = show("Item", { type = 0, id = 4242 })
eq(#lines, 0, "an item no held quest needs: nothing")

-- ============================================================ 3. an item that starts a quest
lines = show("Item", { type = 0, id = 9005 })
eq(line(lines, 1), "Starts Follow The Map", "Torn Map: Starts")
lines = show("Item", { type = 0, id = 9006 })
eq(#lines, 0, "an item that starts a quest already done: nothing")
lines = show("Item", { type = 0, id = 9007 })
eq(line(lines, 1), "Starts Sealed Business (not yet)", "an item that starts a quest for later: (not yet)")
lines = show("Item", { type = 0, id = 9009 })
eq(#lines, 1, "an item that starts a quest already held: only the Needed line")
eq(line(lines, 1), "Needed for Later Errand 0 / 2", "and that line")
lines = show("Item", { type = 0, id = 9004 })
eq(#lines, 2, "needed and starts: two lines")
eq(line(lines, 1), "Needed for Letter Errand 0 / 1", "held quests first")
eq(line(lines, 2), "Starts Read The Letter", "then Starts")

-- ============================================================ 4. the four-line cap and the order
lines = show("Item", { type = 0, id = 9003 })
eq(#lines, 4, "five held quests and a Starts: four lines")
eq(line(lines, 1), "Needed for Token A 0 / 1", "the cap: first by name")
eq(line(lines, 2), "Needed for Token B 0 / 1", "the cap: second")
eq(line(lines, 3), "Needed for Token C 0 / 1", "the cap: third")
eq(line(lines, 4), "and 3 more", "the cap: the last line says how many more")
local four = TI.lines(Tips.index(), "item", 9003, NS.env(), nil, 6)
eq(#four, 6, "with room for six every line shows")
eq(four[6], "Starts Token Reward", "and Starts comes after the held quests")

-- ============================================================ 5. a mob: objective, finished objective, drops
lines = show("Unit", { type = 2, guid = guid("Creature", 9103) })
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "a mob that is an objective (id from the data's GUID)")
eq(Tips.stats.unit.data, 1, "the id came from the data's GUID")
lines = show("Unit", { type = 2, guid = guid("Creature", 9101) })
eq(#lines, 0, "a mob whose kill objective is finished: nothing")
lines = show("Unit", { type = 2, guid = guid("Creature", 9102) })
eq(line(lines, 1), "Needed for Hunt Prowlers: drops Prowler Fang 2 / 5", "a mob that drops a needed item")

-- the id from the unit's GUID when the data has none: GetUnit first, then mouseover
S.units = { party1 = guid("Creature", 9103) }
lines = show("Unit", { type = 2 }, tooltip("GameTooltip", { unit = { "Brute", "party1" } }))
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "id from GetUnit's unit")
eq(Tips.stats.unit.getUnit, 1, "counted as GetUnit")
S.mouseover = guid("Creature", 9102)
lines = show("Unit", { type = 2 })
eq(line(lines, 1), "Needed for Hunt Prowlers: drops Prowler Fang 2 / 5", "id from UnitGUID(\"mouseover\")")
eq(Tips.stats.unit.mouseover, 1, "counted as mouseover")
S.mouseover = nil
lines = show("Unit", { type = 2 })
eq(#lines, 0, "no GUID anywhere: nothing")
eq(Tips.stats.unit.none, 1, "counted as no GUID")
lines = show("Unit", { type = 2, guid = "Player-1-0000ABCD" })
eq(#lines, 0, "a player: nothing")
lines = show("Unit", { type = 2, guid = "Pet-0-1-0-1-9103-0000000001" })
eq(#lines, 0, "a pet, even with an objective's creature id: nothing")
eq(Tips.stats.unit.notCreature, 2, "the player and the pet counted as not a creature")
eq(Tips.lastGuidKind, "Pet", "the last GUID's kind is remembered for the status")
lines = show("Unit", { type = 2, guid = "Creature-0-1-0-1" })
eq(#lines, 0, "a GUID without a sixth field: nothing")
lines = show("Unit", { type = 2, guid = guid("Vehicle", 9103) })
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "a vehicle's GUID is a creature")

-- ============================================================ 6. an object
lines = show("Object", { type = 33, id = 9201 })
eq(line(lines, 1), "Needed for Open Crates 1 / 3", "an object that is an objective (id from the data)")
lines = show("Object", { type = 33, guid = guid("GameObject", 9202) })
eq(line(lines, 1), "Needed for Gather Tusks (level 10): contains Ruby Tusk 3 / 10", "an object that holds a needed item (id from a GUID)")
eq(line(lines, 2), "Needed for Gather Tusks (level 14): contains Ruby Tusk 0 / 4", "and the same-named quest's line, tagged")
eq(Tips.stats.object.data, 1, "object id from the data counted")
eq(Tips.stats.object.guid, 1, "object id from a GUID counted")
lines = show("Object", { type = 33 })
eq(#lines, 0, "an object whose id cannot be read: nothing")
lines = show("Object", { type = 33, guid = guid("Creature", 9201) })
eq(#lines, 0, "an object tooltip with a creature's GUID: nothing")
eq(Tips.stats.object.none, 2, "both counted as not readable")

-- ============================================================ 7. item ids from the link and from GetItem; none
lines = show("Item", { type = 0, hyperlink = "|cffffffff|Hitem:9002::::::::12:::::|h[Prowler Fang]|h|r" })
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "item id from the data's hyperlink")
lines = show("Item", { type = 0 }, tooltip("GameTooltip", { item = { "Prowler Fang", "|Hitem:9002::|h[Prowler Fang]|h" } }))
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "item id from tooltip:GetItem()")
lines = show("Item", { type = 0 })
eq(#lines, 0, "an item whose id cannot be read: nothing")
lines = show("Item", nil)
eq(#lines, 0, "no data at all: nothing")
eq(Tips.stats.item.link, 1, "link counted")
eq(Tips.stats.item.getItem, 1, "GetItem counted")
eq(Tips.stats.item.none, 2, "not readable counted")

-- a forbidden tooltip and something that is not a tooltip
lines = show("Item", { type = 0, id = 9002 }, tooltip("GameTooltip", { forbidden = true }))
eq(#lines, 0, "a forbidden tooltip: nothing added")
local okNT = pcall(function() for _, fn in ipairs(posts[0]) do fn(nil, { id = 9002 }) fn("text", { id = 9002 }) end end)
ok(okNT, "a post call with no tooltip does nothing and does not raise")

-- ============================================================ 8. off and on
client.slash("tips off")
ok(client.said("tooltip lines") ~= nil, "/candle tips off answers")
lines = show("Item", { type = 0, id = 9002 })
eq(#lines, 0, "off: nothing added")
eq(_G.KoboldsCandleDB.settings.tips.on, false, "off is saved (settings.tips.on)")
client.slash("tips on")
lines = show("Item", { type = 0, id = 9002 })
eq(#lines, 1, "on again: the line is back")
_G.KoboldsCandleDB.settings.tips.on = "yes"
ok(Tips.on() == true and _G.KoboldsCandleDB.settings.tips.on == nil, "a bad saved value reads as the default and is removed")

-- ============================================================ 9. the index is rebuilt only when the log changes
local b0 = Tips.stats.builds
for _ = 1, 5 do show("Item", { type = 0, id = 9002 }); show("Unit", { type = 2, guid = guid("Creature", 9103) }) end
eq(Tips.stats.builds, b0, "ten tooltips, the log unchanged: no new index")
client.fire("QUEST_LOG_UPDATE")
settle()
show("Item", { type = 0, id = 9002 })
eq(Tips.stats.builds, b0, "a log update that changes nothing in the log: no new index")
-- progress: the count moves without a new index
S.quests[701].objectives[2] = gameObj("4/5 Prowler Fang", "item", 4, 5)
lines = show("Item", { type = 0, id = 9002 })
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "counts are kept until the log or the bags say something changed")
client.fire("QUEST_LOG_UPDATE")
lines = show("Item", { type = 0, id = 9002 })
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "between the event and its refresh the last counts show (no read in the tooltip)")
settle()
lines = show("Item", { type = 0, id = 9002 })
eq(line(lines, 1), "Needed for Hunt Prowlers 4 / 5", "after QUEST_LOG_UPDATE the new count shows")
eq(Tips.stats.builds, b0, "and still no new index")
S.bags[9008] = 4
client.fire("BAG_UPDATE_DELAYED")
settle()
lines = show("Item", { type = 0, id = 9008 })
eq(line(lines, 1), "Needed for Pelts For Coats 4 / 6", "after BAG_UPDATE_DELAYED the bag count shows")
-- the objective finished: the line goes
-- UNIT_QUEST_LOG_CHANGED alone also brings the new count (MT4)
S.quests[701].objectives[2] = gameObj("3/5 Prowler Fang", "item", 3, 5)
client.fire("UNIT_QUEST_LOG_CHANGED", "player")
settle()
lines = show("Item", { type = 0, id = 9002 })
eq(line(lines, 1), "Needed for Hunt Prowlers 3 / 5", "after UNIT_QUEST_LOG_CHANGED alone the new count shows")
S.quests[701].objectives[2] = gameObj("5/5 Prowler Fang", "item", 5, 5)
client.fire("QUEST_LOG_UPDATE")
settle()
lines = show("Item", { type = 0, id = 9002 })
eq(#lines, 0, "a finished objective: no line")
-- an objective finished moves the env (the log's key holds each objective's done state, 2026-12-14): one build more
eq(Tips.stats.builds, b0 + 1, "an objective finished: the index built once more (a new env)")
b0 = Tips.stats.builds
-- a new quest taken: the index is built again, once
table.insert(S.log, { id = 702, title = "dup", level = 10 })   -- a repeated row changes nothing
table.insert(S.log, { id = 720, title = "Token Reward", level = 10 })
S.quests[720] = { title = "Token Reward", level = 10, objectives = {} }
client.fire("QUEST_ACCEPTED", 720)
client.fire("QUEST_LOG_UPDATE")
settle()
show("Item", { type = 0, id = 9003 })
eq(Tips.stats.builds, b0 + 1, "a quest taken (two events): the index is built once more")
lines = show("Item", { type = 0, id = 9003 })
eq(Tips.stats.builds, b0 + 1, "and not again for the next tooltip")
for _, l in ipairs(lines) do ok(not l:find("Starts", 1, true), "the quest the item starts is now held: no Starts line") end

-- ============================================================ 10. an error inside is swallowed, said once
client.chat = {}
local e1 = show("Item", { type = 0, id = 9001 }, tooltip("GameTooltip", { addErr = true }))
local e2 = show("Item", { type = 0, id = 9001 }, tooltip("GameTooltip", { addErr = true }))
eq(#e1 + #e2, 0, "AddLine failing: nothing added, nothing raised")
local n = 0
for _, l in ipairs(client.chat) do if l:find("tooltip lines: an error", 1, true) then n = n + 1 end end
eq(n, 1, "one chat line for the same error twice")
eq(Tips.stats.errors, 2, "both errors counted")
local realLines = TI.lines
TI.lines = function() error("index broke") end
local e3 = show("Unit", { type = 2, guid = guid("Creature", 9103) })
TI.lines = realLines
eq(#e3, 0, "an error in the index: nothing added, nothing raised")
n = 0
for _, l in ipairs(client.chat) do if l:find("tooltip lines: an error", 1, true) then n = n + 1 end end
eq(n, 2, "a different error: one more chat line")
lines = show("Unit", { type = 2, guid = guid("Creature", 9103) })
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "the next tooltip works again")

-- ============================================================ 11. the status (the probe the owner runs)
client.chat = {}
tipsStatus()
local all = table.concat(client.chat, "\n")
ok(all:find("tooltip lines: on", 1, true), "status: on")
ok(all:find("Item registered; Unit registered; Object registered", 1, true), "status: the post calls registered")
ok(all:find("from the data's GUID", 1, true) and all:find("last GUID kind", 1, true), "status: how creature ids were read")
ok(all:find("index: 18 held quests", 1, true), "status: held quests in the index (" .. tostring(all:match("index: [^;]*")) .. ")")
ok(all:find("built " .. (b0 + 1), 1, true), "status: how often the index was built")
ok(all:find("BAG_UPDATE_DELAYED", 1, true) and all:find("QUEST_LOG_UPDATE", 1, true)
  and all:find("UNIT_QUEST_LOG_CHANGED", 1, true), "status: the events accepted")
ok(all:find("other tooltips seen", 1, true) and all:find("mouseover not used", 1, true), "status: which tooltips were seen")
ok(_G.KoboldsCandleDB.collect.survey == nil, "the status is not saved (collect.survey.tips removed by M1-055)")
client.chat = {}
client.slash("tips status")
ok(client.said("/candle tips: on | off.") ~= nil, "/candle tips status is no longer a word: the usage (M1-055)")
client.chat = {}
client.slash("tips")
ok(client.said("tooltip lines (\"Needed for\", \"Starts\"): on.") ~= nil, "/candle tips alone: the switch")
client.chat = {}
client.slash("tips nonsense")
ok(client.said("/candle tips: on | off.") ~= nil, "an unknown word gives the usage")

-- ============================================================ 12. nothing mutating on the game's tables
eq(#bad, 0, "no call other than AddLine and the getters on any stand-in tooltip, no key written (" .. tostring(bad[1]) .. ")")
local now = {}
for k in pairs(_G.TooltipDataProcessor) do now[#now + 1] = k end
eq(#now, #procKeys, "no key added to TooltipDataProcessor")
ok(#(_G.GameTooltip.lines) == 0, "the global GameTooltip was not touched (every tooltip shown here was the test's own)")
local src = io.open(dir .. "/Tips.lua", "r"):read("*a") .. io.open(dir .. "/TipIndex.lua", "r"):read("*a")
for _, name in ipairs({ "SetScript", "ClearLines", "SetText", "Show%(", "Hide%(", "SetOwner", "hooksecurefunc", "HookScript",
  "SetPoint", "AddDoubleLine" }) do
  ok(not src:find(name), "the source calls no " .. name)
end
ok(not io.open(dir .. "/TipIndex.lua", "r"):read("*a"):find("_G", 1, true), "TipIndex.lua reads no global (logic file)")

-- ============================================================ 13. the client without the parts
NS, S = boot({ noProc = true })
ok(NS.Tips.reg.Item:find("missing", 1, true) ~= nil, "no TooltipDataProcessor: said missing")
client.chat = {}
tipsStatus()
ok(client.said("missing (no TooltipDataProcessor.AddTooltipPostCall)") ~= nil, "status names the missing processor")
NS, S = boot({ noEnum = true })
ok(NS.Tips.reg.Unit:find("no Enum.TooltipDataType.Unit", 1, true) ~= nil, "no Enum: said missing")
ok(next(posts) == nil, "nothing registered without the Enum")
NS, S = boot({ refuse = 2 })
ok(NS.Tips.reg.Unit:find("^refused") ~= nil and NS.Tips.reg.Item == "registered", "a refused type is named; the others work")
lines = show("Item", { type = 0, id = 9002 })
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "items still get their lines")
-- the log not known (no log call): an empty index, nothing added
NS, S = boot()
client.without("C_QuestLog.GetNumQuestLogEntries")
NS.Game.invalidate("log")
NS.Game.changed()
client.fire("QUEST_LOG_UPDATE")
settle()
lines = show("Item", { type = 0, id = 9002 })
eq(#lines, 0, "no quest log from the client: nothing added")
-- a held quest the data lacks is skipped
NS, S = boot()
table.insert(S.log, { id = 99999, title = "Not In Data", level = 10 })
client.fire("QUEST_ACCEPTED", 99999)
settle()
lines = show("Item", { type = 0, id = 9002 })
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "a held quest the data lacks changes nothing else")
eq(#bad, 0, "nothing mutating in the second half either (" .. tostring(bad[1]) .. ")")

-- ============================================================ 14. which tooltips get lines (review MT3)
NS, S = boot()
Tips, TI = NS.Tips, NS.TipIndex
lines = show("Item", { type = 0, id = 9002 }, tooltip("OtherAddonScanTooltip"), false)
eq(#lines, 0, "another addon's scan tooltip (no global of the game's names): nothing")
lines = show("Item", { type = 0, id = 9002 }, tooltip("OtherAddonScanTooltip"), "OtherAddonScanTooltip")
eq(#lines, 0, "another addon's scan tooltip, a global of its own name: nothing")
lines = show("Item", { type = 0, id = 9002 }, tooltip("KoboldsCandleSurveyTip"), "KoboldsCandleSurveyTip")
eq(#lines, 0, "Candle's own survey tooltip: nothing")
lines = show("Item", { type = 0, id = 9002 }, tooltip("GameTooltip"), false)
eq(#lines, 0, "a tooltip whose GetName says GameTooltip but that is not the global GameTooltip: nothing (identity)")
eq(Tips.stats.tips.other, 4, "the four counted as other tooltips")
lines = show("Item", { type = 0, id = 9002 }, tooltip("ItemRefTooltip"), "ItemRefTooltip")
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "the link tooltip (ItemRefTooltip) gets the lines")
lines = show("Item", { type = 0, id = 9002 }, tooltip("ShoppingTooltip1"), "ShoppingTooltip1")
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "a comparison tooltip (ShoppingTooltip1) gets the lines")
ok(Tips.stats.tips.ref == 1 and Tips.stats.tips.compare == 1, "counted as link and comparison")
-- the unit under the mouse only for the game's main tooltip about that unit
S.mouseover = guid("Creature", 9103)
lines = show("Unit", { type = 2 }, tooltip("ItemRefTooltip"), "ItemRefTooltip")
eq(#lines, 0, "a unit tooltip with no id that is not the main one: the mouseover is not used")
lines = show("Unit", { type = 2 }, tooltip("OtherAddonScanTooltip"), "OtherAddonScanTooltip")
eq(#lines, 0, "another addon's unit tooltip with no id: the mouseover is not used")
S.units = {}
S.same = { target = true }
_G.UnitIsUnit = function(a, b) return b == "mouseover" and S.same[a] == true end
lines = show("Unit", { type = 2 }, tooltip("GameTooltip", { unit = { "Somebody", "party2" } }))
eq(#lines, 0, "the main tooltip about another unit (no GUID for it): the mouseover is not used")
eq(Tips.stats.unit.notMouseover, 2, "the link tooltip and the main one about another unit counted as mouseover not used")
eq(Tips.stats.tips.other, 5, "the other addon's unit tooltip counted as another tooltip, before any id is read")
lines = show("Unit", { type = 2 }, tooltip("GameTooltip", { unit = { "Brute", "target" } }))
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "the main tooltip whose own unit is the mouseover unit: the mouseover's GUID")
lines = show("Unit", { type = 2 })
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "the main tooltip with no unit of its own: the mouseover's GUID")

-- ============================================================ 15. the id precedence can fail (review MT4)
S.mouseover = guid("Creature", 9102)          -- the cursor is on a Prowler Alpha (a "drops" line)
lines = show("Unit", { type = 2, guid = guid("Creature", 9103) })
eq(#lines, 1, "the data's GUID beats the mouseover: one line")
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "the data's GUID beats the mouseover: the Brute's line")
S.units = { party1 = guid("Creature", 9103) }
lines = show("Unit", { type = 2 }, tooltip("GameTooltip", { unit = { "Brute", "party1" } }))
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "GetUnit's unit beats the mouseover")
S.mouseover = nil
-- a kill and an item objective with one id: each line takes its own kind's count, the direct line first
lines = show("Unit", { type = 2, guid = guid("Creature", 9111) })
eq(#lines, 2, "a mob that is an objective and drops another: two lines")
eq(line(lines, 1), "Needed for Two Things 1 / 3", "the kill line first, with the kill's count")
eq(line(lines, 2), "Needed for Two Things: drops Thing Pelt 4 / 7", "then the drops line, with the item's count")
lines = show("Item", { type = 0, id = 9111 })
eq(line(lines, 1), "Needed for Two Things 4 / 7", "the item of that id: the item's count")
-- data.id must be a number above 0
for _, bogus in ipairs({ "9002", 0, -9002 }) do
  lines = show("Item", { type = 0, id = bogus })
  eq(#lines, 0, "a data.id of " .. tostring(bogus) .. " (" .. type(bogus) .. ") is not taken")
end
-- "Starts" said for an item, then the quest taken: the line is gone after the index is rebuilt
lines = show("Item", { type = 0, id = 9005 })
eq(#lines, 1, "Torn Map alone: one line")
eq(line(lines, 1), "Starts Follow The Map", "Torn Map alone: Starts")
table.insert(S.log, { id = 722, title = "Follow The Map", level = 10 })
S.quests[722] = { title = "Follow The Map", level = 10, objectives = {} }
client.fire("QUEST_ACCEPTED", 722)
settle()
lines = show("Item", { type = 0, id = 9005 })
eq(#lines, 0, "the quest the item starts is now held: no Starts line (the memo went with the old index)")

-- ============================================================ 16. no "? / 8" (review MT11)
lines = show("Unit", { type = 2, guid = guid("Creature", 9110) })
eq(line(lines, 1), "Needed for No Lines Kill: 8", "a held kill quest the game gives no lines for: the need alone")
ok(not tostring(lines[1]):find("?", 1, true), "and no question mark")
local crafted = TI.lines(Tips.index(), "npc", 9111, NS.env(), function(q)
  if q == 731 then return { { kind = "kill", id = 9111, need = 3, text = "? / 3", source = "data" },
    { kind = "collect", id = 9111, item = 9111, need = 7, text = "? / 7", source = "data" } } end
end)
eq(crafted[1], "Needed for Two Things: 3", "the data's count alone: the need, direct line")
eq(crafted[2], "Needed for Two Things: drops Thing Pelt (7)", "the data's count alone: the need, drops line")
local bagsC = TI.lines(Tips.index(), "item", 9111, NS.env(), function(q)
  if q == 731 then return { { kind = "collect", id = 9111, item = 9111, need = 7, have = 2, text = "2 / 7", source = "bags" } } end
end)
eq(bagsC[1], "Needed for Two Things 2 / 7", "a count from the bags is said as a count")

-- ============================================================ 17. once per showing (review MT12)
local tp = tooltip("GameTooltip")
show("Item", { type = 0, id = 9002 }, tp)
show("Item", { type = 0, id = 9002 }, tp)
eq(#tp.lines, 1, "two post calls on one tooltip not cleared between them: the line once")
eq(Tips.stats.again, 1, "the second counted as already there")
show("Item", { type = 0, id = 9005 }, tp)
eq(#tp.lines, 1, "a second thing on the same showing (not cleared): nothing more")
tp.lines = {}                                -- the game cleared it
show("Item", { type = 0, id = 9002 }, tp)
eq(#tp.lines, 1, "cleared and shown again: the line again")
tp = tooltip("GameTooltip")
tp.lines = { "Prowler Fang", "Quest Item" }
show("Item", { type = 0, id = 9002 }, tp)
table.insert(tp.lines, "Another addon's line")
show("Item", { type = 0, id = 9002 }, tp)
eq(#tp.lines, 4, "the game's lines, ours, another addon's after: a second call adds nothing")
eq(tp.lines[3], "Needed for Hunt Prowlers 2 / 5", "ours after the game's own")
tp.lines = { "Prowler Fang", "Quest Item", "Something else" }   -- cleared and refilled, as many lines as ours ended at
show("Item", { type = 0, id = 9002 }, tp)
eq(#tp.lines, 4, "refilled with other text where ours stood: ours again (the text is read back)")
tp = tooltip("GameTooltip", { noName = true })
show("Item", { type = 0, id = 9002 }, tp)
show("Item", { type = 0, id = 9002 }, tp)
eq(#tp.lines, 1, "a tooltip whose lines cannot be read by name: the line count decides, once")
tp = tooltip("GameTooltip", { noNumLines = true })
show("Item", { type = 0, id = 9002 }, tp)
show("Item", { type = 0, id = 9002 }, tp)
eq(#tp.lines, 2, "a tooltip without NumLines cannot be checked: the lines each time (the known limit)")

-- ============================================================ 18. nothing heavy inside a tooltip call (review MT13)
local calls = 0
local undo = {}
local function counting(t, k)
  local f = t[k]
  if type(f) ~= "function" then return end
  undo[#undo + 1] = { t, k, f }
  t[k] = function(...) calls = calls + 1 return f(...) end
end
counting(NS, "env") counting(NS, "envVersion") counting(NS.View, "objectives") counting(NS.TipIndex, "build")
for k, v in pairs(_G.C_QuestLog) do if type(v) == "function" then counting(_G.C_QuestLog, k) end end
for _, g in ipairs({ "GetNumQuestLogEntries", "GetQuestLogTitle", "UnitLevel", "GetQuestLogLeaderBoard", "GetItemCount" }) do
  if type(rawget(_G, g)) == "function" then counting(_G, g) end
end
counting(_G.C_Item, "GetItemCount")
S.quests[706].objectives[1] = gameObj("2/4 Brute slain", "monster", 2, 4)
client.fire("QUEST_LOG_UPDATE")
calls = 0
lines = show("Unit", { type = 2, guid = guid("Creature", 9103) })
eq(calls, 0, "the first unit tooltip after QUEST_LOG_UPDATE: no env, no index, no game call")
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "and the counts of the refresh before")
settle()
ok(calls > 0, "the refresh after the event read the log (" .. calls .. " calls)")
calls = 0
lines = show("Unit", { type = 2, guid = guid("Creature", 9103) })
eq(calls, 0, "the tooltip after the refresh: no call either")
eq(line(lines, 1), "Needed for Slay Brutes 2 / 4", "and the new count")
local r0, b1 = Tips.stats.refreshes, Tips.stats.builds
for _ = 1, 5 do client.fire("QUEST_LOG_UPDATE") client.fire("BAG_UPDATE_DELAYED") client.fire("UNIT_QUEST_LOG_CHANGED", "player") end
settle()
eq(Tips.stats.refreshes, r0 + 1, "fifteen events in a burst: one refresh")
eq(Tips.stats.builds, b1, "and no new index (the log is the same)")
-- a quest taken: the index is built at the refresh, never in a tooltip
table.insert(S.log, { id = 721, title = "Read The Letter", level = 10 })
S.quests[721] = { title = "Read The Letter", level = 10, objectives = {} }
client.fire("QUEST_ACCEPTED", 721)
calls = 0
show("Item", { type = 0, id = 9004 })
eq(calls, 0, "a quest taken, the tooltip before the refresh: no call")
settle()
eq(Tips.stats.builds, b1 + 1, "the refresh built the index")
-- no refresh has run at all: the tooltip asks for one and reads nothing
Tips.resetForTests()
calls = 0
lines = show("Item", { type = 0, id = 9002 })
eq(#lines, 0, "before the first refresh: nothing added")
eq(calls, 0, "and nothing read")
settle()
lines = show("Item", { type = 0, id = 9002 })
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "after the refresh it asked for: the line")
for i = #undo, 1, -1 do undo[i][1][undo[i][2]] = undo[i][3] end
eq(#bad, 0, "nothing mutating in the new sections (" .. tostring(bad[1]) .. ")")

-- ============================================================ 19. why no line: the status settles it (wave B)
NS, S = boot()
Tips, TI = NS.Tips, NS.TipIndex
local function status()
  client.chat = {}
  tipsStatus()
  return table.concat(client.chat, "\n")
end
local function has(all, text, what) ok(all:find(text, 1, true) ~= nil, what .. " (wanted: " .. text .. ")") end
-- before any refresh: the reason is "no index yet"
Tips.resetForTests()
show("Item", { type = 0, id = 9002 })
eq(Tips.stats.early.noIndex, 1, "a tooltip before the first refresh is counted as no index yet")
settle()
-- in the index with lines; in the index, ready; in the index, done; not in the index
show("Item", { type = 0, id = 9002 })
show("Item", { type = 0, id = 9010 })
show("Unit", { type = 2, guid = guid("Creature", 9101) })
show("Item", { type = 0, id = 4242 })
show("Unit", { type = 2, guid = "Player-1-0000ABCD" })
show("Unit", { type = 2, guid = "Pet-0-1-0-1-77-0000000001" })
local sv = Tips.stats.seen
eq(sv.item.n, 3, "three item ids looked up after the refresh (the one before it is an early return)")
eq(sv.item.inIndex, 2, "two in the index")
eq(sv.item.lines, 1, "one with lines")
eq(sv.item.nothing, 1, "one with nothing left")
eq(sv.item.ready, 1, "and that one because its quest is ready")
eq(sv.npc.done, 1, "the Prowler: nothing left because its objective is done")
local all = status()
has(all, "held quests: 17 (15 active, 2 ready to hand in", "status: held quests by state")
has(all, "items 3 (in the index 2: with lines 1, nothing left 1 [ready 1, done 0])", "status: items looked up")
has(all, "creatures 1 (in the index 1: with lines 0, nothing left 1 [ready 0, done 1])", "status: creatures looked up")
has(all, "no line because: no index yet 1, no character data 0, nothing for that id 3", "status: the early returns")
has(all, "GUID kinds seen: Creature 1, Pet 1, Player 1.", "status: the GUID kinds")
has(all, "last items: 4242: not in the index; 9010 Ready Thing: in the index, its quest is ready to hand in; "
  .. "9002 Prowler Fang: 1 line; 9002 Prowler Fang: no index yet.", "status: the last items, newest first, with names")
has(all, "last creatures: 9101 Prowler: in the index, the objective is done.", "status: the last creature")
has(all, "try these items: 9001 Ruby Tusk (Needed for Gather Tusks", "status: items to hover on purpose")
ok(not all:match("try these items:[^\n]*9010"), "an item whose quest is ready is not offered to hover")
has(all, "try these creatures: 9102 Prowler Alpha (Needed for Hunt Prowlers: drops Prowler Fang 2 / 5)", "status: creatures to hover")
ok(not all:match("try these creatures:[^\n]*9101 "), "a creature whose objective is done is not offered")
has(all, "try these objects: 9201 Supply Crate (Needed for Open Crates 1 / 3)", "status: objects to hover")
-- the ring keeps five, newest first, and never grows
for id = 5001, 5008 do show("Item", { type = 0, id = id }) end
local r = Tips.stats.recent.item
eq(r.n, 5, "the ring of last items holds five")
local slots = 0
for k in pairs(r) do if type(k) == "number" then slots = slots + 1 end end
eq(slots, 5, "and has five slots after eight more tooltips")
all = status()
has(all, "last items: 5008: not in the index; 5007: not in the index; 5006: not in the index; 5005: not in the index; "
  .. "5004: not in the index.", "the last five, newest first")
local kinds = Tips.stats.kinds
for i = 1, 12 do show("Unit", { type = 2, guid = "Kind" .. string.char(64 + i) .. "-0-1-0-1-77-01" }) end
local nk = 0
for _ in pairs(kinds) do nk = nk + 1 end
ok(nk <= 9, "GUID kinds are capped (" .. nk .. ")")
ok(kinds.other and kinds.other > 0, "the kinds past the cap count as other")

-- ============================================================ 20. objects by name (wave B)
NS, S = boot()
Tips, TI = NS.Tips, NS.TipIndex
eq(TI.fold("  |cffffd200Supply   CRATE|r  "), "supply crate", "fold: colour codes, case, spaces")
eq(TI.fold("   "), nil, "fold: nothing left is nil")
local idx = Tips.index()
ok(idx.objectNames["supply crate"] and idx.objectNames["supply crate"][1] == 9201, "the index has the needed objects by name")
ok(idx.objectNames["tusk pile"] and #idx.objectNames["tusk pile"] == 2, "a name two needed objects share lists both")
ok(idx.objectNames["lonely chest"] == nil, "an object no held quest needs is not in the names")
-- the data's first line
lines = show("Object", { type = 33, lines = { { leftText = "Supply Crate", leftColor = {} }, { leftText = "Quest" } } })
eq(line(lines, 1), "Needed for Open Crates 1 / 3", "an object without an id, matched by its data's first line")
-- the tooltip's own first line, colour codes and spaces folded away
local tpo = tooltip("GameTooltip")
tpo.lines = { " |cffffffffsupply crate|r " }
lines = show("Object", { type = 33 }, tpo)
eq(lines[2], "Needed for Open Crates 1 / 3", "matched by the tooltip's first line (folded)")
-- two objects of one name: their lines once
lines = show("Object", { type = 33, lines = { { leftText = "Tusk Pile" } } })
eq(#lines, 2, "Tusk Pile (two objects of that name): the two quests' lines, each once")
ok(lines[1]:find("contains Ruby Tusk 3 / 10", 1, true) and lines[2]:find("contains Ruby Tusk 0 / 4", 1, true),
  "and the counts")
lines = show("Object", { type = 33, lines = { { leftText = "Lonely Chest" } } })
eq(#lines, 0, "a name no needed object has: nothing")
lines = show("Object", { type = 33, foo = "x" })
eq(#lines, 0, "no first line at all: nothing")
eq(Tips.stats.byName.tried, 5, "five objects looked up by name")
eq(Tips.stats.byName.matched, 3, "three matched")
eq(Tips.stats.byName.noText, 1, "one had no first line")
-- never by name for items or creatures
local tpi = tooltip("GameTooltip")
tpi.lines = { "Supply Crate" }
lines = show("Item", { type = 0, lines = { { leftText = "Ruby Tusk" } } }, tpi)
eq(#lines, 1, "an item with no id is never matched by name (only its own first line there)")
local tpu = tooltip("GameTooltip")
tpu.lines = { "Brute" }
lines = show("Unit", { type = 2, lines = { { leftText = "Brute" } } }, tpu)
eq(#lines, 1, "a creature with no GUID is never matched by name")
all = status()
has(all, "objects by name: 2 names in the index; looked up 5, no first line 1, matched 3, with lines 3.",
  "status: objects by name")
has(all, "object tooltip 1: first line none; no first line read; data keys: foo(string), type(number).",
  "status: the newest object tooltip's keys and first line")
has(all, "object tooltip 2: first line \"Lonely Chest\" (from data.lines); no needed object has that name; data keys: lines(table), type(number).",
  "status: the one before")
has(all, "object tooltip 3: first line \"Tusk Pile\" (from data.lines); lines added;", "status: three kept")
ok(not all:find("object tooltip 4", 1, true), "only the last three object tooltips")
has(all, "last objects: \"Lonely Chest\": no needed object has that name; \"Tusk Pile\": 2 lines;", "status: the last objects by name")

-- ============================================================ 21. the wave B review fixes (K8 to K11)
-- K10: TipIndex.fold takes out every escape a name can carry and keeps what is shown
local NB = "\194\160"
local FOLD = {
  { "|cffffd200Supply Crate|r", "supply crate", "a colour code" },
  { "|cnIQ_COLOR:Supply Crate|r", "supply crate", "a named colour (|cnNAME:)" },
  { "|cnWHITE_FONT_COLOR:Supply Crate", "supply crate", "a named colour without its |r" },
  { "|A:Atlas-Thing:16:16|aSupply Crate", "supply crate", "an atlas escape" },
  { "|Tinterface\\icons\\x:0|tSupply Crate", "supply crate", "a texture escape" },
  { "|Hitem:9002::|h[Prowler Fang]|h", "[prowler fang]", "a link: its visible text kept" },
  { "|cff1eff00|Hitem:9002|hTusk Pile|h|r", "tusk pile", "a coloured link" },
  { "Supply" .. NB .. "Crate", "supply crate", "a non-breaking space" },
  { " Supply" .. NB .. NB .. "  Crate" .. NB, "supply crate", "runs of spaces, non-breaking ones among them" },
  { "Bob||r Crate", "bob|r crate", "an escaped bar before r stays text" },
  { "a|||cffffffffb|r", "a|b", "an escaped bar, then a colour code" },
  { "Odd || Pipe", "odd | pipe", "an escaped bar alone" },
  { "|r", nil, "an escape and nothing else" },
  { "", nil, "the empty string" },
}
for _, c in ipairs(FOLD) do
  eq(TI.fold(c[1]), c[2], "fold: " .. c[3])
end
eq(TI.fold(nil), nil, "fold: nil")
eq(TI.fold(7), nil, "fold: a number")
lines = show("Object", { type = 33, lines = { { leftText = "|cnWHITE_FONT_COLOR:Supply" .. NB .. "Crate|r" } } })
eq(line(lines, 1), "Needed for Open Crates 1 / 3", "an object whose first line has a named colour and a non-breaking space")

-- K8: the data's keys are walked only for a probe that is kept and differs from the newest one
NS, S = boot()
Tips, TI = NS.Tips, NS.TipIndex
for _ = 1, 10 do show("Object", { type = 33, lines = { { leftText = "Lonely Chest" } } }) end
eq(Tips.stats.probeWalks, 1, "ten tooltips of one object without an id: its keys walked once")
eq(Tips.stats.objProbe.n, 1, "and one probe kept")
show("Object", { type = 33, lines = { { leftText = "Tusk Pile" } } })
show("Object", { type = 33, lines = { { leftText = "Lonely Chest" } } })
eq(Tips.stats.probeWalks, 3, "another first line, then the first again: walked each time it differs from the newest")
eq(Tips.stats.byName.tried, 12, "every one of them still looked up by name")
all = status()
has(all, "object tooltip 3: first line \"Lonely Chest\" (from data.lines); no needed object has that name; data keys: lines(table), type(number); 9 more like it.",
  "status: the repeats of one probe are counted, not walked")
-- K8: the distinct error texts kept to say once are capped
client.chat = {}
local nErr = 0
TI.lines = function() nErr = nErr + 1 error("index broke " .. nErr, 0) end
for _ = 1, 25 do show("Unit", { type = 2, guid = guid("Creature", 9103) }) end
TI.lines = realLines
local said = 0
for _, l in ipairs(client.chat) do if l:find("tooltip lines: an error", 1, true) then said = said + 1 end end
eq(said, Tips.SAID_MAX, "25 distinct errors: " .. Tips.SAID_MAX .. " said in chat")
eq(Tips.stats.unsaid, 25 - Tips.SAID_MAX, "the rest counted, not kept")
eq(Tips.stats.errors, 25, "every error counted")
all = status()
has(all, "errors 25 (5 not said in chat: more than 20 kinds)", "status: the errors past the cap")
lines = show("Unit", { type = 2, guid = guid("Creature", 9103) })
eq(line(lines, 1), "Needed for Slay Brutes 1 / 4", "after the cap the tooltips work")

-- K9: a refresh that found no character data is said as such, not as "no index yet"
NS, S = boot()
Tips, TI = NS.Tips, NS.TipIndex
local realEnv = NS.env
NS.env = function() return nil end
Tips.refresh()
lines = show("Item", { type = 0, id = 9002 })
eq(#lines, 0, "no character data: nothing added")
eq(Tips.stats.early.noEnv, 1, "counted as no character data")
eq(Tips.stats.early.noIndex, 0, "and not as no index yet")
all = status()
has(all, "no line because: no index yet 0, no character data 1,", "status: no character data")
has(all, "last items: 9002 Prowler Fang: no character data yet.", "status: the last item's reason")
NS.env = realEnv
settle()
Tips.refresh()
lines = show("Item", { type = 0, id = 9002 })
eq(line(lines, 1), "Needed for Hunt Prowlers 2 / 5", "the data back: the line")
Tips.resetForTests()
show("Item", { type = 0, id = 9002 })
eq(Tips.stats.early.noIndex, 1, "before any refresh: still no index yet")
eq(Tips.stats.early.noEnv, 0, "not no character data")

-- K11: a tooltip whose lines cannot be read by name: more than the line count decides
settle()
tp = tooltip("GameTooltip", { noName = true })
tp.lines = { "Prowler Fang" }
show("Item", { type = 0, id = 9002, lines = { { leftText = "Prowler Fang" } } }, tp)
eq(#tp.lines, 2, "unnamed tooltip: the line")
tp.lines = { "Odd Letter", "A line" }               -- cleared and refilled with another item, as many lines as before
show("Item", { type = 0, id = 9004, lines = { { leftText = "Odd Letter" } } }, tp)
eq(#tp.lines, 4, "another item with the same line count: its lines are added")
eq(tp.lines[3], "Needed for Letter Errand 0 / 1", "and they are the new item's")
show("Item", { type = 0, id = 9004, lines = { { leftText = "Odd Letter" } } }, tp)
eq(#tp.lines, 4, "the same item again, not cleared: no duplicate")
tp.lines = { "x", "y" }                             -- refilled, no data lines, another id, the same count
show("Item", { type = 0, id = 9005 }, tp)
show("Item", { type = 0, id = 9005 }, tp)
eq(#tp.lines, 3, "no data lines, cleared and refilled: the line, once")
eq(tp.lines[3], "Starts Follow The Map", "and it is that item's")
show("Item", { type = 0, id = 9002 }, tp)
eq(#tp.lines, 4, "without the data's first line another id with the same count decides: its line is added")
eq(tp.lines[4], "Needed for Hunt Prowlers 2 / 5", "the other id's line")
tp = tooltip("GameTooltip", { noName = true })
tp.lines = { "Prowler Fang" }
show("Item", { type = 0, id = 9002, lines = { { leftText = "Prowler Fang" } } }, tp)
tp.lines = { "Prowler Fang (link)", "Quest Item" }   -- the same id on another tooltip showing, the same count
show("Item", { type = 0, id = 9002, lines = { { leftText = "Prowler Fang (link)" } } }, tp)
eq(#tp.lines, 3, "the same id, the same count, another first line in the data: the line is added")
eq(#bad, 0, "nothing mutating in section 21 (" .. tostring(bad[1]) .. ")")
t.done("tips_mock")
