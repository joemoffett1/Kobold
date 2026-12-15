-- KoboldDB_Collect/Scrub.lua: puts the reader's name, class and race back as markers, so a recorded text holds
-- nothing about the character that read it (plan 3.19). No game call in this file.
--
--   local scrub = Scrub.make({ names = { "Kobold" }, classes = { "Warrior" }, races = { "Night Elf" } })
--   local text, doubtful = scrub("Well met, Kobold. A warrior, are you?")   --> "Well met, $N. A $c, are you?", false
--
-- A name goes wherever its letters stand, in any letter case, also inside a longer word; then `doubtful` is true
-- (nothing personal is left, but letters that were never the name may be gone). A class or race goes only as a
-- whole word, with or without a plural or possessive ending.

local K = KoboldDB
if type(K) ~= "table" then return end
local C = K.Collect
if type(C) ~= "table" then
  C = {}
  K.Collect = C
end
local Scrub = {}
C.Scrub = Scrub

local char, byte = string.char, string.byte

---Lower case with the same number of bytes: ASCII, the Latin-1 capitals and the Cyrillic capitals (UTF-8).
function Scrub.fold(s)
  s = s:lower()
  if not s:find("[\195\208]") then return s end
  s = s:gsub("\195([\128-\158])", function(c)
    local b = byte(c)
    if b == 151 then return nil end          -- the multiplication sign has no lower case
    return "\195" .. char(b + 32)
  end)
  s = s:gsub("\208([\160-\175])", function(c) return "\209" .. char(byte(c) - 32) end)
  s = s:gsub("\208([\144-\159])", function(c) return "\208" .. char(byte(c) + 32) end)
  s = s:gsub("\208\129", "\209\145")
  return s
end
local fold = Scrub.fold

local function isLetter(s, i)
  if i < 1 or i > #s then return false end
  local b = byte(s, i)
  return b >= 128 or (b >= 65 and b <= 90) or (b >= 97 and b <= 122)
end

local function isUpper(s, i)
  local b = byte(s, i)
  if b >= 65 and b <= 90 then return true end
  if b >= 97 and b <= 122 then return false end
  if b == 195 then
    local n = byte(s, i + 1)
    return n ~= nil and n >= 128 and n <= 158
  end
  if b == 208 then
    local n = byte(s, i + 1)
    return n ~= nil and (n == 129 or (n >= 144 and n <= 175))
  end
  return false
end

local function wordList(list)
  local out, seen = {}, {}
  if type(list) == "string" then list = { list } end
  if type(list) ~= "table" then return out end
  for _, w in pairs(list) do
    if type(w) == "string" then
      w = w:match("^%s*(.-)%s*$")
      local f = fold(w)
      if #w >= 2 and not seen[f] then
        seen[f] = true
        out[#out + 1] = f
      end
    end
  end
  table.sort(out, function(a, b)
    if #a ~= #b then return #a > #b end   -- the longest first: "Night Elf" before "Elf"
    return a < b
  end)
  return out
end

-- Does a plural or possessive ending follow at i ("s", "es", "'s"), with no letter after it?
local function endingAt(folded, i)
  for _, tail in ipairs({ "'s", "es", "s" }) do
    if folded:sub(i, i + #tail - 1) == tail and not isLetter(folded, i + #tail) then return true end
  end
  return false
end

-- Replace every stand of `word` (already folded) in text. whole = only as a word. Returns the text, how many
-- were replaced and how many of those stood inside a longer word.
local function replace(text, word, upper, lower, whole)
  local folded = fold(text)
  local out, at, n, inside = {}, 1, 0, 0
  local from = 1
  while true do
    local a, b = folded:find(word, from, true)
    if not a then break end
    local before, after = isLetter(folded, a - 1), isLetter(folded, b + 1)
    -- a marker we wrote earlier is not text: "$N" must not be read as a letter before or after
    local take = true
    if whole then
      take = not before and (not after or endingAt(folded, b + 1))
    end
    if take then
      out[#out + 1] = text:sub(at, a - 1)
      out[#out + 1] = (lower and not isUpper(text, a)) and lower or upper
      at = b + 1
      n = n + 1
      if not whole and (before or after) then
        -- a possessive or plural ending is still the name, not a longer word
        if before or not endingAt(folded, b + 1) then inside = inside + 1 end
      end
      from = b + 1
    else
      from = a + 1
    end
  end
  if n == 0 then return text, 0, 0 end
  out[#out + 1] = text:sub(at)
  return table.concat(out), n, inside
end

---Make a scrubber for one reader. who = { names = {..}, classes = {..}, races = {..} } (strings or lists).
---Returns scrub(text) -> text, doubtful; nil when there is no name to scrub (then nothing may be recorded).
function Scrub.make(who)
  if type(who) ~= "table" then return nil end
  local names, classes, races = wordList(who.names), wordList(who.classes), wordList(who.races)
  if #names == 0 then return nil end
  return function(text)
    if type(text) ~= "string" or text == "" then return text, false end
    local doubtful = false
    for _, name in ipairs(names) do
      local n, inside
      text, n, inside = replace(text, name, "$N", nil, false)
      if inside > 0 then doubtful = true end
    end
    for _, word in ipairs(races) do text = replace(text, word, "$R", "$r", true) end
    for _, word in ipairs(classes) do text = replace(text, word, "$C", "$c", true) end
    return text, doubtful
  end
end

---Does `text` still hold one of these words, in any letter case? (What the tests and the copy check with.)
function Scrub.holds(text, words)
  if type(text) ~= "string" then return false end
  local folded = fold(text)
  for _, w in ipairs(wordList(words)) do
    if folded:find(w, 1, true) then return true end
  end
  return false
end

-- The game's English names of the original races and classes by id, for scrubbing readings an older collector
-- stored with ids only (Candle's chars). Blizzard's names, as the client shows them.
Scrub.RACE = { [1] = "Human", [2] = "Orc", [3] = "Dwarf", [4] = "Night Elf", [5] = "Undead", [6] = "Tauren",
  [7] = "Gnome", [8] = "Troll" }
Scrub.CLASS = { [1] = "Warrior", [2] = "Paladin", [3] = "Hunter", [4] = "Rogue", [5] = "Priest", [7] = "Shaman",
  [8] = "Mage", [9] = "Warlock", [11] = "Druid" }
