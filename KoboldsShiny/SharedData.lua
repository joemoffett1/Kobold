-- Adapt shared records once, without ever returning a cached DB table to the planner.
local E = KoboldsShinyEngine
-- Crafts 2026121507 is the first with Shiny's trainers, sellers, ranks and recipe-item sources (P3-070).
local floors = { core = 2026121505, Items = 2026121503, Crafts = 2026121507 }
local lines = { 171, 164, 185, 333, 202, 129, 165, 186, 197 }
local methods = { trainer = "T", automatic = "A", item = "R", unknown = "?" }
local parts = { "core", "Items", "Crafts" }
local labels = { core = "shared", Items = "item", Crafts = "crafting" }
local reading   -- the recipe being read, so a broken record is named as that record

-- A reason for the player, kept apart from Lua errors so it reaches the pause message as it is.
local function stop(text) error({ reason = text }, 0) end

local function check(t, names, part)
  for _, name in ipairs(names) do
    if type(t[name]) ~= "function" then
      stop("Kobold DB's " .. labels[part] .. " data has no " .. name .. " reader, which this version of Kobold's "
        .. "Shiny uses. Update Kobold's Shiny and Kobold DB together.")
    end
  end
end

-- ---- places and prices --------------------------------------------------------------------------------------------
-- Who teaches or sells what, where they stand and the game's own list price, as Shiny-owned copies of Kobold DB's
-- answers (a cached record is never handed out, so nothing here can change one). LedgerExtras.lua and Ledger.lua
-- read it as KoboldsShinyWhere. Sides are Shiny's: "A", "H", or "B" for both and for a side nobody stated.
-- A row carries only gameplay facts (name, side, place, stock, price, fee, skill); where a value came from stays in
-- Kobold DB's workshop (owner, 2026-12-15), so nothing here reads or passes on an origin.
local KINDS = { vendor = "v", kill = "d", drop = "d", pick = "p", skin = "s", quest = "q", object = "o", item = "o",
  craft = "c", world = "w" }
local function side(s) return (s == "A" or s == "H") and s or "B" end

-- strict: let a reader's error through (while loading, so the pause message names it); otherwise a failing reader
-- answers as if it knew nothing, so a page never breaks on one bad record.
function KoboldsShinyWhereOf(K, C, I, strict)
  local W = {}
  local function points(list)
    local out = {}
    for _, p in ipairs(type(list) == "table" and list or {}) do
      if type(p) == "table" then
        out[#out + 1] = { map = tonumber(p.map), x = tonumber(p.x), y = tonumber(p.y), zone = p.zone,
          side = p.side and side(p.side) or nil }
      end
    end
    return out
  end
  -- the fields every trainer and seller row has: id, name, side, zone and the places he stands
  local function person(r)
    local pts = points(r.points)
    local first = pts[1]
    return { npc = tonumber(r.npc), id = tonumber(r.npc), name = r.name, side = side(r.side),
      sideKnown = (r.side == "A" or r.side == "H" or r.side == "AH") or nil,
      zone = r.zone or (first and first.zone) or "", points = pts }
  end
  -- one trainer or vendor by NPC id: name, side and places; nil when Kobold DB has no such contact
  function W.npc(id)
    local r = C and type(C.shinyNpc) == "function" and C.shinyNpc(id) or nil
    if type(r) ~= "table" then return nil end
    local out = person(r)
    out.npc, out.id = tonumber(id), tonumber(id)
    return out
  end
  local function call(name, ...)
    local f = C and C[name]
    if type(f) ~= "function" then return {} end
    if strict then
      local list = f(...)
      return type(list) == "table" and list or {}
    end
    local ok, list = pcall(f, ...)
    return ok and type(list) == "table" and list or {}
  end
  -- the game's list price of one, as Kobold DB's item record states it (a real 0 stays 0); nil when not known
  function W.base(item)
    local row = I and type(I.item) == "function" and I.item(item) or nil
    if type(row) == "table" and type(row.buy) == "number" then
      local n = tonumber(row.buy_count) or 1
      return row.buy / (n >= 1 and n or 1)
    end
    return nil
  end
  -- a seller row: price is for one (a recorded stack price divided by its stack), nil when nobody recorded one
  local function seller(r)
    local out = person(r)
    out.kind = "v"
    local stack = tonumber(r.stack) or 1
    if type(r.price) == "number" then out.price, out.stack = r.price / (stack >= 1 and stack or 1), stack end
    out.stock, out.limited, out.other = tonumber(r.stock), (r.limited or (tonumber(r.stock) or 0) > 0) or nil,
      r.otherCost and true or nil
    return out
  end
  function W.sellers(item)
    local out = {}
    for i, r in ipairs(call("shinySellers", item)) do out[i] = seller(r) end
    return out
  end
  -- everything that gives a recipe item: sellers first, then drops, quests, containers and the rest, in Kobold DB's
  -- order. A kind Shiny has no words for is kept as "x" ("another way to get it") so no source goes missing.
  function W.sources(item)
    local out = {}
    for _, r in ipairs(call("shinySources", item)) do
      if r.kind == "vendor" then
        out[#out + 1] = seller(r)
      else
        out[#out + 1] = { kind = KINDS[r.kind] or "x", id = tonumber(r.id), name = r.name, zone = r.zone or "",
          map = tonumber(r.map), side = side(r.side), level = r.level, what = r.kind }
      end
    end
    return out
  end
  -- who teaches a spell: skill, character level and fee as seen at that trainer, when known
  function W.teachers(spell)
    local out = {}
    for i, r in ipairs(call("shinyTeachers", spell)) do
      local t = person(r)
      t.skill, t.level, t.fee = tonumber(r.skill), tonumber(r.level), tonumber(r.fee)
      out[i] = t
    end
    return out
  end
  -- the trainers of a profession (a skill line): no proof that one of them teaches a given recipe
  function W.contacts(line)
    local out = {}
    for i, r in ipairs(call("shinyTrainers", line)) do out[i] = person(r) end
    return out
  end
  -- a profession's ranks in order: { { spell, name }, ... }
  function W.ranks(line)
    local out = {}
    for i, r in ipairs(call("shinyRanks", line)) do out[i] = { spell = tonumber(r.spell), name = r.name } end
    return out
  end
  -- every way a recipe is learned: { { method = "trainer" | "item" | "automatic", skill, fee, level, item }, ... };
  -- nil when Kobold DB lists none (the caller then goes by the recipe's own method)
  function W.paths(spell)
    local rec = C and type(C.shinyLearning) == "function" and C.shinyLearning(spell) or nil
    if type(rec) ~= "table" or type(rec.paths) ~= "table" then return nil end
    local out = {}
    for i, p in ipairs(rec.paths) do
      out[i] = { method = p.method, skill = tonumber(p.skill), fee = tonumber(p.fee), level = tonumber(p.level),
        item = tonumber(p.item) }
    end
    return out
  end
  -- a map position in percent as a world position (instance, north, west), for "nearest first"
  function W.world(map, x, y)
    if type(K) == "table" and type(K.mapWorld) == "function" then
      local ok, inst, north, west = pcall(K.mapWorld, map, x, y)
      if ok and inst and north and west then return inst, north, west end
    end
    return nil
  end
  return W
end

-- Merchant's Favor (P1-047): the 150 Craftsman's Writs and the 30 Waylaid Crates are Kobold DB's (C.writ, C.crate,
-- C.makes), read into the shape LedgerWrits.lua and LedgerCrates.lua count with. A payout Kobold DB does not have
-- stays nil (not known); nothing is filled in. What Kobold DB does not hold is Shiny's own and kept here: the
-- standing sizes, the Performance Bonus step, the Forged Delivery Receipt, the Forger's Quill, the Coin Pouch, the
-- one-time Shipping Label and who takes the crates. Returns nil, nil when Kobold DB has no writs or crates (an
-- older Kobold DB): the Merchant's Favor page is then simply not there. A broken row is left out, never an error.
local TIERS = { { "apprentice", "Apprentice" }, { "journeyman", "Journeyman" }, { "expert", "Expert" }, { "artisan", "Artisan" } }
local RANKS = { { "journeyman", "Journeyman" }, { "expert", "Expert" }, { "artisan", "Artisan" } }
local HANDIN = { [256386] = { npc = "Dokimi", zone = "The Barrens" }, [256390] = { npc = "Marcy Baker", zone = "Redridge Mountains" } }
function KoboldsShinyFavorOf(C, db)
  if type(C) ~= "table" or type(C.writIds) ~= "function" or type(C.crateIds) ~= "function" then return nil, nil end
  local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    return ok and v or nil
  end
  local function list(f, ...)   -- an answer that is not a list counts as an empty one
    local v = call(f, ...)
    return type(v) == "table" and v or {}
  end
  local crates = { tiers = {}, perfStep = 0.05, perfMax = 3, firstFavor = 50, turnIn = {}, list = {} }
  for _, id in ipairs(list(C.crateIds)) do
    local r = call(C.crate, id)
    local tier = type(r) == "table" and tonumber(r.tier) or nil
    if tier and TIERS[tier] and type(r.options) == "table" and #r.options > 0 then
      local t = crates.tiers[tier]
      if not t then
        t = { key = TIERS[tier][1], name = TIERS[tier][2], level = tonumber(r.level), raw = {}, goods = {} }
        crates.tiers[tier] = t
      end
      local goods = tonumber(r.goods) == 1
      local k = goods and t.goods or t.raw
      k.favor, k.silver = k.favor or tonumber(r.favor), k.silver or tonumber(r.silver)
      local options = {}
      for _, o in ipairs(r.options) do
        if type(o) == "table" and tonumber(o.item) and tonumber(o.count) then options[#options + 1] = { tonumber(o.count), tonumber(o.item) } end
      end
      crates.list[#crates.list + 1] = { id = tonumber(id), tier = tier, name = tostring(r.kind or "Crate"), goods = goods or nil,
        options = options, sealed = tonumber(r.sealed), quest = tonumber(r.quest), level = tonumber(r.level) }
      for side, npc in pairs({ H = tonumber(r.npc_h), A = tonumber(r.npc_a) }) do
        if not crates.turnIn[side] then
          local h = HANDIN[npc]
          crates.turnIn[side] = { id = npc, npc = h and h.npc or "the supply camp", zone = h and h.zone or "" }
        end
      end
    end
  end
  for i = 1, #TIERS do
    if not crates.tiers[i] then crates.tiers[i] = { key = TIERS[i][1], name = TIERS[i][2], raw = {}, goods = {} } end
  end
  local writs = { ranks = {}, factions = {}, list = {},
    -- the standings from Neutral up, by the game's reaction number, and how much reputation each step takes
    steps = { { reaction = 4, name = "Neutral", size = 3000 }, { reaction = 5, name = "Friendly", size = 6000 },
      { reaction = 6, name = "Honored", size = 12000 }, { reaction = 7, name = "Revered", size = 21000 },
      { reaction = 8, name = "Exalted" } },
    receipt = { id = 262902, favor = 15, rep = 50, needs = 5,   -- needs: the reaction number (Friendly)
      vendors = { H = { npc = "Kurvelk Shadowhoof", zone = "The Barrens" }, A = { npc = "Dianne Softstep", zone = "Redridge Mountains" } } },
    quill = { id = 262896, favor = 15, needs = 6 },   -- Honored
    pouch = 284583, firstRep = 2000, firstFavor = 50 }
  local names = { H = "Durotar Supply and Logistics", A = "Azeroth Commerce Authority" }
  for _, id in ipairs(list(C.writIds)) do
    local w = call(C.writ, id)
    local rank = type(w) == "table" and tonumber(w.rank) or nil
    if rank and RANKS[rank] then
      if not writs.ranks[rank] then
        writs.ranks[rank] = { key = RANKS[rank][1], name = RANKS[rank][2], rep = tonumber(w.rep), envelope = tonumber(w.envelope) }
      end
      for side, f in pairs({ H = tonumber(w.faction_h), A = tonumber(w.faction_a) }) do
        if f and not writs.factions[side] then writs.factions[side] = { id = f, name = names[side] } end
      end
      local item = tonumber(w.wants)
      local spells, profs, seen = {}, {}, {}
      for _, s in ipairs(item and list(C.makes, item) or {}) do
        spells[#spells + 1] = s
        local r = type(db) == "table" and type(db.byId) == "table" and db.byId[s] or nil
        if r and not seen[r.prof] then seen[r.prof], profs[#profs + 1] = true, r.prof end
      end
      local customer
      if w.customer or w.zone then
        customer = { npc = w.customer, zone = w.zone, x = tonumber(w.x), y = tonumber(w.y), map = tonumber(w.map),
          id = tonumber(w.npc) or tonumber(w.object) }
      end
      writs.list[#writs.list + 1] = { id = tonumber(id), rank = rank, quest = tonumber(w.quest), name = w.name, item = item,
        qty = tonumber(w.count) or 1, profs = profs, spells = spells, customer = customer }
    end
  end
  for i = 1, #RANKS do
    if not writs.ranks[i] then writs.ranks[i] = { key = RANKS[i][1], name = RANKS[i][2] } end
  end
  for side, name in pairs(names) do
    if not writs.factions[side] then writs.factions[side] = { name = name } end
  end
  if #writs.list == 0 then writs = nil end
  if #crates.list == 0 then crates = nil end
  return writs, crates
end

local function read(K)
  if type(K) ~= "table" then
    stop("Kobold DB is not installed, or its folder is switched off in the addon list. Copy KoboldDB, "
      .. "KoboldDB_Items and KoboldDB_Crafts next to Kobold's Shiny, then restart the game.")
  end
  check(K, { "needs", "wants", "part", "skillName", "item" }, "core")
  if not K.needs(1) then stop("Kobold DB's shared data is too old for this addon. Update Kobold DB.") end
  for _, name in ipairs(parts) do
    local ok, why = K.wants(name, floors[name])
    if not ok then
      local folder = name == "core" and "KoboldDB" or "KoboldDB_" .. name
      stop((why or ("Kobold DB's " .. labels[name] .. " data is older than data version " .. floors[name] .. "."))
        .. " Its folder is " .. folder .. ". Restart the game afterwards.")
    end
  end
  local I, C = K.part("Items"), K.part("Crafts")
  for name, P in pairs({ Items = I, Crafts = C }) do
    if type(P) ~= "table" or type(P.api) ~= "number" or P.api < 1 then
      stop("Kobold DB's " .. labels[name] .. " data is not loaded. Copy KoboldDB_" .. name .. " next to Kobold's "
        .. "Shiny, then restart the game.")
    end
  end
  check(I, { "item" }, "Items")
  check(C, { "recipeIds", "shinyRecipeIds", "shinyRecipe", "shinyPlanRecipe", "shinyProductName",
             "shinyLearning", "recipeItem", "spell", "shinySellers", "shinyTeachers", "shinyTrainers",
             "shinyRanks", "shinySources" }, "Crafts")

  local db = { items = {}, byProf = {}, line = {}, profs = {}, recipes = {}, byId = {}, maker = {}, makers = {} }
  local prof = {}
  for i, line in ipairs(lines) do
    local name = assert(K.skillName(line))
    prof[line], db.line[name], db.profs[i], db.byProf[name] = name, line, name, {}
  end

  local foundItem = false
  local function item(id)
    if not id then return end
    if not db.items[id] then
      local row = I.item(id)
      if row then foundItem = true end
      db.items[id] = { name = row and row.name or C.shinyProductName(id) or ("item " .. id), raw = false }
    end
    return db.items[id]
  end

  -- Spell order breaks route ties. A catalogue listing is independent of character knowledge.
  local ids = C.shinyRecipeIds()
  if type(ids) ~= "table" or #ids == 0 then
    stop("Kobold DB's crafting data lists no recipes for Kobold's Shiny. Copy KoboldDB_Crafts again, then restart "
      .. "the game.")
  end
  for _, id in ipairs(ids) do
    reading = id
    local a, spell, learn = assert(C.shinyRecipe(id), "no recipe"), assert(C.spell(id), "no spell"),
      assert(C.shinyLearning(id), "no learning")
    local made = a.item and I.item(a.item)
    item(a.item)
    item(learn.item)
    local r = {
      id = id, name = assert(spell.name, "no name"), made = a.item or 0,
      prof = assert(prof[a.skill_line], "an unknown profession"),
      mk0 = a.item and (a.made_min + a.made_max) / 2 or 1,
      learn = learn.skill, y = a.yellow, g = learn.green, grey = a.grey,
      col = a.yellow ~= nil and a.grey ~= nil, src = assert(methods[learn.method], "an unknown way to learn it"),
      pat = learn.item or 0, kind = "", fee = learn.fee,
      cast = spell.cast_ms and spell.cast_ms / 1000, sell = made and made.sell,
      gear = made ~= nil and (made.class == 2 or made.class == 4),
      start = learn.method == "automatic", isNew = learn.newForever == true,
      guess = false, est = false, colEst = false, regs = {},
      requiresKnown = not C.shinyPlanRecipe(id) or nil,
    }
    if r.requiresKnown then assert(C.shinyPlanRecipe(id, { [id] = true }), "not plannable once learned") end
    assert(r.mk0 > 0, "a count made below one")
    assert(a.spell == id and not db.byId[id], "a second record")
    for j, reg in ipairs(a.materials) do
      assert(reg.item > 0 and reg.count > 0, "a material with no item or count")
      item(reg.item)
      r.regs[j] = { reg.item, reg.count }
    end
    assert(#r.regs > 0, "no materials")
    r.i = #db.recipes + 1
    db.recipes[r.i], db.byId[id] = r, r
    local list = db.byProf[r.prof]
    list[#list + 1] = r
    if a.item then
      db.maker[a.item] = db.maker[a.item] or r
      local makers = db.makers[a.item] or {}
      makers[#makers + 1], db.makers[a.item] = r, makers
    end
  end
  reading = nil
  if not foundItem then
    stop("Kobold DB's item data knows none of the recipes' items. Copy KoboldDB_Items again, then restart the game.")
  end
  for _, name in ipairs(db.profs) do
    if #db.byProf[name] == 0 then
      stop("Kobold DB's crafting data lists no " .. name .. " recipes. Copy KoboldDB_Crafts again, then restart the "
        .. "game.")
    end
  end

  -- The profession API can list unavailable spells. Keep their old saved
  -- observations, but don't reintroduce those spells as game-only recipes.
  -- Products closed entirely are absent even from recipeIds. Kobold DB lists
  -- them (closedRecipeIds: a product or material only closed content gives,
  -- such as Bloodvine Goggles); these spell IDs cover a Kobold DB older than
  -- that list.
  local closed = {
    20853, 20854, 21161, 22727, 22967, 23637, 23708, 23709, 24121, 24122, 24123,
    24124, 24125, 24266, 24399, 24703, 26087, 27586, 27587, 27589, 27590, 27830,
    27832, 28205, 28207, 28208, 28209, 28219, 28220, 28221, 28222, 28223, 28224, 28242, 28243, 28244,
  }
  db.omitted = {}
  for _, id in ipairs(closed) do
    if not db.byId[id] then db.omitted[id] = true end
  end
  for _, id in ipairs(C.closedRecipeIds and C.closedRecipeIds() or {}) do
    if not db.byId[id] then db.omitted[id] = true end
  end
  for _, id in ipairs(C.recipeIds()) do
    if not db.byId[id] then db.omitted[id] = true end
  end

  -- A nominal purchase value alone does not make a vendor. The game's own list price counts when a named seller
  -- sells the item for money alone and without a stock limit; limited and other-cost sellers stay out of the
  -- default material budget, and so does a seller with no name. Live prices take priority (Ledger.lua). No row's
  -- origin is read here: the owner ruled on 2026-12-15 that per-row sources stay in the workshop (P3-083).
  local W = KoboldsShinyWhereOf(K, C, I, true)
  for id, it in pairs(db.items) do
    local base = W.base(id)
    if base and not db.maker[id] then
      for _, s in ipairs(W.sellers(id)) do
        if s.name and not s.other and not s.limited then
          it.vp = base
          break
        end
      end
    end
  end
  local ids, n = E.allItems(db)
  local scans = { mats = {}, parts = {}, crafted = {} }
  for i = 1, n.mats + n.parts + n.products do
    local list = i <= n.mats and scans.mats or i <= n.mats + n.parts and scans.parts or scans.crafted
    list[#list + 1] = ids[i]
  end
  for _, list in pairs(scans) do table.sort(list) end
  return db, scans, KoboldsShinyWhereOf(K, C, I), C
end

-- Optional dependencies let us explain missing folders. Do not initialize any
-- actions with a partial catalogue or use it to repair the player's saved data.
-- The pause message says the reason it was given: Kobold DB's own sentence for a missing or old part, the record
-- for one broken row, and the Lua error itself for anything else, so nothing is turned into "reinstall".
local ok, db, scans, where, crafts = pcall(read, KoboldDB)
if ok then
  KoboldsShinyShared, KoboldsShinyScanItems, KoboldsShinyWhere = db, scans, where
  -- the Merchant's Favor page is extra: a fault in reading the writs or crates leaves that page out, never an error
  local okF, writs, crates = pcall(KoboldsShinyFavorOf, crafts, db)
  if okF then KoboldsShinyWrits, KoboldsShinyCrates = writs, crates end
else
  local why
  if type(db) == "table" and db.reason then
    why = db.reason
  elseif reading then
    why = "Kobold DB's crafting data has a broken record for recipe " .. reading .. " ("
      .. tostring(db):gsub("^[^\n]-%.lua:%d+: ", "") .. "). "
      .. "That is a fault in Kobold DB, not in your setup: a Kobold DB with that record fixed ends the pause."
  else
    why = "it could not read Kobold DB's data (" .. tostring(db) .. "). Install or update KoboldDB, KoboldDB_Items "
      .. "and KoboldDB_Crafts together, then restart the game."
  end
  reading = nil
  KoboldsShinyDataError = "Kobold's Shiny is paused: " .. why .. " Your plans are saved."
end
