-- All calculations use whole copper. The AH quote is gross. Deduct the fee once per unit.
local _, L = ...

function L.unit(info, rule)
  if L.integer(rule) then return rule, "Custom" end
  if rule == "ah" and not info.blocked and not info.pending and L.integer(info.auction) and info.auction > 0 then
    return math.floor(info.auction * 95 / 100), "AH"
  end
  if L.integer(info.vendor) then return info.vendor, "Vendor" end
  return nil, "Unknown"
end

function L.edit(db, id, rule)
  if rule ~= nil and rule ~= "ah" and rule ~= "vendor" and
      not (L.integer(rule) and rule <= 9999999999) then return false end
  db.edits[id] = rule
  return true
end

-- Supplies cost the buyer's gross price, independent of the sale valuation.
-- A sell-to-vendor quote is not a purchase price. Unknown costs stay unknown.
function L.costUnit(info, override)
  if L.integer(override) then return override, "Custom" end
  if not info.blocked and L.integer(info.auction) and info.auction>0 then
    return info.auction, "AH"
  end
  return nil, "Unknown"
end

function L.editCost(db, id, each)
  if not L.integer(id) or id==0 or (each~=nil and
      (not L.integer(each) or each>9999999999)) then return false end
  db.costEdits[id] = each
  return true
end
