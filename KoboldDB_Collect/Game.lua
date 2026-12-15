-- KoboldDB_Collect/Game.lua: the thin layer between the collector and the client. Every game call of the
-- collector goes through Game.call: the name is looked up, checked with type() and run in pcall, so a call this
-- client lacks (or that raises) reads as "no answer" and never as an error. It only looks: nothing here buys,
-- sells, trains, accepts, hands in or changes a setting.

local K = KoboldDB
if type(K) ~= "table" then return end
local C = K.Collect
if type(C) ~= "table" then return end
local Game = {}
C.Game = Game

local floor = math.floor
local env = getfenv and getfenv(0) or _G

local function fnAt(path)
  local v = env
  for part in path:gmatch("[^%.]+") do
    if type(v) ~= "table" then return nil end
    v = v[part]
  end
  return type(v) == "function" and v or nil
end

local function pass(ok, ...)
  if ok then return ... end
  return nil
end

---Call a global or namespaced function by name ("UnitGUID", "C_Item.GetItemInfo"). Nothing when it is missing
---or raises.
function Game.call(path, ...)
  local fn = fnAt(path)
  if not fn then return nil end
  return pass(pcall(fn, ...))
end
local call = Game.call

function Game.has(path) return fnAt(path) ~= nil end

function Game.now()
  local t = call("time")
  return type(t) == "number" and t or 0
end

function Game.clock()
  local t = call("GetTime")
  return type(t) == "number" and t or 0
end

function Game.day() return floor(Game.now() / 86400) end

---The client build as a number (GetBuildInfo's second value), or nil.
function Game.build()
  local _, build = call("GetBuildInfo")
  return tonumber(build)
end

local function text(v)
  if type(v) == "string" and v ~= "" then return v end
  return nil
end

---"side;race;class;locale" of the character: the side's letter and the game's own tokens. No name, no realm.
function Game.charLine()
  local side = text((call("UnitFactionGroup", "player")))
  local letter = side and side:sub(1, 1):upper() or ""
  if letter ~= "A" and letter ~= "H" then letter = "" end
  local _, race = call("UnitRace", "player")
  local _, class = call("UnitClass", "player")
  local locale = text((call("GetLocale"))) or ""
  local function token(v) return text(v) and v:gsub("[;|%s]", "") or "" end
  return letter .. ";" .. token(race) .. ";" .. token(class) .. ";" .. token(locale)
end

local function unitName(unit)
  local unknown = type(env.UNKNOWNOBJECT) == "string" and env.UNKNOWNOBJECT or "Unknown"
  local name = text((call("UnitName", unit)))
  if name and name ~= unknown then return name end
  return nil
end

---Who a text must be scrubbed of: the character's own name, and its class and race as the game SHOWS them (the
---first value of UnitClass / UnitRace). The second value is the game's internal word, which no text ever shows:
---for an Undead character it is "Scourge", and scrubbing it would turn every "the Scourge" into "the $R".
---names is empty until the game knows the character's name. The people the character is grouped with are NOT
---in here: they are Game.group(), and only what NPCs say is scrubbed of them.
function Game.who()
  local names, classes, races = {}, {}, {}
  names[1] = unitName("player")
  if #names == 0 then return { names = names, classes = classes, races = races } end
  -- the forms the client itself declines a name into, where it has that call (Russian clients)
  if Game.has("DeclineName") and Game.has("GetNumDeclensionSets") then
    local name = names[1]
    local sets = call("GetNumDeclensionSets", name, 2)
    if type(sets) == "number" and sets > 0 and sets < 10 then
      for set = 1, sets do
        for _, form in ipairs({ call("DeclineName", name, 2, set) }) do
          if text(form) then names[#names + 1] = form end
        end
      end
    end
  end
  local class = call("UnitClass", "player")
  local race = call("UnitRace", "player")
  if text(class) then classes[1] = class end
  if text(race) then races[1] = race end
  return { names = names, classes = classes, races = races }
end

---The names of everyone the character is grouped with: the four party members and all forty raid members (the
---character's own name may be among them). An NPC's line can name any of them.
function Game.group()
  local names, seen = {}, {}
  local function add(unit)
    local name = unitName(unit)
    if name and not seen[name] then
      seen[name] = true
      names[#names + 1] = name
    end
  end
  for i = 1, 4 do add("party" .. i) end
  for i = 1, 40 do add("raid" .. i) end
  return names
end

---The first word of a GUID ("Creature", "Pet", "Player", "GameObject", ...), or nil.
function Game.guidWord(guid)
  if type(guid) ~= "string" then return nil end
  return guid:match("^(%a+)%-")
end

---"n" (creature, vehicle, pet), "o" (game object), "i" (item), "p" (player) and the id, from a GUID of the
---modern form "Creature-0-server-instance-zone-<id>-spawn". nil for anything else.
function Game.parseGUID(guid)
  if type(guid) ~= "string" then return nil end
  local kind = guid:match("^(%a+)%-")
  if kind == "Player" then return "p", nil end
  if kind == "Item" then return "i", nil end
  local letter = (kind == "Creature" or kind == "Vehicle" or kind == "Pet") and "n" or (kind == "GameObject" and "o") or nil
  if not letter then return nil end
  local id = tonumber((guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")))
  if not id or id <= 0 then return nil end
  return letter, id
end

---Whoever's window is open: its key ("n:3143" / "o:123"), kind, id and name. nil when nobody is.
function Game.npc()
  for _, unit in ipairs({ "npc", "questnpc" }) do
    local kind, id = Game.parseGUID((call("UnitGUID", unit)))
    if id and (kind == "n" or kind == "o") then
      return kind .. ":" .. id, kind, id, text((call("UnitName", unit)))
    end
  end
  return nil
end

-- ---- stage F (P3-032): what the loot counter, the sightings, the craft log and the escort trail read -------------
-- Reading only, like everything in this file.

---Is the character in a party or a raid? Then somebody else may have taken part of a loot window.
function Game.grouped()
  if call("IsInGroup") == true then return true end
  local n = call("GetNumGroupMembers")
  return type(n) == "number" and n > 0
end

---The loot window that is open: nil when it is a fishing catch or cannot be read, else a list of
---{ item = item id or nil (coin), sources = { { guid, quantity }, .. } } per slot.
function Game.lootSlots()
  if call("IsFishingLoot") == true then return nil end
  local n = call("GetNumLootItems")
  if type(n) ~= "number" or n <= 0 or not Game.has("GetLootSourceInfo") then return nil end
  local slots = {}
  for slot = 1, math.min(n, 60) do
    local link = call("GetLootSlotLink", slot)
    local item = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)")) or nil
    local src = { call("GetLootSourceInfo", slot) }
    local sources = {}
    for i = 1, 40, 2 do
      local guid, qty = src[i], src[i + 1]
      if type(guid) ~= "string" then break end
      sources[#sources + 1] = { guid, type(qty) == "number" and qty or 0 }
    end
    slots[#slots + 1] = { item = item, sources = sources }
  end
  return slots
end

local combatInfo
---The combat log's current line: its kind ("PARTY_KILL", ..) and who it happened to (a GUID). Kept cheap: this
---runs for every line of the combat log.
function Game.combatEvent()
  combatInfo = combatInfo or fnAt("CombatLogGetCurrentEventInfo")
  if not combatInfo then return nil end
  local ok, _, sub, _, _, _, _, _, dest = pcall(combatInfo)
  if ok then return sub, dest end
  return nil
end

---An NPC in sight ("target", "mouseover"): id, name, level, rank ("elite", "rare", ..), creature type, how it
---stands to the reader (1 hostile .. 8 exalted). nil for a player, a pet, anything a player controls, and
---anything that is not a creature: a pet or a guardian carries a name a player typed.
function Game.creature(unit)
  local guid = call("UnitGUID", unit)
  local word = Game.guidWord(guid)
  if word ~= "Creature" and word ~= "Vehicle" then return nil end
  if call("UnitIsPlayer", unit) == true or call("UnitPlayerControlled", unit) == true then return nil end
  local _, id = Game.parseGUID(guid)
  local name = unitName(unit)
  if not id or not name then return nil end
  local level = call("UnitLevel", unit)
  local react = call("UnitReaction", unit, "player")
  return id, name, type(level) == "number" and level > 0 and level or nil, text((call("UnitClassification", unit))),
    text((call("UnitCreatureType", unit))), type(react) == "number" and react or nil
end

---The tooltip the game makes for a creature id alone: its lines (name, title, "Level 12 Beast"), or nil while the
---game has not answered. (Not seen on Forever: assumed from the item tooltip's shape.)
function Game.creatureTip(id)
  local data = call("C_TooltipInfo.GetHyperlink", ("unit:Creature-0-0-0-0-%d-0000000000"):format(id))
  if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
  local lines = {}
  for _, l in ipairs(data.lines) do
    if type(l) == "table" and type(l.leftText) == "string" and l.leftText ~= "" and #lines < 8 then
      lines[#lines + 1] = l.leftText
    end
  end
  if #lines == 0 then return nil end
  return lines
end

-- "You create: %s." -> a pattern that finds what stands for %s (and %d)
local function patternOf(format)
  if type(format) ~= "string" or format == "" then return nil end
  local p = format:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
  p = p:gsub("%%%d?%$?s", "(.+)"):gsub("%%%d?%$?d", "(%%d+)")
  return "^" .. p .. "$"
end

---The item and number of the chat line the game prints for the reader's OWN craft ("You create: [Item]x2."), read
---with the game's own format strings, so it works in every language; nil for any other line. Only the item's id
---and the number are taken: no word of the line is kept.
function Game.created(line)
  if type(line) ~= "string" then return nil end
  local many = patternOf(env.LOOT_ITEM_CREATED_SELF_MULTIPLE or "You create: %sx%d.")
  local one = patternOf(env.LOOT_ITEM_CREATED_SELF or "You create: %s.")
  local link, count
  if many then link, count = line:match(many) end
  if not link and one then link = line:match(one) end
  local item = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)")) or nil
  if not item then return nil end
  return item, tonumber(count) or 1
end

---How a quest the character holds stands: "active", "ready" (its objectives are done), "failed", "gone" (not in
---the log); nil when the game cannot say.
function Game.questRun(id)
  if type(id) ~= "number" then return nil end
  local on = call("C_QuestLog.IsOnQuest", id)
  if on == nil then return nil end
  if on ~= true then return "gone" end
  if call("C_QuestLog.IsFailed", id) == true then return "failed" end
  if call("C_QuestLog.ReadyForTurnIn", id) == true or call("C_QuestLog.IsComplete", id) == true then return "ready" end
  return "active"
end

---true while the character's own position says nothing about a walk: dead, a ghost, or on a flight.
function Game.away()
  return call("UnitIsDeadOrGhost", "player") == true or call("UnitOnTaxi", "player") == true
end

---Where the player stands, as numbers: uiMapID, x, y (0 to 100); nil where the game gives no position.
function Game.where()
  local map = call("C_Map.GetBestMapForUnit", "player")
  if type(map) ~= "number" then return nil end
  local pos = call("C_Map.GetPlayerMapPosition", map, "player")
  if type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return nil end
  local ok, px, py = pcall(pos.GetXY, pos)
  if not ok or type(px) ~= "number" or type(py) ~= "number" or (px == 0 and py == 0) then return nil end
  return map, px * 100, py * 100
end

local function fmt(v)
  local s = string.format("%.2f", v)
  s = s:gsub("0+$", ""):gsub("%.$", "")
  return s
end

---Where the player stands: "uiMapID;x;y" with x and y 0 to 100 on that map; "" parts where the game gave none.
function Game.place()
  local map = call("C_Map.GetBestMapForUnit", "player")
  if type(map) ~= "number" then return ";;" end
  local x, y = "", ""
  local pos = call("C_Map.GetPlayerMapPosition", map, "player")
  if type(pos) == "table" and type(pos.GetXY) == "function" then
    local ok, px, py = pcall(pos.GetXY, pos)
    if ok and type(px) == "number" and type(py) == "number" then x, y = fmt(px * 100), fmt(py * 100) end
  end
  return string.format("%.0f", map) .. ";" .. x .. ";" .. y
end

Game.fmt = fmt

function Game.mapName(map)
  local info = call("C_Map.GetMapInfo", map)
  return type(info) == "table" and text(info.name) or nil
end

---Run fn after `seconds`. false when the client has no timer.
function Game.after(seconds, fn)
  if not Game.has("C_Timer.After") then return false end
  return pcall(env.C_Timer.After, seconds, fn)
end

function Game.say(msg)
  local out = fnAt("print")
  if out then pcall(out, "|cff66ccffKobold DB|r " .. tostring(msg)) end
end
