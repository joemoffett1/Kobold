-- KoboldDB_Collect/Recorders.lua: what reads the game and writes the readings. One function per recorder; each
-- is called by Collect.lua from an event or the tick, inside pcall. The shapes written are in notes/collect.md.
-- It only looks: no call here buys, sells, trains, accepts or completes anything. The one thing it touches is the
-- trainer window's three list filters, for the moment of a reading, put back at once (as Shiny's reader does).
--
--   Rec.vendor()  Rec.trainer()                         the open vendor / trainer window
--   Rec.questWindow(event)  Rec.gossip()  Rec.greeting()  Rec.book()  Rec.speech(kind, text, npcName, target, guid)
--   Rec.sweepStart("npcs", ids, again)  Rec.sweepStop(name)  Rec.sweepStep()  Rec.sweepStatus(name)   the NPC sweep
--   stage F (P3-032): Rec.loot()  Rec.kill(guid)  Rec.sight(unit)  Rec.cast(unit, spell)  Rec.created(chat line)
--   Rec.trailStart(quest)  Rec.trailTurnedIn(quest)  Rec.trailing()

local K = KoboldDB
if type(K) ~= "table" then return end
local C = K.Collect
if type(C) ~= "table" then return end
local Store, Scrub, Game = C.Store, C.Scrub, C.Game
if type(Store) ~= "table" or type(Scrub) ~= "table" or type(Game) ~= "table" then return end
local Rec = {}
C.Rec = Rec

local call, clean = Game.call, Store.clean

local function num(v)
  if type(v) ~= "number" then return "" end
  return clean(v)
end

-- One field of a "|" line: colour codes out, separators and line breaks to spaces.
local function field(v)
  if v == nil then return "" end
  if type(v) ~= "string" then return clean(v) end
  v = v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", " ")
  return clean(v)
end

-- A link the game hands out ("|cnIQ1:|Hitem:5527::::::::39:1486:..|h[Goblin Deviled Clams]|h|r" on this client)
-- holds the READER'S level and spec among its numbers. Only what it points at is kept: "item:5527".
local function linkField(v)
  if type(v) ~= "string" then return "" end
  local kind, id = v:match("|H(%a+):(%d+)")
  if kind then return kind .. ":" .. id end
  return field(v)
end

-- ---- the scrubber for the character logged in -----------------------------------------------------------------

local scrubbers, scrubberCount = {}, 0

---scrub(text) -> text ready to store (a doubtful one starts with "? "), or nil while the game has not named the
---character: then no text may be recorded.
---more = a list of more names to take out (for what an NPC says: the group's names and who the line is aimed at).
---nameOnly = true: the class and race words stay (an item tooltip states them as facts: "Classes: Warrior").
function Rec.scrubber(more, nameOnly)
  local who = Game.who()
  if #who.names == 0 then return nil end
  if type(more) == "table" then
    for _, name in ipairs(more) do
      if type(name) == "string" and name ~= "" then who.names[#who.names + 1] = name end
    end
  end
  if nameOnly then who.classes, who.races = {}, {} end
  local key = table.concat(who.names, "\1") .. "\2" .. table.concat(who.classes, "\1") .. "\2" .. table.concat(who.races, "\1")
  local fn = scrubbers[key]
  if fn == nil then
    local make = Scrub.make(who)
    fn = make and function(text)
      if type(text) ~= "string" or text == "" then return nil end
      local out, doubtful = make(text)
      return doubtful and ("? " .. out) or out
    end or false
    if scrubberCount >= 20 then scrubbers, scrubberCount = {}, 0 end   -- groups change: never a growing pile
    scrubbers[key] = fn
    scrubberCount = scrubberCount + 1
  end
  return fn or nil
end

-- ---- the NPC in front ------------------------------------------------------------------------------------------

-- Note who the window belongs to: its name and place.
local function noteNpc(key, name)
  if not key then return end
  local sub = call("GetSubZoneText")
  Store.put("npc", key, table.concat({ field(name), Game.place(), field(sub), "w" }, ";") .. Store.tail())
end

-- ---- vendors ---------------------------------------------------------------------------------------------------

---The open vendor window: one "item|price|stack|stock|cost" line per item, as the window shows them.
function Rec.vendor()
  local key, kind, id, name = Game.npc()
  if not id or kind ~= "n" then return false end
  local n = call("GetMerchantNumItems")
  if type(n) ~= "number" or n <= 0 then return false end
  local list = {}
  for i = 1, n do
    local item = call("GetMerchantItemID", i)
    local info = call("C_MerchantFrame.GetItemInfo", i)
    if type(item) == "number" and type(info) == "table" then
      local stock = (type(info.numAvailable) == "number" and info.numAvailable >= 0) and num(info.numAvailable) or ""
      list[#list + 1] = table.concat({ num(item), num(info.price), num(info.stackCount), stock,
        info.hasExtendedCost and "1" or "0" }, "|")
    end
  end
  if #list == 0 then return false end
  Store.put("vendor", id, Store.stamp({ name = name and field(name) or nil, at = Game.place(), list = list }))
  noteNpc(key, name)
  return true, #list
end

-- ---- trainers --------------------------------------------------------------------------------------------------

local FILTERS = { "available", "unavailable", "used" }

-- The trainer window's three filters as they stand: { available = bool, ... }, or nil when one cannot be read.
local function filtersNow()
  if not Game.has("GetTrainerServiceTypeFilter") then return nil end
  local now = {}
  for _, kind in ipairs(FILTERS) do
    local v = call("GetTrainerServiceTypeFilter", kind)
    if type(v) ~= "boolean" then return nil end
    now[kind] = v
  end
  return now
end

local function trainerLines()
  local n = call("GetNumTrainerServices")
  local list = {}
  if type(n) ~= "number" then return list end
  for i = 1, n do
    local serviceName, serviceKind = call("GetTrainerServiceInfo", i)
    local skillName, skillValue = call("GetTrainerServiceSkillReq", i)
    local taught = ""
    local tip = call("C_TooltipInfo.GetTrainerService", i)
    if type(tip) == "table" then taught = num(tip.type) .. ":" .. num(tip.id) end
    list[#list + 1] = table.concat({ field(serviceName), field(serviceKind), field(skillName), num(skillValue),
      num((call("GetTrainerServiceCost", i))), num((call("GetTrainerServiceLevelReq", i))), taught,
      field((call("GetTrainerServiceSkillLine", i))), linkField((call("GetTrainerServiceItemLink", i))) }, "|")
  end
  return list
end

---The open trainer window, any kind of trainer. One line per service, Shiny's nine fields:
---"name|kind|skill needed|skill value|cost|level needed|taught|skill line|link".
---The list honours the window's three filters (can learn, cannot learn yet, already known). As Shiny's reader
---does (it has read 8 trainers in game): when all three can be read, the ones that are off are switched on for
---the moment of the reading and put back exactly as they were. When one cannot be read it could not be put
---back, so nothing is touched, and the list is marked partial unless all three were on.
function Rec.trainer()
  local key, kind, id, name = Game.npc()
  if not id or kind ~= "n" then return false end
  local n = call("GetNumTrainerServices")
  if type(n) ~= "number" or n <= 0 then return false end
  local before = filtersNow()
  local switch = before ~= nil and Game.has("SetTrainerServiceTypeFilter")
  local now = before
  if switch then
    for _, f in ipairs(FILTERS) do
      if not before[f] then call("SetTrainerServiceTypeFilter", f, true) end
    end
    now = filtersNow()
  end
  local partial = not (now and now.available and now.unavailable and now.used)
  local ok, list = pcall(trainerLines)
  if switch then
    for _, f in ipairs(FILTERS) do
      if not before[f] then call("SetTrainerServiceTypeFilter", f, false) end
    end
  end
  if not ok or #list == 0 then return false end
  local ranks = {}
  for _, v in ipairs({ call("GetTrainerTradeskillRankValues") }) do ranks[#ranks + 1] = clean(v) end
  Store.put("trainer", id, Store.stamp({ name = name and field(name) or nil, at = Game.place(), list = list,
    partial = partial and true or nil, tradeskill = call("IsTradeskillTrainer") and true or nil,
    ranks = #ranks > 0 and table.concat(ranks, ",") or nil }))
  noteNpc(key, name)
  return true, #list
end

-- ---- quest windows ---------------------------------------------------------------------------------------------

local WINDOW = {
  QUEST_DETAIL = { { "details", "GetQuestText" }, { "objectives", "GetObjectiveText" } },
  QUEST_PROGRESS = { { "progress", "GetProgressText" } },
  QUEST_COMPLETE = { { "reward", "GetRewardText" } },
}
-- Whose window it was: the offer window belongs to the giver, the other two to whoever the quest is handed in to.
local WHO = { QUEST_DETAIL = "who", QUEST_PROGRESS = "whoEnd", QUEST_COMPLETE = "whoEnd" }

---The quest window that just opened: the texts it shows, scrubbed, under the quest's id.
function Rec.questWindow(event)
  local parts = WINDOW[event]
  if not parts then return false end
  local id = call("GetQuestID")
  if type(id) ~= "number" or id <= 0 then return false end
  local scrub = Rec.scrubber()
  if not scrub then return false end
  local store = Store.seen("qtext")
  local rec = type(store[id]) == "table" and store[id] or {}
  local got = false
  for _, part in ipairs(parts) do
    local text = scrub((call(part[2])))
    if text then
      rec[part[1]] = Store.variant(rec[part[1]], text)
      got = true
    end
  end
  local title = scrub((call("GetTitleText")))
  if title then rec.t = field(title) end
  local key, _, _, name = Game.npc()
  if key then
    rec[WHO[event]] = key
    noteNpc(key, name)
  end
  if not got then return false end
  store[id] = Store.stamp(rec)
  return true, id
end

-- ---- greetings and gossip --------------------------------------------------------------------------------------

local function gossipRecord(key, name)
  local store = Store.seen("gossip")
  local rec = type(store[key]) == "table" and store[key] or {}
  if type(rec.text) ~= "table" then rec.text = {} end
  if name then rec.name = field(name) end
  return store, rec
end

local function addPage(rec, text)
  -- cut first, then compare: what is stored is the cut text
  if #text > Store.CAPS.text then text = text:sub(1, Store.CAPS.text) end
  for _, old in ipairs(rec.text) do
    if old == text then return end
  end
  if #rec.text >= 8 then table.remove(rec.text, 1) end
  rec.text[#rec.text + 1] = text
end

---The gossip window: the NPC's words and the option lines ("optionID|text").
function Rec.gossip()
  local key, _, _, name = Game.npc()
  if not key then return false end
  local scrub = Rec.scrubber()
  if not scrub then return false end
  local text = call("C_GossipInfo.GetText")
  if type(text) ~= "string" or text == "" then text = call("GetGossipText") end
  text = scrub(text)
  local options = {}
  local list = call("C_GossipInfo.GetOptions")
  if type(list) == "table" then
    for _, o in ipairs(list) do
      if type(o) == "table" and #options < 40 then
        local line = scrub(o.name)
        if line then options[#options + 1] = num(o.gossipOptionID) .. "|" .. field(line) end
      end
    end
  end
  if not text and #options == 0 then return false end
  local store, rec = gossipRecord(key, name)
  if text then addPage(rec, text) end
  if #options > 0 then rec.options = options end
  store[key] = Store.stamp(rec)
  noteNpc(key, name)
  return true, key
end

---The quest greeting window (an NPC with several quests and no gossip): its greeting text.
function Rec.greeting()
  local key, _, _, name = Game.npc()
  if not key then return false end
  local scrub = Rec.scrubber()
  if not scrub then return false end
  local text = scrub((call("GetGreetingText")))
  if not text then return false end
  local store, rec = gossipRecord(key, name)
  addPage(rec, text)
  store[key] = Store.stamp(rec)
  noteNpc(key, name)
  return true, key
end

-- ---- books, letters, plaques -----------------------------------------------------------------------------------

---The page of the book or plaque that is open. Keyed by the object it was read from when the game names one,
---else by its title. A letter another player wrote opens in the same window: the game names its author
---(ItemTextGetCreator), and then nothing is recorded. On a client without that call a text read from the bags
---cannot be told from such a letter, so only a text read from an object in the world is recorded there.
function Rec.book()
  local scrub = Rec.scrubber()
  if not scrub then return false end
  if Game.has("ItemTextGetCreator") then
    local author = call("ItemTextGetCreator")
    if author ~= nil and author ~= "" then return false end
  elseif Game.parseGUID((call("UnitGUID", "npc"))) ~= "o" then
    return false
  end
  local text = scrub((call("ItemTextGetText")))
  if not text then return false end
  local title = scrub((call("ItemTextGetItem")))     -- a letter's title can hold the reader's name
  title = title and field(title) or nil
  local page = call("ItemTextGetPage")
  if type(page) ~= "number" or page < 1 or page > 100 then page = 1 end
  local kind, id = Game.parseGUID((call("UnitGUID", "npc")))
  local key = (kind == "o" and id) and ("o:" .. id) or (title and ("t:" .. title)) or nil
  if not key then return false end
  local store = Store.seen("page")
  local rec = type(store[key]) == "table" and store[key] or {}
  if type(rec.pages) ~= "table" then rec.pages = {} end
  if #text > Store.CAPS.text then text = text:sub(1, Store.CAPS.text) end
  rec.pages[page] = text
  rec.title = title or rec.title
  store[key] = Store.stamp(rec)
  return true, key, page
end

-- ---- what NPCs say ---------------------------------------------------------------------------------------------

local speechCount

---One line an NPC said, yelled, emoted or whispered. Nothing is saved unless the switches in Store.lua allow that
---kind of line (owner decision P3-021-D2: say and emote are saved, yells and whispers are not). A saved line is
---scrubbed of the reader, of everyone in the party and the raid, and of target (who the game says it is aimed
---at); and a line whose speaker is a player or a pet (a pet carries a name a player typed) is not an NPC's line
---and is not recorded. What nothing here can catch: a say or emote that names a player the game marks in no way.
function Rec.speech(kind, text, npcName, target, guid)
  if type(text) ~= "string" or text == "" or type(kind) ~= "string" then return false end
  if not Store.speechAllowed(kind) then return false end
  local word = Game.guidWord(guid)
  if word == "Pet" or word == "Player" then return false end
  local more = Game.group()
  if type(target) == "string" and target ~= "" then more[#more + 1] = target end
  local scrub = Rec.scrubber(more)
  if not scrub then return false end
  local guidKind, id = Game.parseGUID(guid)
  -- The speaker's name is the NPC's own and is kept as it is, unless a reader's name stands in it as a word (a
  -- guardian or pet named after its owner): that is not an NPC's line and is not recorded.
  local name = type(npcName) == "string" and npcName ~= "" and npcName or nil
  if name then
    local scrubbed = scrub(name)
    if scrubbed:sub(1, 2) ~= "? " and scrubbed:find("$N", 1, true) then return false end
  end
  local key = (guidKind == "n" and id) and ("n:" .. id) or (name and ("name:" .. field(name))) or nil
  if not key then return false end
  local store = Store.seen("speech")
  local rec = store[key]
  if type(rec) ~= "table" then
    speechCount = speechCount or Store.count("speech")
    if speechCount >= 3000 then return false end
    speechCount = speechCount + 1
    rec = {}
  end
  if type(rec.lines) ~= "table" then rec.lines = {} end
  local line = kind .. "|" .. scrub(text):gsub("[\r\n]", " ")
  if #line > Store.CAPS.text then line = line:sub(1, Store.CAPS.text) end
  for _, old in ipairs(rec.lines) do
    if old == line then return false end
  end
  if #rec.lines >= 40 then return false end
  rec.lines[#rec.lines + 1] = line
  if name then rec.name = field(name) end
  store[key] = Store.stamp(rec)
  return true, key
end

-- =================================================================================================================
-- Stage F (ticket P3-032): the loot counter, NPCs sighted, the craft log, the escort trail. They only watch and
-- count: nothing here loots, targets, casts, crafts, accepts or hands in anything. Shapes in notes/collect.md.
-- =================================================================================================================

-- ---- the loot counter ------------------------------------------------------------------------------------------
-- seen.loot["kill:n:<npc id>" | "open:o:<object id>"] = "windows;partial;kills;item:drops:qty,..;build;day;char"
--   windows  loot windows of that creature (or chest) the reader saw WHOLE: alone, each corpse counted once
--   partial  windows seen while in a group: somebody else may have taken a slot, so their items are NOT counted
--   kills    kills the combat log gave to the reader or the group (never the basis of a rate: a kill nobody
--            looted is not an empty window)
--   item:drops:qty   in how many of the whole windows the item was, and how many of it altogether
-- A drop rate is drops / windows, so the number it rests on is always in the same record.

local lootSeen, lootSeenN, killSeen, killSeenN = {}, 0, {}, 0
local lootKeys, sightKeys, craftKeys

local function sourceKey(guid)
  local word = Game.guidWord(guid)
  local _, id = Game.parseGUID(guid)
  if not id then return nil end
  if word == "Creature" or word == "Vehicle" then return "kill:n:" .. id end
  if word == "GameObject" then return "open:o:" .. id end
  return nil
end

local function lootRecord(key)
  local line = Store.seen("loot")[key]
  local w, p, k, items, n = 0, 0, 0, {}, 0
  if type(line) == "string" then
    local a, b, c, list = line:match("^(%d+);(%d+);(%d+);([%d:,]*);")
    if a then
      w, p, k = tonumber(a), tonumber(b), tonumber(c)
      for item, drops, qty in list:gmatch("(%d+):(%d+):(%d+)") do
        items[tonumber(item)] = { tonumber(drops), tonumber(qty) }
        n = n + 1
      end
    end
    return w, p, k, items, n, true
  end
  return w, p, k, items, n, false
end

local function lootStore(key, w, p, k, items)
  local ids = {}
  for item in pairs(items) do ids[#ids + 1] = item end
  table.sort(ids)
  local parts = {}
  for i, item in ipairs(ids) do parts[i] = clean(item) .. ":" .. clean(items[item][1]) .. ":" .. clean(items[item][2]) end
  Store.put("loot", key, table.concat({ clean(w), clean(p), clean(k), table.concat(parts, ",") }, ";") .. Store.tail())
end

local function lootRoom(known)
  if known then return true end
  lootKeys = lootKeys or Store.count("loot")
  if lootKeys >= Store.CAPS.loot then return false end
  lootKeys = lootKeys + 1
  return true
end

---The loot window that just opened. Each corpse (or chest) in it is counted once, by its GUID, however often the
---window is opened again. A fishing catch is not counted.
function Rec.loot()
  local slots = Game.lootSlots()
  if not slots then return false end
  local partial = Game.grouped()
  local per, order = {}, {}
  for _, slot in ipairs(slots) do
    for _, src in ipairs(slot.sources) do
      local guid = src[1]
      if not per[guid] then
        per[guid] = {}
        order[#order + 1] = guid
      end
      if slot.item and src[2] > 0 then per[guid][slot.item] = (per[guid][slot.item] or 0) + src[2] end
    end
  end
  local counted = 0
  for _, guid in ipairs(order) do
    local key = sourceKey(guid)
    if key and not lootSeen[guid] then
      local w, p, k, items, nItems, known = lootRecord(key)
      if lootRoom(known) then
        if lootSeenN >= 2000 then lootSeen, lootSeenN = {}, 0 end
        lootSeen[guid], lootSeenN = true, lootSeenN + 1
        if partial then
          p = p + 1
        else
          w = w + 1
          for item, qty in pairs(per[guid]) do
            local it = items[item]
            if it then
              it[1], it[2] = it[1] + 1, it[2] + qty
            elseif nItems < Store.CAPS.lootItems then
              items[item] = { 1, qty }
              nItems = nItems + 1
            end
          end
        end
        lootStore(key, w, p, k, items)
        counted = counted + 1
      end
    end
  end
  return counted > 0, counted
end

---A kill the combat log gave to the reader or the group (PARTY_KILL): counted once per creature.
function Rec.kill(guid)
  local key = sourceKey(guid)
  if not key or key:sub(1, 5) ~= "kill:" or killSeen[guid] then return false end
  local w, p, k, items, _, known = lootRecord(key)
  if not lootRoom(known) then return false end
  if killSeenN >= 2000 then killSeen, killSeenN = {}, 0 end
  killSeen[guid], killSeenN = true, killSeenN + 1
  lootStore(key, w, p, k + 1, items)
  return true, key
end

-- ---- NPCs sighted ----------------------------------------------------------------------------------------------
-- seen.sight[<npc id>] = "name;lowest level;highest level;rank;creature type;reaction;map;x;y;times" .. tail
-- The place is where the READER stood (marked as a sighting in the workshop), never where the NPC stands.

local sightSeen = {}     -- [id] = { lo, hi } this session: an NPC is written once a session, again only for a new level

---An NPC under the mouse or targeted. Players, pets and anything a player controls are never recorded.
function Rec.sight(unit)
  local id, name, level, rank, kind, react = Game.creature(unit)
  if not id then return false end
  local was = sightSeen[id]
  if was and (not level or (level >= was[1] and level <= was[2])) then return false end
  local nameOnly = Rec.scrubber(nil, true)
  if not nameOnly then return false end
  if nameOnly(name) ~= name then return false end      -- a guardian named after the reader is not an NPC's name
  local store = Store.seen("sight")
  local old = store[id]
  local lo, hi, n = level, level, 0
  if type(old) == "string" then
    local oldLo, oldHi, times = old:match("^[^;]*;(%d*);(%d*);[^;]*;[^;]*;[^;]*;[^;]*;[^;]*;[^;]*;(%d*);")
    oldLo, oldHi, n = tonumber(oldLo), tonumber(oldHi), tonumber(times) or 0
    if oldLo and (not lo or oldLo < lo) then lo = oldLo end
    if oldHi and (not hi or oldHi > hi) then hi = oldHi end
  else
    sightKeys = sightKeys or Store.count("sight")
    if sightKeys >= Store.CAPS.sight then return false end
    sightKeys = sightKeys + 1
  end
  if not was then n = n + 1 end
  store[id] = table.concat({ field(name), num(lo), num(hi), field(rank), field(kind), num(react), Game.place(), num(n) }, ";")
    .. Store.tail()
  sightSeen[id] = { lo or 0, hi or 0 }
  return true, id
end

-- ---- the craft log ---------------------------------------------------------------------------------------------
-- seen.craft[<spell id>] = "crafts;item:crafts with it:total made:fewest:most,.." .. tail
-- What a craft REALLY made: the reader's own cast (UNIT_SPELLCAST_SUCCEEDED) followed within two seconds by the
-- game's own "You create" line. Of that line only the item's id and the number are read.

local lastCast

function Rec.cast(unit, spell)
  if unit ~= "player" or type(spell) ~= "number" or spell <= 0 then return end
  lastCast = { spell = spell, at = Game.clock(), counted = false }
end

function Rec.created(line)
  if not lastCast or Game.clock() - lastCast.at > 2 then return false end
  local item, qty = Game.created(line)
  if not item then return false end
  local store = Store.seen("craft")
  local old = store[lastCast.spell]
  local n, items = 0, {}
  if type(old) == "string" then
    local a, list = old:match("^(%d+);([%d:,]*);")
    n = tonumber(a) or 0
    for it, times, total, lo, hi in (list or ""):gmatch("(%d+):(%d+):(%d+):(%d+):(%d+)") do
      items[tonumber(it)] = { tonumber(times), tonumber(total), tonumber(lo), tonumber(hi) }
    end
  else
    craftKeys = craftKeys or Store.count("craft")
    if craftKeys >= Store.CAPS.craft then return false end
    craftKeys = craftKeys + 1
  end
  if not lastCast.counted then
    n = n + 1
    lastCast.counted = true
  end
  local it = items[item]
  if it then
    it[1], it[2] = it[1] + 1, it[2] + qty
    if qty < it[3] then it[3] = qty end
    if qty > it[4] then it[4] = qty end
  else
    items[item] = { 1, qty, qty, qty }
  end
  local ids = {}
  for id in pairs(items) do ids[#ids + 1] = id end
  table.sort(ids)
  local parts = {}
  for i, id in ipairs(ids) do
    local v = items[id]
    parts[i] = table.concat({ clean(id), clean(v[1]), clean(v[2]), clean(v[3]), clean(v[4]) }, ":")
  end
  store[lastCast.spell] = clean(n) .. ";" .. table.concat(parts, ",") .. Store.tail()
  return true, lastCast.spell, item, qty
end

-- ---- the escort trail ------------------------------------------------------------------------------------------
-- seen.trail[<quest id>] = "build;day;seconds;uiMapID;x,y;x,y;..;uiMapID;x,y;.."   (Kobold's Candle's shape, its
-- ticket P2-047: digits, dots, commas and semicolons only). An addon cannot read where the escorted person is: the
-- trail is where the PLAYER stood while the quest ran. Kept in memory until the game says the objectives are done;
-- a failed, abandoned or interrupted run leaves nothing. Only for an escort quest the quest part has no path for.

local TRAIL_EVERY, TRAIL_YARDS, TRAIL_UNITS, TRAIL_MAX, TRAIL_MIN, TRAIL_LONGEST = 3, 5, 0.1, 400, 5, 1800
local trails, trailTicking = {}, false

local function questPart()
  local Q = type(K.part) == "function" and K.part("Quests") or K.Quests
  return type(Q) == "table" and Q or nil
end

local function saysEscort(s) return type(s) == "string" and s:lower():find("escort", 1, true) ~= nil end

---Is this quest an escort, by the shipped quest's own words (Candle's rule)?
function Rec.isEscort(id)
  local Q = questPart()
  if not Q or type(Q.quest) ~= "function" then return false end
  local side = Game.charLine():sub(1, 1) == "H" and "H" or "A"
  local ok, q = pcall(Q.quest, id, side)
  if not ok or type(q) ~= "table" then return false end
  if saysEscort(q.text) or saysEscort(q.name) then return true end
  if type(q.objectives) == "table" then
    for _, o in ipairs(q.objectives) do
      if type(o) == "table" and saysEscort(o.text) then return true end
    end
  end
  return false
end

local function hasPath(id)
  local Q = questPart()
  if not Q or type(Q.escortRoute) ~= "function" then return false end
  local ok, r = pcall(Q.escortRoute, id)
  return ok and type(r) == "table"
end

local function movedEnough(last, map, x, y, gap)
  if last[1] ~= map then return true end
  if type(K.mapWorld) == "function" then
    local ok1, i1, n1, w1 = pcall(K.mapWorld, map, last[2], last[3])
    local ok2, i2, n2, w2 = pcall(K.mapWorld, map, x, y)
    if ok1 and ok2 and type(n1) == "number" and type(w1) == "number" and type(n2) == "number" and type(w2) == "number"
      and i1 == i2 then
      return math.sqrt((n2 - n1) ^ 2 + (w2 - w1) ^ 2) >= TRAIL_YARDS * gap
    end
  end
  return math.sqrt((x - last[2]) ^ 2 + (y - last[3]) ^ 2) >= TRAIL_UNITS * gap
end

local function trailPoint(t)
  if Game.away() then return end
  local map, x, y = Game.where()
  if not map then return end
  local last = t.pts[#t.pts]
  if last and not movedEnough(last, map, x, y, t.gap) then return end
  t.pts[#t.pts + 1] = { map, x, y }
  if #t.pts >= TRAIL_MAX then
    local out = {}
    for i = 1, #t.pts, 2 do out[#out + 1] = t.pts[i] end
    if out[#out] ~= t.pts[#t.pts] then out[#out + 1] = t.pts[#t.pts] end
    t.pts, t.gap = out, t.gap * 2
  end
end

local function trailSave(id, t)
  trails[id] = nil
  if #t.pts < TRAIL_MIN then return false end
  local store = Store.seen("trail")
  if store[id] == nil and Store.count("trail") >= Store.CAPS.trail then return false end
  local parts = { clean(Store.build()), clean(Store.day()), clean(math.floor(Game.clock() - t.at + 0.5)) }
  local map
  for _, p in ipairs(t.pts) do
    if p[1] ~= map then
      map = p[1]
      parts[#parts + 1] = clean(map)
    end
    parts[#parts + 1] = Game.fmt(p[2]) .. "," .. Game.fmt(p[3])
  end
  store[id] = table.concat(parts, ";")
  return true
end

local trailTick
local function trailSchedule()
  if trailTicking or next(trails) == nil then return end
  if Game.after(TRAIL_EVERY, function() trailTick() end) == true then
    trailTicking = true
  else
    trails = {}                                        -- no timer on this client: nothing is recorded
  end
end

trailTick = function()
  trailTicking = false
  local ids = {}
  for id in pairs(trails) do ids[#ids + 1] = id end
  for _, id in ipairs(ids) do
    local t = trails[id]
    local state = Game.questRun(id)
    if state ~= nil then t.seen = true end
    if state == "ready" then
      trailPoint(t)
      trailSave(id, t)
    elseif state == "failed" or state == "gone" or Game.clock() - t.at > TRAIL_LONGEST then
      trails[id] = nil
    else
      trailPoint(t)
    end
  end
  trailSchedule()
end

---A quest was accepted just now: the one moment a walk is known to start.
function Rec.trailStart(id)
  if type(id) ~= "number" then return false end
  trails[id] = nil
  if not Rec.isEscort(id) or hasPath(id) then return false end
  local t = { at = Game.clock(), pts = {}, gap = 1, seen = false }
  trails[id] = t
  trailPoint(t)
  trailSchedule()
  return trails[id] ~= nil
end

---Handed in while its trail still ran (done and handed in between two looks).
function Rec.trailTurnedIn(id)
  local t = trails[id]
  if not t then return false end
  if t.seen then return trailSave(id, t) end
  trails[id] = nil
  return false
end

---The walks being recorded right now: { [quest] = number of points }.
function Rec.trailing()
  local out = {}
  for id, t in pairs(trails) do out[id] = #t.pts end
  return out
end

function Rec.reset()
  speechCount, scrubbers, scrubberCount = nil, {}, 0
  lootSeen, lootSeenN, killSeen, killSeenN = {}, 0, {}, 0
  lootKeys, sightKeys, craftKeys, sightSeen, lastCast = nil, nil, nil, {}, nil
  trails, trailTicking = {}, false
end

-- ---- sweeps: ask the game about a list of ids, a few at a time --------------------------------------------------

local RATE = 10          -- ids released a second
local WAITING = 40       -- loads waiting for an answer at most
local GIVE_UP = 5        -- seconds before an id that does not answer is counted as no answer
Rec.RATE = RATE

-- The NPC sweep (stage F): the tooltip the game makes for a creature id alone: its name, its title, "Level 12
-- Beast". Asking IS reading here: the first look makes the game fetch it, a later look finds it. A tooltip is
-- about the creature, so only the reader's name is looked for in it.
local function readNpcName(id)
  local nameOnly = Rec.scrubber(nil, true)
  if not nameOnly then return false end
  local lines = Game.creatureTip(id)
  if not lines or lines[1]:find("Retrieving", 1, true) then return false end
  for i, line in ipairs(lines) do
    line = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\r\n]", " ")
    lines[i] = nameOnly(line) or ""
  end
  if lines[1] == "" then return false end
  Store.put("npcname", id, Store.stamp({ lines = lines }))
  return true
end

local KINDS = {
  npcs = { store = "npcname", read = readNpcName, ask = readNpcName, needs = { "C_TooltipInfo.GetHyperlink" } },
}
Rec.SWEEPS = { "npcs" }
local running = {}       -- [name] = { ids, at, waiting = { [id] = time asked }, nWaiting, credit, last, ... }

-- Does this id already have a reading of this client build?
local function haveNow(kind, id)
  local r = Store.seen(kind.store)[id]
  local build = Store.build()
  if r == nil or not build then return false end
  if type(r) == "table" then return r.b == build end
  return (Store.tailOf(r)) == build
end

---Start a sweep ("npcs") over a list of ids. again = also the ids that have a reading of this build.
---Returns how many ids will be asked, or nil and why not.
function Rec.sweepStart(name, ids, again)
  local kind = KINDS[name]
  if not kind then return nil, "no such sweep" end
  if running[name] then return nil, "already running" end
  for _, need in ipairs(kind.needs) do
    if not Game.has(need) then return nil, "this game has no " .. need end
  end
  local todo, seen = {}, {}
  for _, id in ipairs(type(ids) == "table" and ids or {}) do
    if type(id) == "number" and id > 0 and id == math.floor(id) and not seen[id] and (again or not haveNow(kind, id)) then
      seen[id] = true
      todo[#todo + 1] = id
    end
  end
  table.sort(todo)
  if #todo == 0 then return 0 end
  running[name] = { kind = kind, ids = todo, at = 0, waiting = {}, nWaiting = 0, credit = 0, last = Game.clock(),
    read = 0, miss = {}, started = Game.clock() }
  local s = Store.sweep(name)
  s.build, s.day, s.asked, s.read, s.miss, s.done, s.missIds = Store.build(), Store.day(), #todo, 0, 0, false, nil
  return #todo
end

local function finish(name, done)
  local run = running[name]
  if not run then return nil end
  running[name] = nil
  local s = Store.sweep(name)
  s.read, s.miss, s.done = run.read, #run.miss, done and true or false
  s.secs = math.floor(Game.clock() - run.started + 0.5)
  table.sort(run.miss)
  local ids = {}
  for i = 1, math.min(#run.miss, 300) do ids[i] = clean(run.miss[i]) end
  s.missIds = #ids > 0 and table.concat(ids, ",") or nil
  return s
end

function Rec.sweepStop(name)
  return finish(name, false)
end

function Rec.sweepRunning(name)
  if name then return running[name] ~= nil end
  return next(running) ~= nil
end

---How far a running sweep is: asked so far, total, read, no answer. nil when it is not running.
function Rec.sweepStatus(name)
  local run = running[name]
  if not run then return nil end
  return run.at, #run.ids, run.read, #run.miss
end

---One step of every running sweep (Collect.lua calls it every tenth of a second while one runs). Returns the
---names of the sweeps that finished in this step.
function Rec.sweepStep()
  local finished = {}
  local now = Game.clock()
  for name, run in pairs(running) do
    -- answers that have arrived, and ids that never answered
    for id, asked in pairs(run.waiting) do
      local ok, got = pcall(run.kind.read, id)
      if ok and got then
        run.waiting[id] = nil
        run.nWaiting = run.nWaiting - 1
        run.read = run.read + 1
      elseif now - asked >= GIVE_UP then
        run.waiting[id] = nil
        run.nWaiting = run.nWaiting - 1
        run.miss[#run.miss + 1] = id
      end
    end
    -- release more, never faster than RATE a second
    local dt = now - run.last
    if dt < 0 then dt = 0 elseif dt > 0.5 then dt = 0.5 end
    run.last = now
    run.credit = math.min(run.credit + dt * RATE, 1)   -- no saving up: never a burst after a wait
    while run.credit >= 1 and run.at < #run.ids and run.nWaiting < WAITING do
      run.credit = run.credit - 1
      run.at = run.at + 1
      local id = run.ids[run.at]
      pcall(run.kind.ask, id)
      run.waiting[id] = now
      run.nWaiting = run.nWaiting + 1
    end
    if run.at >= #run.ids and run.nWaiting == 0 then
      finish(name, true)
      finished[#finished + 1] = name
    end
  end
  return finished
end
