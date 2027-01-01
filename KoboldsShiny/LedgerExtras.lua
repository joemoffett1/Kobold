-- Kobold's Shiny: things around the window
--   * where a recipe is learned: trainers for your faction with a map pin, and where a recipe item comes from
--     (Kobold DB's places through SharedData.lua, with what the game showed at trainers and vendors on top)
--   * the selected recipe's cost, sale and profit at the profession window: a block inside the recipe pane
--     (LedgerPane.lua, the default) or the older strip above the window (settings().strip = "pane" | "top" | "off")
--   * a few lines on item tooltips: the scanned price, what making it costs, what a recipe item teaches
-- All of it only reads and shows. Each part is wrapped so that a client that lacks a function loses that part only.

local NS = KoboldsShinyNS
if not NS then return end
local UI = KoboldsShinyUI
local E = NS.E
local floor, max, min = math.floor, math.max, math.min
local DIM, RED, GOLD, WHITE, GREEN = NS.DIM, NS.RED, NS.GOLD, NS.WHITE, NS.GREEN
local money, itemName, settings, try = NS.money, NS.itemName, NS.settings, NS.try

local function signed(v)
  if v == nil then return DIM .. "-|r" end
  if v >= 0 then return GREEN .. "+" .. money(v) .. "|r" end
  return RED .. "-" .. money(-v) .. "|r"
end

-- ---- where a recipe is learned ------------------------------------------------------------------------------------

-- Kobold DB's places and prices as Shiny-owned copies (SharedData.lua); nil when they could not be read.
local function where()
  return type(KoboldsShinyWhere) == "table" and KoboldsShinyWhere or nil
end

-- "A", "H" or nil when the game does not say
local function mySide()
  if NS.side then return NS.side() end   -- the side plans are made for: the "Plan for" profile's, else the character's
  local f = try(UnitFactionGroup, "player")
  return (f == "Alliance" and "A") or (f == "Horde" and "H") or nil
end

-- Whether the side `mine` can use someone on side `side` ("B", "" and nil: both sides, or nobody said).
local function usable(side, mine)
  return side == "B" or side == "" or side == nil or mine == nil or side == mine
end
local function open(side) return usable(side, mySide()) end

-- Every way a recipe is learned: Kobold DB's list, else the recipe's own method. A recipe can have several (a
-- trainer and a recipe item, or two recipe items).
local METHOD = { T = "trainer", R = "item", A = "automatic" }
local function pathsOf(r)
  local W = where()
  local list = W and W.paths(r.id)
  if list and #list > 0 then return list end
  local m = METHOD[r.src]
  if not m and r.src == "?" and NS.gameTrainers then   -- nobody knows the way, but a trainer window listed it
    for _, g in pairs(NS.gameTrainers()) do
      if g.spells[r.id] then return { { method = "trainer", skill = NS.seenSkill(r.id) or r.learn, fee = NS.seenFee(r.id, mySide()) } } end
    end
  end
  if not m then return {} end
  return { { method = m, item = (r.pat or 0) > 0 and r.pat or nil, skill = r.learn, fee = r.fee } }
end
NS.pathsOf = pathsOf

-- The recipe items that teach a recipe, the recipe's own first.
local function itemsOf(r)
  local out, has = {}, {}
  if (r.pat or 0) > 0 then out[1], has[r.pat] = r.pat, true end
  for _, p in ipairs(pathsOf(r)) do
    if p.method == "item" and p.item and not has[p.item] then
      has[p.item] = true
      out[#out + 1] = p.item
    end
  end
  return out
end
NS.recipeItemsOf = itemsOf

-- Where the player stands, as a world position, for "nearest first"; nil when the game or the data cannot say.
local function playerSpot()
  local W = where()
  if not (W and C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
  local map = try(C_Map.GetBestMapForUnit, "player")
  local pos = map and try(C_Map.GetPlayerMapPosition, map, "player") or nil
  if type(pos) ~= "table" then return nil end
  local x, y = pos.x, pos.y
  if type(pos.GetXY) == "function" then
    local ok, a, b = pcall(pos.GetXY, pos)
    if ok then x, y = a, b end
  end
  if type(x) ~= "number" or type(y) ~= "number" then return nil end
  local inst, north, west = W.world(map, x * 100, y * 100)
  if not inst then return nil end
  return { inst = inst, north = north, west = west }
end

local function distance(spot, p)
  if not (spot and p.map and p.x and p.y) then return nil end
  local inst, north, west = where().world(p.map, p.x, p.y)
  if inst == nil or inst ~= spot.inst then return nil end
  return math.sqrt((north - spot.north) ^ 2 + (west - spot.west) ^ 2)
end

-- Puts a trainer or seller on one of his places: the nearest one his side lets the player use, else the first
-- with a position. A place without a map id and a position gives no pin and no distance (nothing is guessed).
local function settle(n, spot, mine)
  local best, bestD, any
  for _, p in ipairs(n.points or {}) do
    if p.map and p.x and p.y then
      any = any or p
      if usable(p.side or n.side, mine) then
        local d = distance(spot, p)
        if not best or (d and (not bestD or d < bestD)) then best, bestD = p, d end
      end
    end
  end
  best = best or any
  if best then
    n.map, n.x, n.y, n.dist = best.map, best.x, best.y, bestD
    if best.zone and best.zone ~= "" then n.zone = best.zone end
  end
  return n
end

-- Trainers the collector has read in game: npc id -> { name, zone, map, x, y, side, partial, spells = { [spell id] =
-- { skill, fee, level } } }. A full reading is exactly what that trainer teaches, whatever the shared lists say; a
-- reading the collector marked `partial` (the window's filters could not be read, so it may leave recipes out)
-- adds what it showed and takes nothing away. The fee is what the game asked that character.
local game, gameStamp
local function gameTrainers()
  local t = NS.collected().trainers
  if type(t) ~= "table" then return {} end
  local stamp = 0
  for _, rec in pairs(t) do stamp = stamp + (type(rec) == "table" and tonumber(rec.time) or 1) + 0.001 end
  if game and gameStamp == stamp then return game end
  game, gameStamp = {}, stamp
  local W = where()
  for id, rec in pairs(t) do
    id = tonumber(id)
    if id and type(rec) == "table" and type(rec.list) == "table" then
      local spells, any = {}, false
      for _, line in ipairs(rec.list) do
        local f = NS.fieldsOf(line, "|")
        local s = tonumber((f[7] or ""):match("^1:(%d+)"))
        if s then
          spells[s] = { skill = tonumber(f[4]), fee = tonumber(f[5]), level = tonumber(f[6]) }
          any = true
        end
      end
      if any then
        local w = NS.fieldsOf(rec.where, ";")
        local shared = W and W.npc and W.npc(id) or nil
        local who = type(rec.player) == "string" and rec.player:match("^(%a+);") or nil
        local zone, map, x, y = w[1] or "", tonumber(w[2]), tonumber(w[3]), tonumber(w[4])
        game[id] = { npc = id, id = id, name = rec.name or (shared and shared.name) or "?", zone = zone, map = map, x = x, y = y,
          points = (map and x and y) and { { map = map, x = x, y = y, zone = zone } } or {},
          spells = spells, seen = true, partial = rec.partial == true or nil,
          side = (shared and shared.sideKnown and shared.side) or (who == "Alliance" and "A") or (who == "Horde" and "H") or "B" }
      end
    end
  end
  return game
end

-- What learning a spell at a trainer the game showed costs: the cheapest fee read in game at a trainer the side
-- `mine` can use, nil when none was read.
local function seenFee(spell, mine)
  local best
  for _, g in pairs(gameTrainers()) do
    local s = g.spells[spell]
    if s and s.fee and usable(g.side, mine) and (not best or s.fee < best) then best = s.fee end
  end
  return best
end
NS.seenFee = seenFee

-- The skill a spell is learned at, as a trainer window showed it in game (the lowest seen); nil when never read.
function NS.seenSkill(spell)
  local best
  for _, g in pairs(gameTrainers()) do
    local s = g.spells[spell]
    if s and s.skill and (not best or s.skill < best) then best = s.skill end
  end
  return best
end
NS.gameTrainers = gameTrainers

-- Every trainer known to teach a recipe, both sides, and whether the list is only the profession's trainers (the
-- recipe is taught at a trainer but nobody knows which). A trainer read in game is listed by what he really
-- teaches, with the fee and skill the game showed.
local function allTrainers(r)
  local W = where()
  local read = gameTrainers()
  local out = {}
  for _, t in ipairs(W and W.teachers(r.id) or {}) do
    local g = t.npc and read[t.npc]
    if not g or (g.partial and not g.spells[r.id]) then out[#out + 1] = t end
  end
  local ids = {}
  for id, g in pairs(read) do
    if g.spells[r.id] then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local g, s = read[id], read[id].spells[r.id]
    out[#out + 1] = { npc = id, id = id, name = g.name, zone = g.zone, map = g.map, x = g.x, y = g.y, points = g.points,
      side = g.side, seen = true, skill = s.skill, fee = s.fee, level = s.level }
  end
  if #out > 0 or not W then return out, false end
  local line = NS.data().line[r.prof]
  local general = line and W.contacts(line) or {}
  return general, #general > 0
end

-- Is n on the map you are on (or a smaller map inside it: a cave, a building)? The map id is the same in every
-- language, so names are compared only on a client that cannot say which map you are on.
local function hereTest(list)
  local hereMap = C_Map and try(C_Map.GetBestMapForUnit, "player") or nil
  local here = try(GetRealZoneText) or ""
  if hereMap and C_Map and C_Map.GetMapInfo then
    local has = {}
    for _, n in ipairs(list) do
      for _, p in ipairs(n.points or {}) do if p.map then has[p.map] = true end end
      if n.map then has[n.map] = true end
    end
    local id, hops = hereMap, 0
    while id and not has[id] and hops < 8 do
      local info = try(C_Map.GetMapInfo, id)
      id = type(info) == "table" and tonumber(info.parentMapID) or nil
      if id == 0 then id = nil end
      hops = hops + 1
    end
    if id and has[id] then hereMap = id end
  end
  return function(n)
    if hereMap then
      if n.map == hereMap then return true end
      for _, p in ipairs(n.points or {}) do if p.map == hereMap then return true end end
      return false
    end
    return n.zone == here
  end
end

-- Here first, then the nearest (where the game and the data both give a position), then by zone and name; people
-- with no known place last.
local function nearestFirst(list)
  local isHere = hereTest(list)
  table.sort(list, function(a, b)
    local ah, bh = isHere(a), isHere(b)
    if ah ~= bh then return ah end
    if (a.dist ~= nil) ~= (b.dist ~= nil) then return a.dist ~= nil end
    if a.dist and b.dist and a.dist ~= b.dist then return a.dist < b.dist end
    local az, bz = a.zone or "", b.zone or ""
    if (az == "") ~= (bz == "") then return bz == "" end
    if az ~= bz then return az < bz end
    if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
    return (a.npc or 0) < (b.npc or 0)
  end)
  return list
end

-- Trainers that teach a recipe: the ones your side can use (nearest first), how many only the other side can use,
-- and whether this is only the profession's trainers (which one teaches it is not known).
local function trainersOf(r)
  local mine = mySide()
  local list, general = allTrainers(r)
  local out, other = {}, 0
  local spot = playerSpot()
  for _, n in ipairs(list) do
    if usable(n.side, mine) then out[#out + 1] = settle(n, spot, mine) else other = other + 1 end
  end
  return nearestFirst(out), other, general
end

local function whereIs(n)
  return (n.zone and n.zone ~= "") and n.zone or "place not known"
end

-- Vendors the collector has read in game: npc id -> { name, zone, map, x, y, who ("A" / "H" = the faction of the
-- character that opened him), items = { [item id] = { price = copper for one, left = number in stock or nil when
-- unlimited, other = true when the game asks for something besides money } } }.
-- The price is what the game showed that character, so a reputation discount is already in it.
local shop, shopStamp
local function gameVendors()
  local t = NS.collected().merchants
  if type(t) ~= "table" then return {} end
  local stamp = 0
  for _, rec in pairs(t) do stamp = stamp + (type(rec) == "table" and tonumber(rec.time) or 1) + 0.001 end
  if shop and shopStamp == stamp then return shop end
  shop, shopStamp = {}, stamp
  for id, rec in pairs(t) do
    id = tonumber(id)
    if id and type(rec) == "table" and type(rec.list) == "table" then
      local items = {}
      for _, line in ipairs(rec.list) do
        local f = NS.fieldsOf(line, "|")   -- text out of the saved file: anything else gives no fields
        local item, price, stack, left = tonumber(f[1]), tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
        if item then
          if not stack or stack < 1 then stack = 1 end
          items[item] = { price = price and price / stack or nil, left = (left and left >= 0) and left or nil, other = f[6] == "1" }
        end
      end
      local w = NS.fieldsOf(rec.where, ";")
      local who = type(rec.player) == "string" and rec.player:match("^(%a+);") or nil
      shop[id] = { id = id, name = rec.name or "?", zone = w[1] or "", map = tonumber(w[2]), x = tonumber(w[3]), y = tonumber(w[4]),
        items = items, who = (who == "Alliance" and "A") or (who == "Horde" and "H") or nil }
    end
  end
  return shop
end

-- Where one recipe item comes from: { { kind, name, zone, side, price, ... }, ... }. kind: "v" sold by a vendor,
-- "d" drops from a creature, "p" pickpocketed, "s" skinned, "q" a quest reward, "o" found in a chest or container,
-- "c" made by a craft, "w" a world drop, "x" another way.
-- A vendor read in game that sells it comes first, with the game's own price, place and stock (seen = true, plus
-- map, x, y, left, other); he replaces Kobold DB's row for the same vendor. His side is Kobold DB's when it states
-- one, else the faction of the character that read him (sideGuess = true). A vendor of Kobold DB's list that was
-- read in game and did NOT list the item is kept and marked `gone`: a limited item may be sold out (it comes back),
-- an unlimited one is not sold there now (that reading wins over every list).
-- A vendor row's price is for one: the recorded price when there is one, else the game's list price (list = true).
local function sourcesOf(r, item)
  item = item or r.pat or 0
  local W = where()
  local out, rest = {}, {}
  local byNpc, byName = {}, {}
  if item > 0 then
    for _, v in pairs(gameVendors()) do
      local it = v.items[item]
      if it then
        out[#out + 1] = { kind = "v", npc = v.id, name = v.name, zone = v.zone, map = v.map, x = v.x, y = v.y,
          points = (v.map and v.x and v.y) and { { map = v.map, x = v.x, y = v.y, zone = v.zone } } or {},
          price = it.price, left = it.left, other = it.other, seen = true, side = v.who or "B", sideGuess = true, item = item }
        byNpc[v.id], byName[v.name] = out[#out], out[#out]
      else
        byNpc[v.id] = false   -- visited, the item was not on his list
        if byName[v.name] == nil then byName[v.name] = false end
      end
    end
  end
  local base = W and item > 0 and W.base(item) or nil
  for _, s in ipairs(W and item > 0 and W.sources(item) or {}) do
    if s.kind == "v" then
      local seen
      if s.npc then seen = byNpc[s.npc] else seen = byName[s.name] end
      if seen then
        -- Kobold DB knows his side; one character's visit only shows that his own faction can buy there
        if s.sideKnown then seen.side, seen.sideGuess = s.side, nil end
        seen.limited, seen.stock = s.limited, s.stock
      else
        local row = {}
        for k, v in pairs(s) do row[k] = v end
        row.item, row.gone = item, seen == false or nil
        if row.price == nil and base ~= nil then row.price, row.list = base, true end
        rest[#rest + 1] = row
      end
    else
      local row = {}
      for k, v in pairs(s) do row[k] = v end
      row.item = item
      rest[#rest + 1] = row
    end
  end
  table.sort(out, function(a, b2)
    local ao, bo = open(a.side), open(b2.side)
    if ao ~= bo then return ao end
    if (a.other or false) ~= (b2.other or false) then return not a.other end   -- money alone before "and another cost"
    local ap, bp = a.price or math.huge, b2.price or math.huge
    if ap ~= bp then return ap < bp end
    return a.name < b2.name
  end)
  -- Kobold DB's vendors: nearest first where a position is known, Kobold DB's order otherwise
  local spot = playerSpot()
  local mine = mySide()
  local vendors, others = {}, {}
  for _, s in ipairs(rest) do
    if s.kind == "v" then vendors[#vendors + 1] = settle(s, spot, mine) else others[#others + 1] = s end
  end
  if spot then
    local order = {}
    for i, s in ipairs(vendors) do order[s] = i end
    table.sort(vendors, function(a, b2)
      if (a.dist ~= nil) ~= (b2.dist ~= nil) then return a.dist ~= nil end
      if a.dist and b2.dist and a.dist ~= b2.dist then return a.dist < b2.dist end
      return order[a] < order[b2]
    end)
  end
  for _, s in ipairs(vendors) do out[#out + 1] = s end
  for _, s in ipairs(others) do out[#out + 1] = s end
  return out
end

-- All the sources of all the recipe items that teach a recipe.
local function allSources(r)
  local items = itemsOf(r)
  if #items <= 1 then return sourcesOf(r, items[1]) end
  local out = {}
  for _, item in ipairs(items) do
    for _, s in ipairs(sourcesOf(r, item)) do out[#out + 1] = s end
  end
  return out
end

-- Can this vendor row be counted on for a price? A vendor this side can use, for money alone, who has a name, and
-- whom a visit did not find without it (a limited item that was sold out still counts: it comes back).
local function buyable(s, mine)
  return s.kind == "v" and usable(s.side, mine) and not s.other and s.name ~= nil and s.price ~= nil
    and not (s.gone and not s.limited)
end
NS.buyable = buyable

-- The cheapest price in copper at which this character's side can buy a recipe item from a vendor: prices read in
-- game first (they already include the reading character's reputation discount), else Kobold DB's recorded price,
-- else the game's list price. Also returns the source entry. 0 is a real price; nil when no vendor this side can
-- use sells it for money alone at a known price.
function NS.vendorPrice(r, item)
  local best, listed
  local mine = mySide()
  for _, s2 in ipairs(sourcesOf(r, item)) do
    if buyable(s2, mine) then
      if s2.seen then
        if not best or s2.price < best.price then best = s2 end
      elseif not listed or s2.price < listed.price then
        listed = s2
      end
    end
  end
  best = best or listed
  if best then return best.price, best end
  return nil
end

-- Whether a recipe can only be learned by the side that `faction` ("A" / "H") is not: on every way to learn it
-- every trainer, or every vendor and quest, belongs to the other side.
local function lockedFor(r, faction)
  if faction ~= "A" and faction ~= "H" then return false end
  local any = false
  for _, p in ipairs(pathsOf(r)) do
    if p.method == "trainer" then
      local list, general = allTrainers(r)
      if general or #list == 0 then return false end
      for _, n in ipairs(list) do if usable(n.side, faction) then return false end end
      any = true
    elseif p.method == "item" then
      local list = sourcesOf(r, p.item)
      if #list == 0 then return false end
      for _, s in ipairs(list) do
        -- sideGuess: a vendor only known from a visit by a character of the other faction may well be neutral
        if (s.kind ~= "v" and s.kind ~= "q") or usable(s.side, faction) or s.sideGuess then return false end
      end
      any = true
    else
      return false
    end
  end
  return any
end
NS.lockedFor = lockedFor

-- A recipe only the other faction can get.
function NS.factionLocked(r)
  local mine = mySide()
  if not mine then return false end
  return lockedFor(r, mine)
end

local function coords(n)
  return (n.x and n.y) and string.format(" (%.0f, %.0f)", n.x, n.y) or ""
end

local KIND_TEXT = { d = "Drops from ", p = "Pickpocketed from ", s = "Skinned from ", o = "Found in ", c = "Made with " }
local KIND_BARE = { d = "A drop", p = "Pickpocketed", s = "Skinned", o = "Found in a container", c = "Made by a craft" }
local function sourceText(s)
  if s.kind == "v" then
    local stock = ""
    if s.gone then
      stock = s.limited and ", sold out when you visited (limited stock)" or ", not on his list when you visited"
    elseif s.left then
      stock = ", limited stock (" .. s.left .. " when you visited)"
    elseif s.limited then
      stock = ", limited stock" .. ((s.stock and s.stock > 0) and (" (" .. s.stock .. " at a time)") or "")
    end
    return "Sold by " .. (s.name or "a vendor") .. ((s.zone and s.zone ~= "") and (", " .. s.zone) or "") .. coords(s)
      .. (s.price and (" for " .. money(s.price)) or "") .. (s.other and " and another cost" or "") .. stock
  elseif KIND_TEXT[s.kind] then
    if not s.name then return KIND_BARE[s.kind] end
    return KIND_TEXT[s.kind] .. s.name .. ((s.zone and s.zone ~= "") and (", " .. s.zone) or "")
  elseif s.kind == "q" then
    return "Quest: " .. (s.name or "a quest") .. ((s.level and s.level ~= "") and (" (level " .. s.level .. ")") or "")
  elseif s.kind == "w" then
    return s.name or "World drop"
  end
  return s.name or "Another way to get it"
end
NS.sourceText = sourceText

-- The trainers' block of one recipe, as plain lines (at most `max`).
local function trainerLines(r, max)
  local out = {}
  local list, other, general = trainersOf(r)
  if general and #list > 0 then out[#out + 1] = "Which " .. r.prof .. " trainer teaches it is not known. Trainers:" end
  for i, n in ipairs(list) do
    if i > max then
      out[#out + 1] = DIM .. "and " .. (#list - max) .. " more trainers|r"
      break
    end
    out[#out + 1] = (general and "   " or "Trainer: ") .. n.name .. ", " .. whereIs(n) .. coords(n)
  end
  if not general and #list == 0 and other > 0 then out[#out + 1] = RED .. "Only the other faction's trainers teach this.|r" end
  return out
end

-- The recipe items of a recipe that nobody knows a source for yet. Kobold DB lists every recipe item it can, so an
-- empty list means "not known yet", never "nothing to know".
local function unknownItems(r)
  local out = {}
  for _, item in ipairs(itemsOf(r)) do
    if #sourcesOf(r, item) == 0 then out[#out + 1] = item end
  end
  return out
end
local function unknownText(item)
  local name = itemName and itemName(item) or nil
  return "Where to get " .. ((type(name) == "string" and name ~= "") and name or "the recipe item") .. " is not known yet."
end

-- Plain lines for a tooltip: the trainers, then where the recipe item comes from.
function NS.whereLines(r)
  local out = {}
  local hasTrainer, hasItem = false, false
  for _, p in ipairs(pathsOf(r)) do
    if p.method == "trainer" then hasTrainer = true elseif p.method == "item" then hasItem = true end
  end
  if hasTrainer then
    for _, line in ipairs(trainerLines(r, 4)) do out[#out + 1] = line end
  end
  if hasItem then
    for i, s in ipairs(allSources(r)) do
      if i > 6 then break end
      out[#out + 1] = ((s.kind == "v" or s.kind == "q") and not open(s.side)) and (DIM .. sourceText(s) .. " (other faction)|r") or sourceText(s)
    end
    for _, item in ipairs(unknownItems(r)) do out[#out + 1] = DIM .. unknownText(item) .. "|r" end
  end
  return out
end

-- Puts the game's own map pin on a trainer or vendor, or says where he is when there is no place to pin. Only a
-- map id and a position from the data or from the game make a pin; a zone's name alone never does.
function NS.pin(n)
  local id = (n.map and n.x and n.y) and n.map or nil
  if id and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
    local ok = pcall(function()
      C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(id, n.x / 100, n.y / 100))
      if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    end)
    if ok then
      NS.say("Map pin set on " .. n.name .. ", " .. whereIs(n) .. coords(n) .. ".")
      return true
    end
  end
  NS.say(n.name .. ": " .. whereIs(n) .. coords(n) .. " (no map pin could be set).")
  return false
end
local function pinnable(n) return n.map ~= nil and n.x ~= nil and n.y ~= nil end
NS.pinnable = pinnable

-- Where to go to learn a recipe: the first trainer (else vendor) with a place to pin, else the first one. Returns
-- the target, "trainer" | "vendor", and "Name, Zone".
function NS.learnPlace(r)
  local target, first, word
  for _, p in ipairs(pathsOf(r)) do
    if p.method == "trainer" and not target then
      for _, n in ipairs((trainersOf(r))) do
        if not first then first, word = n, "trainer" end
        if pinnable(n) then target, word = n, "trainer" break end
      end
    elseif p.method == "item" and not target then
      for _, s in ipairs(sourcesOf(r, p.item)) do
        if s.kind == "v" then
          if not first then first, word = s, "vendor" end
          if pinnable(s) then target, word = s, "vendor" break end
        end
      end
    end
  end
  target = target or first
  if not target then return nil end
  return target, word, (target.name or "?") .. ((target.zone and target.zone ~= "") and (", " .. target.zone) or "")
end

-- A profession's next rank at a skill break (75, 150, 225): its name and the nearest trainer of this side who
-- teaches it, with his fee when known. nil when the data has no ranks for the profession.
function NS.rankAt(prof, at)
  local W = where()
  local line = NS.data().line[prof]
  if not (W and line) then return nil end
  local ranks = W.ranks(line)
  local rank = ranks[math.floor(at / 75) + 1]   -- at 75 the second rank (Journeyman), at 150 the third, at 225 the fourth
  if not rank then return nil end
  local mine, spot = mySide(), playerSpot()
  local list = {}
  for _, t in ipairs(W.teachers(rank.spell)) do
    if usable(t.side, mine) then list[#list + 1] = settle(t, spot, mine) end
  end
  nearestFirst(list)
  return { name = rank.name, spell = rank.spell, trainer = list[1], fee = list[1] and list[1].fee }
end

-- Lines for the details pane: a trainer or vendor with a known place sets a map pin when clicked (and carries a
-- small map picture to say so).
local MAP_ICON = "Interface\\Icons\\INV_Misc_Map_01"
function NS.whereRows(r, all)
  local out = {}
  local hasTrainer, hasItem = false, false
  for _, p in ipairs(pathsOf(r)) do
    if p.method == "trainer" then hasTrainer = true elseif p.method == "item" then hasItem = true end
  end
  if hasTrainer then
    local list, other, general = trainersOf(r)
    if general and #list > 0 then out[#out + 1] = { left = DIM .. "   which " .. r.prof .. " trainer teaches it is not known:|r" } end
    for i, n in ipairs(list) do
      if not all and i > 8 then
        out[#out + 1] = { left = DIM .. "   and " .. (#list - 8) .. " more|r" }
        break
      end
      local row = { left = "   " .. n.name, right = DIM .. whereIs(n) .. coords(n) .. "|r" }
      local tip = {}
      if pinnable(n) then
        row.action, row.icon = function() NS.pin(n) end, MAP_ICON
        tip[#tip + 1] = "Click to put a pin on the map."
      end
      if n.seen then tip[#tip + 1] = "You have been to this trainer: place, recipes and fee are the game's own." end
      if n.fee and n.fee > 0 then tip[#tip + 1] = "Fee: " .. money(n.fee) end
      row.tip = #tip > 0 and tip or nil
      out[#out + 1] = row
    end
    if not general and #list == 0 and other > 0 then out[#out + 1] = { left = RED .. "   Only the other faction's trainers teach this.|r" } end
  end
  if hasItem then
    for i, s in ipairs(allSources(r)) do
      if not all and i > 8 then break end
      local theirs = (s.kind == "v" or s.kind == "q") and not open(s.side)
      local row = { left = (theirs and DIM or "") .. "   " .. sourceText(s) .. (theirs and " (other faction)|r" or "") }
      local tip = {}
      if s.kind == "v" and pinnable(s) then
        row.action, row.icon = function() NS.pin(s) end, MAP_ICON
        tip[#tip + 1] = "Click to put a pin on the map."
      end
      if s.seen then
        row.seen = true
        row.right = GREEN .. "seen|r"
        tip[#tip + 1] = "You have been to this vendor: place, price and stock are the game's own."
        tip[#tip + 1] = "The price is the one the game showed your character, so your reputation discount is already in it."
      elseif s.gone then
        tip[#tip + 1] = s.limited and "You have been to this vendor and the recipe was sold out. It is limited stock: it comes back."
          or "You have been to this vendor and the recipe was not on his list."
      end
      row.tip = #tip > 0 and tip or nil
      out[#out + 1] = row
    end
    for _, item in ipairs(unknownItems(r)) do out[#out + 1] = { left = DIM .. "   " .. unknownText(item) .. "|r", unknown = true } end
  end
  return out
end
NS.trainersOf, NS.sourcesOf, NS.gameVendors, NS.allTrainers = trainersOf, allSources, gameVendors, allTrainers
NS.itemSources = sourcesOf

-- ---- item tooltips ----------------------------------------------------------------------------------------------

local teaches   -- recipe item id -> the recipe it teaches

-- What Kobold knows about one item, as { label, value, text } entries: label and value are the two halves of a
-- tooltip line, text is the same as one sentence (NS.itemLines). An entry without text belongs to the sentence
-- of the one before it. Empty when Kobold has nothing to say about the item.
function NS.itemFacts(id)
  local out = {}
  local db = NS.data()
  if type(id) ~= "number" then return out end
  local function fact(label, value, text)
    out[#out + 1] = { label = label, value = value, text = text }
  end
  if not teaches then
    teaches = {}
    for _, r in ipairs(db.recipes) do
      for _, item in ipairs(itemsOf(r)) do   -- every recipe item that teaches it, not only the first
        if not teaches[item] then teaches[item] = r end
      end
    end
  end
  local L = E.parseLadder(NS.realmItems()[id])
  if L then
    local age = max(0, floor(((try(time) or 0) - NS.DAY_ZERO) / 86400) - L.day)
    local when = age == 0 and "" or (age == 1 and ", yesterday" or (", " .. age .. " days ago"))
    if #L.tiers > 0 then
      local avg = E.ladderAvg(L.tiers, 20)
      local more = (avg and money(avg.p) ~= money(L.tiers[1][1])) and (", " .. money(avg.p) .. " over the cheapest " .. avg.got) or ""
      fact("Auction house", "from " .. money(L.tiers[1][1]) .. more, "AH from " .. money(L.tiers[1][1]) .. more .. ", " .. L.total .. " listed" .. when)
      fact("Listed", L.total .. when)
    else
      fact("Auction house", "none listed" .. when, "AH: none listed at the last scan" .. when)
    end
  end
  -- the addon's own scan history and auctions (Sales.lua); both are absent when that file is not loaded
  local H, SA = KoboldsShinyHistory, KoboldsShinySales
  if type(H) == "table" then
    local med, days = try(H.median, id)
    local list = try(H.readings, id)
    local last = list and list[#list]
    if med and days >= 3 and last and last.low > 0 and med ~= last.low then
      fact("Usual price", money(med) .. DIM .. " (" .. days .. " scan days)|r", "Usually " .. money(med) .. " (median of " .. days .. " scan days)")
    end
    local share = try(H.drop, id)
    if share then
      fact("Price drop", RED .. floor(share * 100 + 0.5) .. "% under usual|r", RED .. "Price dropped " .. floor(share * 100 + 0.5) .. "% under its usual price|r")
    end
  end
  if type(SA) == "table" then
    local s = try(SA.summary, id)
    if s and s.finished > 0 then
      local more = s.openQty > 0 and (", " .. s.openQty .. " still listed") or ""
      fact("Your auctions", s.soldQty .. " sold of " .. s.finished .. more, "Your auctions: " .. s.soldQty .. " sold of " .. s.finished .. " finished" .. more)
    end
  end
  local it = db.items[id]
  if it and it.vp then fact("Vendor sells", money(it.vp), "Vendors sell it for " .. money(it.vp)) end
  local r = db.maker[id]
  if r and not (it and it.raw) then
    local c = NS.state(r.prof)
    -- the Craft page's figures: the way of getting the parts that earns the most per hour, unless the player chose
    local x, mode = c.ctx.info(r), "auto"
    if c.ctx.bestInfo then x, mode = c.ctx.bestInfo(r) end
    local note = mode == "buy" and ", parts bought" or (mode == "craft" and ", parts made" or "")
    local known = c.st.known and c.st.known[r.id]
    fact("Craft cost", (x.cost and money(x.cost) or "not priced") .. DIM .. " (" .. r.prof .. " " .. (r.learn or "?") .. (known and ", known" or "") .. note .. ")|r",
      "Made with " .. r.prof .. " (" .. (r.learn or "?") .. (known and ", known" or "") .. note .. "): materials " .. (x.cost and money(x.cost) or "not priced")
        .. (x.p and (", profit " .. signed(x.p) .. (x.way == "AH" and " at the AH" or (x.way == "DE" and " disenchanted" or " at a vendor"))) or ""))
    if x.p then
      local ph = (x.secs and x.secs > 0) and x.p / x.secs * 3600 or nil
      fact("Profit", signed(x.p) .. DIM .. (x.way == "AH" and " at the AH" or (x.way == "DE" and " disenchanted" or " at a vendor")) .. "|r" .. (ph and ("  " .. signed(ph) .. DIM .. " /h|r") or ""))
    end
  end
  -- what disenchanting it would give (LedgerDisenchant.lua): only for green, blue and epic armour and weapons
  if NS.deValue then
    local dv, dknown, dd = NS.deValue(id)
    if dd then
      local mark = dd.o.est and "~" or ""
      if dknown then
        fact("Disenchants for", mark .. money(dv), "Disenchants for about " .. mark .. money(dv))
      else
        fact("Disenchants for", DIM .. "materials not scanned|r", "Disenchants for about ? (its materials are not scanned)")
      end
    end
  end
  local t = teaches[id]
  if t then
    local c = NS.state(t.prof)
    local known = c.st.known and c.st.known[t.id]
    local state = known and (GREEN .. ", you know it|r") or (c.st.seen and ", not known yet" or "")
    fact("Teaches", t.name .. DIM .. " (" .. t.prof .. " " .. (t.learn or "?") .. ")|r" .. state, "Teaches " .. t.name .. " (" .. t.prof .. " " .. (t.learn or "?") .. ")" .. state)
  end
  return out
end

-- The same as sentences, one a line.
function NS.itemLines(id)
  local out = {}
  for _, f in ipairs(NS.itemFacts(id)) do
    if f.text then out[#out + 1] = f.text end
  end
  return out
end

-- Under the game's own lines: a gap, a gold "Kobold's Shiny" and then label on the left, value on the right.
-- Short mode shows the first two; holding Shift shows them all.
local function onItemTooltip(tooltip, data)
  local S = settings()
  if S.tooltips == false then return end
  if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
  local id = type(data) == "table" and data.id or nil
  local facts = NS.itemFacts(id)
  if #facts == 0 then return end
  local count = #facts
  if S.tipMode == "short" and not (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) then count = min(2, count) end
  if type(GameTooltip_AddBlankLineToTooltip) == "function" then GameTooltip_AddBlankLineToTooltip(tooltip) else tooltip:AddLine(" ") end
  tooltip:AddLine("Kobold's Shiny", 1, 0.82, 0)
  for i = 1, count do
    tooltip:AddDoubleLine(facts[i].label, UI.show(facts[i].value), 1, 0.82, 0, 1, 1, 1)
  end
  if count < #facts then tooltip:AddLine(DIM .. "Hold Shift for " .. (#facts - count) .. " more|r") end
  tooltip:Show()
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
  pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
    pcall(onItemTooltip, tooltip, data)   -- a mistake here must never break the game's tooltips
  end)
end

-- ---- the strip above the profession window -----------------------------------------------------------------------

local strip, stripRecipe, stripVersion

-- Where the figures are asked to sit: "pane" (inside the recipe pane, the default), "top" (the strip above the
-- window) or "off". An older saved false means off.
function NS.stripMode()
  local m = settings().strip
  if m == false or m == "off" then return "off" end
  return m == "top" and "top" or "pane"
end

-- The recipe pane of the profession window (Blizzard's frame, only read), or nil.
local function schematicForm()
  local pf = ProfessionsFrame
  local page = type(pf) == "table" and pf.CraftingPage or nil
  local form = type(page) == "table" and page.SchematicForm or nil
  return type(form) == "table" and form or nil
end
NS.schematicForm = schematicForm

-- The recipe selected in the profession window, read from Blizzard's frame without touching it.
local function selectedRecipe()
  local pf = ProfessionsFrame
  if type(pf) ~= "table" or not (pf.IsShown and pf:IsShown()) then return nil end
  local form = schematicForm()
  if not form then return nil end
  local info = form.currentRecipeInfo
  if type(info) ~= "table" and type(form.GetRecipeInfo) == "function" then info = try(form.GetRecipeInfo, form) end
  return type(info) == "table" and info.recipeID or nil
end
NS.selectedRecipe = selectedRecipe

-- Two lines for one recipe; nil when Kobold does not have it.
function NS.stripText(recipeID)
  local r = NS.data().byId[recipeID]
  if not r then return nil end
  local c = NS.state(r.prof)
  local f = NS.figures(c, r)
  local x = f.x
  local skill = c.st.skill or c.from
  local one = GOLD .. "Kobold|r  materials " .. (x.cost and money(x.cost) or (RED .. "not priced|r"))
    .. "   vendor " .. (r.sell and money(r.sell * f.mk) or "?")
    .. "   AH " .. (x.ahp and (money(x.ahp * f.mk) .. DIM .. " (" .. (x.listed or 0) .. ")|r") or (DIM .. "-|r"))
  local two = "profit " .. signed(x.p) .. (x.way and (DIM .. NS.wayShort(x.way) .. "|r") or "")
    .. "   per hour " .. (f.ph and signed(f.ph) or (DIM .. "-|r"))
    .. (r.col and string.format("   chance of a point %.0f%% at %d", 100 * c.ctx.chanceAt(r, skill), skill) or "")
  local w = x.cost and x.p and NS.worthOf and NS.worthOf(c, r)
  if w and w.worth ~= math.huge then two = two .. "   worth making " .. (w.known and "" or "~") .. w.worth end
  if f.mode ~= "auto" then two = two .. DIM .. (f.mode == "buy" and "   parts bought" or "   parts made") .. "|r" end
  return one, two
end

-- The same as up to seven cells, each a label over a value; nil when Kobold does not have the recipe.
function NS.stripCells(recipeID)
  local r = NS.data().byId[recipeID]
  if not r then return nil end
  local c = NS.state(r.prof)
  local f = NS.figures(c, r)
  local x = f.x
  local skill = c.st.skill or c.from
  local out = {
    { label = "Materials" .. (f.mode == "buy" and ", parts bought" or (f.mode == "craft" and ", parts made" or "")), value = x.cost and money(x.cost) or (RED .. "not priced|r") },
    { label = "Vendor", value = r.sell and money(r.sell * f.mk) or (DIM .. "?|r") },
    { label = "AH" .. (x.listed and (" (" .. x.listed .. " listed)") or ""), value = x.ahp and money(x.ahp * f.mk) or (DIM .. "-|r") },
    { label = "Profit" .. (x.way and ("," .. NS.wayShort(x.way)) or ""), value = signed(x.p) },
    { label = "Per hour", value = f.ph and signed(f.ph) or (DIM .. "-|r") },
  }
  if r.col then out[#out + 1] = { label = "Chance of a point at " .. skill, value = string.format("%.0f%%", 100 * c.ctx.chanceAt(r, skill)) } end
  local w = x.cost and x.p and NS.worthOf and NS.worthOf(c, r)
  if w and w.worth ~= math.huge then out[#out + 1] = { label = "Worth making", value = (w.known and "" or "~") .. w.worth } end
  return out
end

local STRIP_CELLS, STRIP_CELL_W = 7, 86

local function createStrip()
  -- anchored to the profession window, not inside it; a tooltip-style box where the client has one
  local ok, f
  if UI.has("TooltipBackdropTemplate") then ok, f = pcall(CreateFrame, "Frame", "KoboldsShinyStrip", UIParent, "TooltipBackdropTemplate") end
  if not (ok and type(f) == "table") and UI.has("BackdropTemplate") then
    ok, f = pcall(CreateFrame, "Frame", "KoboldsShinyStrip", UIParent, "BackdropTemplate")
    if ok and type(f) == "table" and type(f.SetBackdrop) == "function" then
      pcall(f.SetBackdrop, f, { bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16,
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
      if type(f.SetBackdropColor) == "function" then pcall(f.SetBackdropColor, f, 0.05, 0.05, 0.07, 0.92) end
    end
  end
  if not (ok and type(f) == "table") then
    f = CreateFrame("Frame", "KoboldsShinyStrip", UIParent)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.07, 0.9)
  end
  f:SetSize(STRIP_CELLS * STRIP_CELL_W + 16, 36)
  f:SetFrameStrata("HIGH")
  f:SetPoint("BOTTOMLEFT", ProfessionsFrame, "TOPLEFT", 8, 2)
  f.cells = {}
  for i = 1, STRIP_CELLS do
    local cell = {}
    cell.label = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    cell.label:SetPoint("TOPLEFT", 8 + (i - 1) * STRIP_CELL_W, -5)
    cell.label:SetWidth(STRIP_CELL_W - 4)
    cell.label:SetJustifyH("LEFT")
    cell.label:SetWordWrap(false)
    cell.value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cell.value:SetPoint("TOPLEFT", 8 + (i - 1) * STRIP_CELL_W, -18)
    cell.value:SetWidth(STRIP_CELL_W - 4)
    cell.value:SetJustifyH("LEFT")
    cell.value:SetWordWrap(false)
    f.cells[i] = cell
  end
  return f
end

local stripOn = false   -- our own note of whether the strip is up (a new frame counts as shown before it is used)
local function hideStrip()
  if strip and stripOn then
    stripOn = false
    strip:Hide()
    if NS.placeProfButton then pcall(NS.placeProfButton, nil) end
  end
  stripRecipe = nil
end

-- Where the figures really sit: "pane" only when that was asked for and the recipe pane was found and built;
-- a client without the pane gets the strip above the window ("top") by itself.
function NS.stripPlace()
  local mode = NS.stripMode()
  if mode ~= "pane" then return mode end
  return (NS.paneUsable and NS.paneUsable()) and "pane" or "top"
end

local lastPlace
local function updateStrip()
  local mode = NS.stripMode()
  local id = mode ~= "off" and selectedRecipe() or nil
  local inPane = false
  if mode == "pane" and NS.paneUpdate then
    local ok, used = pcall(NS.paneUpdate, id)
    inPane = ok and used and true or false
  elseif NS.paneHide then
    pcall(NS.paneHide)
  end
  local place = inPane and "pane" or (mode == "off" and "off" or "top")
  if place ~= lastPlace then   -- the button outside the window comes and goes with the block inside it
    lastPlace = place
    if NS.onProfessionShown then pcall(NS.onProfessionShown) end
  end
  if inPane then
    hideStrip()
    return
  end
  local cells = id and NS.stripCells(id) or nil
  if not cells then
    hideStrip()
    return
  end
  if not strip then strip = createStrip() end
  for i, cell in ipairs(strip.cells) do
    local c = cells[i]
    cell.label:SetText(c and c.label or "")
    cell.value:SetText(c and UI.show(c.value) or "")
  end
  if not stripOn then
    stripOn = true
    strip:Show()
    if NS.placeProfButton then pcall(NS.placeProfButton, strip) end   -- the Kobold button sits at the strip's right end
  end
  stripRecipe = id
end

-- After a change of the setting, and when the selected recipe changes: do not wait for the next tick.
function NS.stripRefresh()
  pcall(updateStrip)
end

local function tick()
  pcall(updateStrip)
  C_Timer.After(0.5, tick)
end
C_Timer.After(2, tick)

-- Outside the Kobold window he crafts as himself: the item tooltip's lines and the strip above the profession
-- window show the character's own figures (NS.asMe), whatever "Plan for" profile the window is showing.
for _, name in ipairs({ "itemFacts", "stripText", "stripCells" }) do
  local inner = NS[name]
  if type(inner) == "function" and type(NS.asMe) == "function" then
    NS[name] = function(...) return NS.asMe(inner, ...) end
  end
end
