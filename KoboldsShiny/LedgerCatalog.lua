-- The browse index covers every spell in Crafts. The planner's learned-spell gates, makers
-- and route choices keep using the curated data. A matching product never unlocks a spell.
local N = KoboldsShinyNS
if not N then return end
local index

local function extra(C, I, id)
  local a = C.recipe(id)
  local spell = C.spell(id)
  local i = a.item and I.item(a.item)
  local r = { id = id, prof = KoboldDB.skillName(a.skill_line) or ("Skill " .. a.skill_line),
    name = spell and spell.name or (i and i.name) or ("Spell " .. id),
    made = a.item or 0, mk0 = a.item and ((a.made_min or 1) + (a.made_max or a.made_min or 1)) / 2 or 1,
    sell = i and i.sell, cast = spell and spell.cast_ms and spell.cast_ms / 1000,
    gear = i and (i.class == 2 or i.class == 4) or false, requiresKnown = true, reference = true,
    src = "?", kind = "", pat = 0, col = false, regs = {} }
  for _, reg in ipairs(a.materials or {}) do r.regs[#r.regs + 1] = { reg.item, reg.count } end
  return r
end

function N.catalog()
  local db = N.data()
  if index and index.db == db then return index end
  local C, I = KoboldDB.part("Crafts"), KoboldDB.part("Items")
  local cat = { db = db, all = {}, byProf = {}, byId = {}, scan = {}, gear = {}, missing = {}, duplicates = {} }
  local function scan(id)
    if id and N.E.scannable(id) and not cat.scan[id] then cat.scan[id] = true end
  end
  local function include(r)
    if cat.byId[r.id] then return end
    local group = cat.byProf[r.prof] or {}
    group[#group + 1] = r
    cat.byProf[r.prof], cat.byId[r.id] = group, r
    cat.all[#cat.all + 1] = r
    cat.duplicates[r.name] = (cat.duplicates[r.name] or 0) + 1
    if r.made > 0 then
      local it = I.item(r.made)
      if not it then cat.missing[r.made] = true end
      if r.gear or not it then cat.gear[#cat.gear + 1] = r end
    end
    if r.reference then
      if r.made > 0 then scan(r.made) end
      for _, reg in ipairs(r.regs) do scan(reg[1]) end
    end
  end
  for _, r in ipairs(db.recipes) do include(r) end
  for _, id in ipairs(C.recipeIds()) do
    if not db.byId[id] then
      local r = extra(C, I, id)
      r.i = #cat.all + 1
      include(r)
    end
  end
  index = cat
  return cat
end

-- A bill just seen in the profession window may predate the next database update.
-- Keep these outside the planner and the shared index. They can supply an Inspector
-- and an actual material list, but never an invented learn level or craft time.
function N.observedBills()
  local cat, out, byId = N.catalog(), {}, {}
  for _, prof in ipairs(cat.db.profs) do
    for _, g in ipairs(N.gameOnly(prof)) do
      if g.made > 0 and not cat.byId[g.id] and not byId[g.id] then
        g.prof, g.reference, g.observed, g.requiresKnown = prof, true, true, true
        g.i, g.mk0 = #cat.all + #out + 1, (g.qmin + g.qmax) / 2
        g.src, g.kind, g.pat, g.col = "?", "", 0, false
        out[#out + 1], byId[g.id] = g, g
      end
    end
  end
  cat.observed = byId
  return out
end

function N.catalogRecipe(id)
  if not id then return end
  local cat = N.catalog()
  return cat.byId[id] or (cat.observed and cat.observed[id])
end

-- A reference can be inspected even if it has no known learning path or usable skill thresholds.
function N.referenceDetail(r)
  local rows = {
    { left = "Spell ID", right = tostring(r.id), linkRecipe = r.id },
    { left = "Profession", right = r.prof },
    { left = "|cffffd07bAvailability unverified|r", band = true },
    { left = "Excluded from suggested routes.", wide = true },
  }
  if r.made > 0 then
    rows[#rows + 1] = { left = N.itemText(r.made), item = r.made, right = "Item " .. r.made }
    local de = N.deOutcome and N.deOutcome(r.made)
    if de then
      rows[#rows + 1] = { left = "Disenchant", right = "View results", action = function()
        N.settings().deSource, N.settings().tab, N.settings().detailOff = "craft", "disenchant", nil
        N.deSelect(r.id)
      end }
    end
  end
  rows[#rows + 1] = { left = "|cffffd07bMaterials per craft|r", band = true }
  for _, reg in ipairs(r.regs) do
    rows[#rows + 1] = { left = N.itemText(reg[1]), right = tostring(reg[2]), item = reg[1],
      tip = { "Item " .. reg[1], "Click to search for this material at the auction house." } }
  end
  if #r.regs == 0 then rows[#rows + 1] = { left = "No material list available." } end
  return rows
end
