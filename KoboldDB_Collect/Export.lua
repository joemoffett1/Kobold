-- KoboldDB_Collect/Export.lua: the export a player can turn on to send what their collector recorded to the
-- workshop (ticket P3-033; owner's yes of 2026-11-21 to "log exports"). No game call in this file: it only reads
-- the store. See notes/collect.md, "The export".
--
-- OFF until the player types /kdb export on. While it is on, a second saved table, KoboldDBExport, is written at
-- log out beside the store: a copy of the readings a friend may send, and nothing else. The workshop's importer
-- (build/saved_collect.py --friend) reads ONLY that table from a friend's file; with the export off there is no
-- such table and the importer takes nothing.
--
--   Export.isOn()   Export.setOn(true | false)
--   Export.make(scrub) -> the export table, counts       scrub = the reader's own scrubber (Recorders.lua), or nil
--   Export.lines(counts) -> what it holds, as lines for /kdb export
--
-- WHAT IS IN IT: vendor and trainer windows, loot counts, NPCs sighted, NPC names by id, crafts, escort walks, and
-- quest and NPC text (quest windows, gossip, books), each as this collector recorded it on this client.
-- WHAT IS NOT: no character name and no realm (the store never holds one; every text is run through the
-- scrubber once more on the way out, and a text the scrubber was not sure of is left out); nothing of the chat:
-- what NPCs say and emote arrives through the chat and is left out (Export.SPEECH, see below); no copy of the
-- older collectors' readings; no quest log, offers, hand-ins, explored maps, flight points, recipes known,
-- corrections, sweeps or settings; of a trainer line not whether the reader can learn it, and of its link only the
-- item's id.

local K = KoboldDB
if type(K) ~= "table" then return end
local C = K.Collect
if type(C) ~= "table" then return end
local Store = C.Store
if type(Store) ~= "table" then return end
local Export = {}
C.Export = Export

Export.V = 1
-- What NPCs say and emote is NOT exported: such a line can name a player the game marks in no way (notes/collect.md,
-- "The two switches"), and the ticket says the file holds no chat. The owner's later yes is this line.
Export.SPEECH = false

function Export.isOn()
  local S = Store.saved()
  return S ~= nil and not Store.locked() and S.export == true
end

function Export.setOn(on)
  local S = Store.saved()
  if not S or Store.locked() then return false end
  S.export = on and true or nil
  return true
end

local function strings(list, cap)
  local out = {}
  if type(list) ~= "table" then return out end
  for _, v in ipairs(list) do
    if type(v) == "string" and #out < (cap or 400) then out[#out + 1] = v end
  end
  return out
end

-- every text of a list through the scrubber once more; a doubtful one ("? ..") is left out
local function texts(list, scrub, n)
  local out = {}
  if type(list) ~= "table" or not scrub then return out end
  for _, text in ipairs(list) do
    if type(text) == "string" and text:sub(1, 2) ~= "? " then
      local clean = scrub(text)
      if clean and clean:sub(1, 2) ~= "? " then
        if clean ~= text then n.rescrubbed = n.rescrubbed + 1 end
        out[#out + 1] = clean
      else
        n.left = n.left + 1
      end
    else
      n.left = n.left + 1
    end
  end
  return out
end

local function stamped(rec, out)
  out.b, out.d, out.c = rec.b, rec.d, rec.c
  return out
end

-- a trainer line: "name|kind|skill|value|cost|level|taught|line|link" -> the same without `kind` (whether the
-- READER can learn it) and with only the item id of the link
local function trainerLine(line)
  local f, n = {}, 0
  for part in (line .. "|"):gmatch("([^|]*)|") do
    n = n + 1
    f[n] = part
  end
  if n ~= 9 then return nil end
  f[2] = ""
  local item = f[9]:match("item:(%d+)")
  f[9] = item and ("item:" .. item) or ""
  return table.concat(f, "|")
end

---The export: a new table, made from the store as it stands. scrub = nil (the game has not named the character):
---no text is exported at all.
function Export.make(scrub)
  local S = Store.saved()
  if not S or Store.locked() then return nil end
  local n = { vendor = 0, trainer = 0, loot = 0, sight = 0, npcname = 0, craft = 0, trail = 0, qtext = 0, gossip = 0,
    page = 0, speech = 0, rescrubbed = 0, left = 0 }
  local seen = {}
  local function store(name) seen[name] = {} return seen[name], S.seen[name] or {} end

  local out, from = store("vendor")
  for npc, rec in pairs(from) do
    if type(rec) == "table" and type(rec.b) == "number" and type(rec.list) == "table" then   -- read by THIS collector
      out[npc] = stamped(rec, { name = rec.name, at = rec.at, list = strings(rec.list) })
      n.vendor = n.vendor + 1
    end
  end
  out, from = store("trainer")
  for npc, rec in pairs(from) do
    if type(rec) == "table" and type(rec.b) == "number" and type(rec.list) == "table" then
      local list = {}
      for _, line in ipairs(strings(rec.list)) do list[#list + 1] = trainerLine(line) end
      out[npc] = stamped(rec, { name = rec.name, at = rec.at, list = list, partial = rec.partial, tradeskill = rec.tradeskill,
        ranks = rec.ranks })
      n.trainer = n.trainer + 1
    end
  end
  -- counts and walks: strings of numbers (and an NPC's own name), exactly as recorded
  for _, name in ipairs({ "loot", "sight", "craft", "trail" }) do
    out, from = store(name)
    for key, line in pairs(from) do
      if type(line) == "string" then
        out[key] = line
        n[name] = n[name] + 1
      end
    end
  end
  out, from = store("npcname")
  for npc, rec in pairs(from) do
    if type(rec) == "table" and type(rec.lines) == "table" then
      out[npc] = stamped(rec, { lines = strings(rec.lines, 8) })
      n.npcname = n.npcname + 1
    end
  end
  -- text: only with the reader's scrubber at hand
  out, from = store("qtext")
  if scrub then
    for quest, rec in pairs(from) do
      if type(rec) == "table" then
        local q = stamped(rec, { t = rec.t, who = rec.who, whoEnd = rec.whoEnd })
        local any = false
        for _, f in ipairs({ "details", "objectives", "progress", "reward" }) do
          local list = texts(rec[f], scrub, n)
          if #list > 0 then q[f], any = list, true end
        end
        if type(q.t) == "string" then q.t = scrub(q.t) end
        if any then
          out[quest] = q
          n.qtext = n.qtext + 1
        end
      end
    end
  end
  out, from = store("gossip")
  if scrub then
    for key, rec in pairs(from) do
      if type(rec) == "table" then
        local g = stamped(rec, { name = rec.name, text = texts(rec.text, scrub, n) })
        local options = {}
        for _, line in ipairs(strings(rec.options, 40)) do
          local id, text = line:match("^(%d*)|(.*)$")
          local clean = text and text:sub(1, 2) ~= "? " and scrub(text) or nil
          if clean and clean:sub(1, 2) ~= "? " then options[#options + 1] = id .. "|" .. clean end
        end
        if #options > 0 then g.options = options end
        if #g.text > 0 or g.options then
          out[key] = g
          n.gossip = n.gossip + 1
        end
      end
    end
  end
  out, from = store("page")
  if scrub then
    for key, rec in pairs(from) do
      if type(rec) == "table" and type(rec.pages) == "table" and type(key) == "string" then
        local pages, any = {}, false
        for page, text in pairs(rec.pages) do
          local list = texts({ text }, scrub, n)
          if type(page) == "number" and list[1] then pages[page], any = list[1], true end
        end
        -- a title is the key of a book read from the bags; one that changes under the scrubber is left out
        local title = type(rec.title) == "string" and scrub(rec.title) or nil
        if any and (title == rec.title) then
          out[key] = stamped(rec, { title = title, pages = pages })
          n.page = n.page + 1
        end
      end
    end
  end
  if Export.SPEECH == true and scrub then
    out, from = store("speech")
    for key, rec in pairs(from) do
      if type(rec) == "table" and type(rec.lines) == "table" then
        local lines = {}
        for _, line in ipairs(strings(rec.lines, 40)) do
          local kind, text = line:match("^(%a+)|(.*)$")
          local clean = kind and Store.speechAllowed(kind) and scrub(text) or nil
          if clean and clean:sub(1, 2) ~= "? " then lines[#lines + 1] = kind .. "|" .. clean end
        end
        if #lines > 0 then
          out[key] = stamped(rec, { name = rec.name, lines = lines })
          n.speech = n.speech + 1
        end
      end
    end
  end
  local chars = strings(S.chars, 200)
  return { v = Export.V, kind = "export", id = S.id, chars = chars, made = Store.day(), build = Store.build(),
    speechRule = S.speechRule, seen = seen }, n
end

local LABELS = { { "vendor", "vendor windows" }, { "trainer", "trainer windows" }, { "loot", "loot counts" },
  { "sight", "NPCs sighted" }, { "npcname", "NPC names by id" }, { "craft", "crafts" }, { "trail", "escort walks" },
  { "qtext", "quests' texts" }, { "gossip", "NPCs' greetings" }, { "page", "books and plaques" },
  { "speech", "NPCs' spoken lines" } }

---What an export holds, in words, for /kdb export.
function Export.lines(n)
  local parts = {}
  for _, l in ipairs(LABELS) do
    if (n[l[1]] or 0) > 0 then parts[#parts + 1] = n[l[1]] .. " " .. l[2] end
  end
  local lines = { #parts > 0 and ("It holds: " .. table.concat(parts, ", ") .. ".") or "It holds nothing yet: nothing has been recorded." }
  lines[#lines + 1] = "It holds no character name, no realm and nothing of the chat"
    .. (n.left > 0 and (" (" .. n.left .. " texts the collector was not sure of are left out).") or ".")
  return lines
end
