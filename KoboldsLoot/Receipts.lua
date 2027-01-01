-- Match only the client's localized personal loot formats. Never infer receipts from
-- slot removals, rolls, wallet deltas or a bag count. No calls into the game.
local _, L = ...
local function escape(s)
  return (s:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local function compile(fmt)
  if type(fmt) ~= "string" then return end
  local parts, indices, pos = {"^"}, {}, 1
  while true do
    local a,b,index,kind = fmt:find("%%(%d*)%$?([sd])", pos)
    if not a then break end
    parts[#parts+1] = escape(fmt:sub(pos,a-1))
    parts[#parts+1] = kind == "s" and "(.+)" or "(%d+)"
    indices[tonumber(index) or (#parts-1)/2] = (#parts-1)/2
    pos = b+1
  end
  local pattern = table.concat(parts) .. escape(fmt:sub(pos)) .. "$"
  return function(text)
    local args = {text:match(pattern)}
    return args[indices[1]], args[indices[2]]
  end
end

function L.formats(strings)
  local out = { amounts = {} }
  for _, k in ipairs({"LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF", "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT",
      "INSTANCE_RESET_SUCCESS"}) do
    out[k] = compile(strings[k])
  end
  for name, factor in pairs({GOLD=10000, SILVER=100, COPPER=1}) do
    local fmt = strings[name .. "_AMOUNT"]
    if type(fmt) == "string" then
      local a,b = fmt:find("%%%d*%$?d")
      if a then
        out.amounts[factor] = escape(fmt:sub(1,a-1)) .. "(%d+)" .. escape(fmt:sub(b+1))
      end
    end
  end
  return out
end

-- Forever gear carries its random property in the bonus list (field 13 is
-- the count). Older links use field 7. Neither the unique seed nor the
-- character level should split two copies of the same roll.
local function variantKey(key,id)
  local fields={}
  for f in (key..":"):gmatch("([^:]*):") do fields[#fields+1]=f end
  local suffix=tonumber(fields[7]) or 0
  local count=tonumber(fields[13]) or 0
  local bonuses={}
  if count>0 and count<=#fields-13 then
    for j=14,13+count do
      local bonus=tonumber(fields[j])
      if bonus and bonus>0 then bonuses[#bonuses+1]=bonus end
    end
  end
  if suffix==0 and #bonuses==0 then return end
  table.sort(bonuses)
  return id.."@"..suffix..":"..table.concat(bonuses,":")
end

-- One complete client item link for slot evidence, personal receipts and chat.
-- Match Candle's colour forms without depending on Candle or rewriting the link.
function L.itemLink(link)
  if type(link) ~= "string" then return end
  local body = link:match("^|c%x%x%x%x%x%x%x%x(.*)|r$") or link:match("^|cnIQ%d+:(.*)|r$") or link
  local key, name = body:match("^|Hitem:([^|]+)|h%[([^|%c]+)%]|h$")
  if not key then return end
  local digits, rest = key:match("^([1-9]%d*)(.*)$")
  if not digits or (rest ~= "" and rest:sub(1,1) ~= ":") then return end
  -- Variant fields can be empty or signed integers.
  for field in rest:gmatch("[^:]+") do
    if not field:match("^%-?%d+$") then return end
  end
  local id = tonumber(digits)
  if tostring(id) == digits then return id,name,variantKey(key,id) end
end

function L.itemLine(fmt, text)
  if type(text) ~= "string" then return end
  local link, qty
  if fmt.LOOT_ITEM_SELF_MULTIPLE then link, qty = fmt.LOOT_ITEM_SELF_MULTIPLE(text) end
  if not link and fmt.LOOT_ITEM_SELF then link, qty = fmt.LOOT_ITEM_SELF(text), 1 end
  local id, name, key = L.itemLink(link)
  qty = tonumber(qty)
  if id and L.integer(qty) and qty > 0 then return id,qty,name,link,key end
end

function L.moneyLine(fmt, text)
  if type(text) ~= "string" then return end
  local split = fmt.LOOT_MONEY_SPLIT and fmt.LOOT_MONEY_SPLIT(text)
  local amount = split or (fmt.YOU_LOOT_MONEY and fmt.YOU_LOOT_MONEY(text))
  if not amount then return end
  local total = 0
  local function take(factor)
    return function(n)
      total = total + tonumber(n) * factor
      return ""
    end
  end
  for name, factor in pairs({Gold=10000, Silver=100, Copper=1}) do
    local pat = fmt.amounts[factor]
    if pat then amount = amount:gsub(pat, take(factor), 1) end
    amount = amount:gsub("(%d+)|T[^|]-UI%-" .. name .. "Icon:[^|]*|t", take(factor), 1)
  end
  if total > 0 and amount:match("^[%s,]*$") then return total, split ~= nil end
end

-- Each opened window is evidence, never money or items by itself. A single GUID
-- with a matching amount can label an item. Never split or guess an area stack.
function L.source(slots, id, qty, variant)
  local candidate, fallback
  local exact
  if variant then
    for _,slot in ipairs(slots) do
      if not slot.used and slot.id==id and slot.variant and slot.variant.key==variant.key then exact=true break end
    end
  end
  for _,slot in ipairs(slots) do
    if slot.id==id and not slot.used and (not variant or
        (not exact and not slot.variant) or (slot.variant and slot.variant.key==variant.key)) then
      fallback = fallback or slot
      if slot.qty==qty or not slot.guid then
        candidate = candidate or slot
        -- Both delayed receipts remain unmatched when their order is unknown.
        if candidate.guid~=slot.guid or candidate.ambiguous or slot.ambiguous then
          candidate.ambiguous, slot.ambiguous = true,true
        end
      end
    end
  end
  local selected = candidate or fallback
  if not selected then return end
  selected.used = true
  if not candidate or candidate.ambiguous or not candidate.guid then return 0 end
  return candidate.npc, candidate.name, candidate.guid, candidate.variant
end
