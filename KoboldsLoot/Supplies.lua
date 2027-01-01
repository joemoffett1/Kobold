-- A successful player use spell and a one-unit decrease of the matching
-- consumable must agree. Never treat a bag delta, sale or cast alone as a use.
local _, L = ...
local Supplies = {}
Supplies.__index = Supplies
local WINDOW = 2

local function scan()
  local bags, items = C_Container,C_Item
  if not bags or not items or not bags.GetContainerNumSlots or not bags.GetContainerItemInfo
      or not items.GetItemSpell or not items.GetItemInfoInstant then return end
  local snapshot, checked = {},{}
  for bag=0,(NUM_BAG_SLOTS or 4) do
    for slot=1,bags.GetContainerNumSlots(bag) do
      local item = bags.GetContainerItemInfo(bag,slot)
      if item and item.itemID then
        local id = item.itemID
        if not checked[id] then
          checked[id] = true
          local _,_,_,_,_,class = items.GetItemInfoInstant(id)
          if class==0 then
            local _, spell = items.GetItemSpell(id)
            if L.integer(spell) and spell>0 then snapshot[id] = {spell=spell, qty=0} end
          end
        end
        if snapshot[id] then snapshot[id].qty = snapshot[id].qty + item.stackCount end
      end
    end
  end
  return snapshot
end

function L.supplies(db)
  return setmetatable({db=db},Supplies)
end

function Supplies:barrier()
  self.before, self.losses, self.casts, self.recent = nil,{},{},{}
end

function Supplies:sync()
  local db = self.db
  local run = db.options.costs and db.since and db.runs[#db.runs] or nil
  if self.run==run then return end
  self.run = run
  self:barrier()
  if run then self:bag(0) end
end

local function match(self, spell, now)
  local loss, cast = self.losses[spell],self.casts[spell]
  if not loss or not cast or now-loss.at>WINDOW or now-cast>WINDOW then return end
  self.losses[spell], self.casts[spell] = nil,nil
  if loss.id then return L.consume(self.db,loss.id) end
  self.run.costPartial = true
end

function Supplies:bag(now)
  if not self.run then return end
  local ok, snapshot = pcall(scan)
  if not ok or not snapshot then
    self.run.costPartial = true
    self:barrier()
    return
  end
  local before = self.before
  self.before = snapshot
  if not before then return end
  local pending, changed = {}
  for id, prev in pairs(before) do
    local delta = prev.qty - (snapshot[id] and snapshot[id].qty or 0)
    if delta>0 then
      local spell = prev.spell
      local other = self.losses[spell]
      local unique = delta==1 and (not other or now-other.at>WINDOW)
      self.losses[spell] = {at=now, id=unique and id or nil}
      pending[spell] = true
    end
  end
  for spell in pairs(pending) do
    if match(self,spell,now) then changed=true end
  end
  return changed
end

function Supplies:cast(unit, guid, spell, now)
  if not self.run or unit~="player" or not guid or not L.integer(spell) then return end
  if self.recent[guid] then return end
  local known = self.losses[spell] and now-self.losses[spell].at<=WINDOW
  if not known then
    for _, item in pairs(self.before or {}) do
      if item.spell==spell then known=true break end
    end
  end
  if not known then return end
  for key,at in pairs(self.recent) do if now-at>30 then self.recent[key]=nil end end
  self.recent[guid], self.casts[spell] = now,now
  return match(self,spell,now)
end
