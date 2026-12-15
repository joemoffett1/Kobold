-- KoboldDB_Collect/Store.lua: the one saved store of every Kobold addon.
-- No game call in this file: the game layer (Collect.lua) hands it the saved table, the build and the day.
-- The shape is written down in notes/collect.md; this file is what keeps it.
--
--   Store.open(saved, random)        heal or make the store; returns the table to keep as KoboldDBSaved, writable
--   Store.context(build, day, char)  what every reading from now on is stamped with (char = "side;race;class;locale")
--   Store.put / seen / count         the readings (saved.seen)
--   Store.dropDead(saved)            the clean-up at load: the keys nothing reads any more (ticket M1-055)

local K = KoboldDB
if type(K) ~= "table" then return end
local C = K.Collect
if type(C) ~= "table" then
  C = {}
  K.Collect = C
end
local Store = {}
C.Store = Store

local floor = math.floor
local V = 1
Store.V = V
Store.CAPS = { text = 4000, variants = 4, loot = 20000, lootItems = 200, sight = 30000, craft = 5000, trail = 100 }
-- every store under saved.seen that is a table of readings
Store.SEEN = { "vendor", "trainer", "npc", "qtext", "gossip", "page", "speech",
  -- stage F (P3-032): loot counts, NPCs sighted, NPC names by id, the craft log, escort trails
  "loot", "sight", "npcname", "craft", "trail" }
-- What nothing reads any more (ticket M1-055, owner M1-055-D1 of 2026-12-13): the copy of Shiny's and Candle's
-- readings and its marks, the item and tooltip sweeps, the Corrections list. Dropped from a saved store when it is
-- opened, after the carry-over from the old spelling of the name. Never a key of SEEN above.
Store.DEAD = {
  top = { "copied", "fix", "ok", "log" },
  seen = { "item", "tip", "recipe", "quest", "mined", "offer", "turnin", "explored", "edge", "taxi", "legacy", "de" },
  sweep = { "items", "tips" },
}

-- THE TWO SWITCHES for what NPCs say (owner decision P3-021-D2, answered 2026-11-24: "Not yet: the collector
-- records what NPCs say and emote near you, and skips yells and whispers until you have looked at a few in game").
-- A zone-wide yell or a whisper is where a stranger's name is most likely, and the saved file is meant to be sent in.
--   Store.NPC_SPEECH               true: what NPCs SAY and EMOTE is saved. false: no NPC line of any kind is saved.
--                                  ({ say = true } names the kinds instead.)
--   Store.NPC_YELLS_AND_WHISPERS   false: yells and whispers are NOT saved, whatever the first switch says.
--                                  The owner's later yes is this one line set to true.
-- When the store is opened, every line of a kind the switches do not allow is dropped.
Store.NPC_SPEECH = true
Store.NPC_YELLS_AND_WHISPERS = false
-- The rule the NPC lines in a saved store were recorded under. A store that carries another number (or none) was
-- written by a version with weaker protections (it kept a pet's line, and took only five raid members out): its
-- NPC lines are dropped once, when the store is opened. The workshop's copy script reads this number too.
Store.SPEECH_RULE = 2

---May a line of this kind ("say", "yell", "emote", "whisper") be saved?
function Store.speechAllowed(kind)
  local sw = Store.NPC_SPEECH
  if not (sw == true or (type(sw) == "table" and sw[kind] == true)) then return false end
  if kind == "say" or kind == "emote" then return true end
  if kind == "yell" or kind == "whisper" then return Store.NPC_YELLS_AND_WHISPERS == true end
  return false
end

local S                 -- the store in use
local locked = false    -- the saved table is from a newer version: S is then a throw-away table, nothing is saved
local ctx = {}          -- build, day, char (index into S.chars)

---One clean field of a ";" line: no separators, no line breaks.
function Store.clean(v)
  if v == nil then return "" end
  if type(v) == "boolean" then return v and "1" or "0" end
  if type(v) == "number" then
    if v == floor(v) and v > -1e15 and v < 1e15 then return string.format("%.0f", v) end
    return tostring(v)
  end
  return (tostring(v):gsub("[;|\r\n]", " "))
end
local clean = Store.clean

-- ---- opening and healing ---------------------------------------------------------------------------------------

local function tableAt(t, key)
  if type(t[key]) ~= "table" then t[key] = {} end
  return t[key]
end

local function keepStrings(list, cap)
  local out = {}
  for _, line in ipairs(list) do
    if type(line) == "string" then out[#out + 1] = line end
  end
  local over = #out - cap
  if over > 0 then
    local cut = {}
    for i = over + 1, #out do cut[#cut + 1] = out[i] end
    out = cut
  end
  return out
end

---The clean-up at load (ticket M1-055): take out of a saved store the keys of Store.DEAD, which nothing reads any
---more. Every other key is left as it is. Returns the names of the keys taken out ("seen.item", "fix", ...).
function Store.dropDead(s)
  local gone = {}
  if type(s) ~= "table" then return gone end
  for _, key in ipairs(Store.DEAD.top) do
    if s[key] ~= nil then s[key], gone[#gone + 1] = nil, key end
  end
  for _, part in ipairs({ "seen", "sweep" }) do
    if type(s[part]) == "table" then
      for _, key in ipairs(Store.DEAD[part]) do
        if s[part][key] ~= nil then s[part][key], gone[#gone + 1] = nil, part .. "." .. key end
      end
    end
  end
  return gone
end

local function heal(s, random)
  s.v = V
  if type(s.id) ~= "number" then
    local ok, n = pcall(random or function() return 0 end)
    s.id = (ok and type(n) == "number") and floor(n) or 0
  end
  Store.dropDead(s)
  for _, key in ipairs({ "chars", "seen", "sweep" }) do tableAt(s, key) end
  for _, name in ipairs(Store.SEEN) do tableAt(s.seen, name) end
  s.chars = keepStrings(s.chars, 200)
  -- NPC lines recorded under another rule (an older version's) are not kept; then lines of a kind the switches do
  -- not allow are not kept ("kind|text"; anything of another shape goes too)
  if s.speechRule ~= Store.SPEECH_RULE then
    if next(s.seen.speech) ~= nil then s.seen.speech = {} end
    s.speechRule = Store.SPEECH_RULE
  end
  for key, rec in pairs(s.seen.speech) do
    local kept = {}
    if type(rec) == "table" and type(rec.lines) == "table" then
      for _, line in ipairs(rec.lines) do
        if type(line) == "string" and Store.speechAllowed(line:match("^([^|]*)|")) then kept[#kept + 1] = line end
      end
    end
    if #kept == 0 then s.seen.speech[key] = nil else rec.lines = kept end
  end
  for name, rec in pairs(s.sweep) do
    if type(rec) ~= "table" then s.sweep[name] = nil end
  end
  if s.on ~= false then s.on = nil end
  if s.export ~= true then s.export = nil end      -- the export is on only when the player turned it on (Export.lua)
end

---Heal `saved` (or make a new store) and use it. Returns the table the game must keep, and whether it is written
---to: a table saved by a newer version is handed back untouched and a throw-away one is used for this session.
function Store.open(saved, random)
  ctx = {}
  if type(saved) == "table" and type(saved.v) == "number" and saved.v > V then
    locked = true
    S = {}
    heal(S, function() return 0 end)
    return saved, false
  end
  locked = false
  if type(saved) ~= "table" then saved = {} end
  heal(saved, random)
  S = saved
  return saved, true
end

-- A table that holds data: anything but empty tables and a version number "v" (the shapes a load makes up front).
local function holdsData(t)
  if type(t) ~= "table" then return false end
  for k, v in pairs(t) do
    if type(v) == "table" then
      if holdsData(v) then return true end
    elseif k ~= "v" then
      return true
    end
  end
  return false
end
Store.holdsData = holdsData

---Carry a saved table over from the old spelling of the name (KeboldDB..., until 2026-12-13) to the new one
---(ticket M1-054). The old table moves only when the new one is missing or holds no data; the old global is cleared
---only after a successful move; when both hold data the new is kept, the old is left untouched and say() is called
---once. No game call: the caller (Collect.lua) reads both globals and, on "moved", sets the new one to the table
---returned and clears the old one. -> "moved", the table to keep | "kept-both" | "nothing" | "failed"
function Store.carryOver(old, new, oldName, say)
  if not holdsData(old) then return "nothing" end
  if holdsData(new) then
    if type(say) == "function" then
      say(("Kobold DB: saved data under both the old name (%s) and the new one; the new one is used, the old one is left untouched."):format(tostring(oldName)))
    end
    return "kept-both"
  end
  if type(new) ~= "table" then return "moved", old end
  local ok = pcall(function()
    for k in pairs(new) do new[k] = nil end
    for k, v in pairs(old) do new[k] = v end         -- keep the table a reference may already hold
  end)
  if not ok or not holdsData(new) then return "failed" end
  return "moved", new
end

function Store.locked() return locked end
function Store.saved() return S end
function Store.isOn() return S ~= nil and S.on ~= false end
function Store.setOn(on)
  if not S then return end
  if on == false then S.on = false else S.on = nil end
end

---What every reading from now on is stamped with. char is "side;race;class;locale": no name, no realm.
function Store.context(build, day, char)
  ctx.build = tonumber(build)
  ctx.day = tonumber(day)
  ctx.char = Store.charIndex(char)
end

---The index of a "side;race;class;locale" line in saved.chars, added when new. nil for no line.
function Store.charIndex(char)
  if not S or type(char) ~= "string" or char == "" then return nil end
  for i, line in ipairs(S.chars) do
    if line == char then return i end
  end
  if #S.chars >= 200 then return nil end
  S.chars[#S.chars + 1] = char
  return #S.chars
end

---";build;day;charN", the end of every string reading.
function Store.tail()
  return ";" .. clean(ctx.build) .. ";" .. clean(ctx.day) .. ";" .. clean(ctx.char)
end

---The build, day and char of a string reading (numbers, nil where empty), and the reading without its tail.
function Store.tailOf(line)
  if type(line) ~= "string" then return nil end
  local body, b, d, c = line:match("^(.*);([^;]*);([^;]*);([^;]*)$")
  if not body then return nil, nil, nil, line end
  return tonumber(b), tonumber(d), tonumber(c), body
end

---Stamp a table reading with b, d, c.
function Store.stamp(rec)
  rec.b, rec.d, rec.c = ctx.build, ctx.day, ctx.char
  return rec
end

function Store.day() return ctx.day end
function Store.build() return ctx.build end

function Store.seen(name)
  if not S then return {} end
  return tableAt(S.seen, name)
end

function Store.put(name, key, value)
  if not S or key == nil then return end
  tableAt(S.seen, name)[key] = value
end

function Store.count(name)
  local n = 0
  if S and type(S.seen[name]) == "table" then
    for _ in pairs(S.seen[name]) do n = n + 1 end
  end
  return n
end

---Add one distinct text to a short list (gendered wording gives two true readings of one text). Returns the list.
function Store.variant(list, text)
  if type(list) ~= "table" then list = {} end
  if type(text) ~= "string" or text == "" then return list end
  if #text > Store.CAPS.text then text = text:sub(1, Store.CAPS.text) end
  for _, old in ipairs(list) do
    if old == text then return list end
  end
  if #list >= Store.CAPS.variants then table.remove(list, 1) end
  list[#list + 1] = text
  return list
end

function Store.sweep(name)
  if not S then return {} end
  return tableAt(S.sweep, name)
end

