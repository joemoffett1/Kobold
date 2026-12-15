-- Kobold's Candle: the Compendium's reputation pages (ticket M1-047, notes/wiki-faction.md). LOGIC ONLY: no game call,
-- no frame. The layout is the HTML prototype's (docs/work/kobolds-compendium/prototype/sections/rep.js, the shots
-- rep_0.png and rep_1.png), frozen by the owner. The facts come from WikiFactionData.lua (NS.WikiFactionData); the
-- character's own standing from the env (NS.env: the game's reputation calls live in Game.lua, read only).
--
--   Page kinds: "rep" (the section's own page: every faction, grouped as the game groups them, then by side),
--   "repGroup" (id = a group key: "67" Horde, "892" Horde Forces, "oH", "469", "891", "oA", "169", "oN", "oX") and
--   "faction" (id = the faction's id).
--   WF.listModel(groupKey, ctx) / WF.model(id, ctx) -> the page model (pure: read the index when it is built)
--
-- The faction page (rep.js page()): the lead (the game's description), "Factions in it" for a parent, then the tabs
-- Quests / Items / Vendors with counts (the chosen tab kept on the page's history entry: back, forward and refresh keep
-- it); the info box: Side, Part of, Starts at, By race, Standing (the character's own, from the game), Rewards by
-- standing, Reputation a kill ("no data yet": no part ships it), Faction id.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WF = NS.WikiFaction or {}
NS.WikiFaction = WF

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local concat = table.concat

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function FD() return NS.WikiFactionData end
local function nd() return W().noData() end
local EMPTY = {}

WF.ICON = "Interface\\Icons\\Achievement_Reputation_01"   -- the prototype's icon (achievement_reputation_01)
WF.PER = 25                                               -- the prototype's quests a page
WF.LIST_KEEP = 30                                         -- seconds the index is kept after leaving the section
WF.MARKS_NOTE = "Marks: W from Wowhead, the last resort \194\183 F a WoW Forever source \194\183 G read in WoW Forever"
  .. " from the game's own window \194\183 ~ the original game's"

local function env()
  if not isFn(NS.env) then return nil end
  local ok, e = pcall(NS.env)
  return ok and isTable(e) and e or nil
end
local function num(n) return W().num(n) end
local function faint(t) return W().faint(t) end

-- the index's work for the page being built (nothing when built)
local function waitIndex()
  local F = FD()
  if not F then return false end
  if F.index() then return true end
  local w = F.work()
  if w then W().wait(w) end
  return false
end

---------------------------------------------------------------------------------------------------------------
-- Columns (made once)
---------------------------------------------------------------------------------------------------------------

local function factionLink(r) return { kind = "faction", id = r.id } end

-- the standing cell of the list: the character's own where the game answers, else where the race starts
local function standCell(r) return r.standing end

WF.LIST_COLUMNS = {
  { key = "name", title = "Faction", kind = "link", min = 150, flex = 0.8, value = function(r) return r.name end },
  { key = "about", title = "About", min = 120, flex = 1.2, drop = 1, value = function(r) return r.about end,
    text = function(r) return r.about and faint(r.about) or "" end },
  { key = "quests", title = "Quests", kind = "number", width = 56, align = "RIGHT", value = function(r) return r.quests end,
    text = function(r) return (r.quests and r.quests > 0) and tostring(r.quests) or "" end },
  { key = "items", title = "Items", kind = "number", width = 50, align = "RIGHT", value = function(r) return r.items end,
    text = function(r) return (r.items and r.items > 0) and tostring(r.items) or "" end },
  { key = "standing", title = "Standing", width = 110, value = standCell, sortable = false },
}
WF.KIDS_COLUMNS = { WF.LIST_COLUMNS[1], WF.LIST_COLUMNS[3], WF.LIST_COLUMNS[4] }

local function questName(r)
  local WC = NS.WikiCreature
  local i = isTable(WC) and isFn(WC.questInfo) and WC.questInfo(r) or EMPTY
  return i.name or r.name or ("quest " .. tostring(r.quest))
end
WF.QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 170, flex = 1, value = questName, text = questName },
  { key = "zone", title = "Zone", min = 100, flex = 0.6, drop = 1, value = function(r) return r.zoneName end,
    text = function(r) return r.zoneName or nd() end },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or nd() end },
  { key = "amount", title = "Reputation", kind = "number", width = 80, align = "RIGHT", value = function(r) return r.amount end,
    text = function(r)
      if not r.amount then return nd() end
      return (r.amount > 0 and "+" or "") .. num(r.amount)
    end },
  { key = "mark", title = "", kind = "source", width = 22, sortable = false },
}

local function costText(r)
  if r.sold and tonumber(r.buy) then return W().money(r.buy) end
  if r.sold then return nd() end
  return faint("not sold")
end
WF.ITEM_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 170, flex = 1, value = function(r) return r.name or ("item " .. r.item) end,
    withIcon = function(r) return { item = r.item } end, quality = true },
  { key = "cost", title = "Costs", kind = "money", width = 90, align = "RIGHT", value = function(r) return r.sold and r.buy or nil end,
    text = costText },
  { key = "costMark", title = "", kind = "source", width = 22, sortable = false },
  { key = "sell", title = "Sells for", kind = "money", width = 90, align = "RIGHT", value = function(r) return r.sell end,
    text = function(r)
      if r.sell == nil then return nd() end
      if r.sell == 0 then return faint("none") end
      return W().money(r.sell)
    end },
}

local function zoneOfNpc(r)
  local WI = NS.WikiItem
  return isTable(WI) and isFn(WI.zoneOf) and WI.zoneOf("creature", r.npc) or nil
end
WF.VENDOR_COLUMNS = {
  { key = "name", title = "Vendor", kind = "link", min = 160, flex = 1, value = function(r) return r.name end,
    text = function(r) return r.name or (nd() .. "  " .. faint("npc " .. r.npc)) end },
  { key = "zone", title = "Zone", min = 100, flex = 0.6, drop = 1, value = zoneOfNpc,
    text = function(r) return zoneOfNpc(r) or nd() end },
  { key = "why", title = "Tied by", min = 150, flex = 0.8, value = function(r)
      if r.how == "title" then return faint("its title names the faction") end
      if r.goods > 0 then return r.goods .. " of its goods need a standing" end
      return faint("sells goods that need a standing")
    end },
}
for _, c in ipairs({ WF.QUEST_COLUMNS[5], WF.ITEM_COLUMNS[3] }) do
  c.marks = setmetatable({}, { __index = function(_, k) local F = FD() return F and F.MARKS[k] or nil end })
end

---------------------------------------------------------------------------------------------------------------
-- The list (the section's page and a group's page; rep.js splash())
---------------------------------------------------------------------------------------------------------------

local function article(word) return (word and word:match("^[AEIOUaeiou]")) and "an" or "a" end

-- the standing cell's text: the character's own (the game's), else where its race starts
function WF.standingCell(f, e)
  local F = FD()
  local p = F.mine(f.id, e)
  if p then return p.standing end
  if not F.shown(f) and not (isTable(f.start) and #f.start > 0) then return "" end
  local s = F.startFor(f, e and e.raceId, e and e.classId)
  if not s then return nd() end
  if (tonumber(s.max) or 0) <= -42000 then return faint("other side") end
  return faint("starts " .. F.word(s.base))
end

function WF.listModel(G, ctx)
  local F = FD()
  local picks = isTable(ctx) and isTable(ctx.picks) and ctx.picks or EMPTY
  G = G ~= nil and tostring(G) or nil
  local g0 = G and F.group(G) or nil
  if G and not g0 then G = nil end
  local all = picks.all == "1"
  local m = { title = "Reputation", icon = WF.ICON, sections = {} }
  if g0 then m.title, m.tag = F.groupName(g0) or G, "Factions" end
  if not F.hasPart() then
    m.sub = nil
    m.sections[1] = { kind = "list", rows = EMPTY, columns = WF.LIST_COLUMNS,
      note = "Kobold DB's Compendium part (KoboldDB_Compendium) is not installed: it holds the game's list of factions." }
    return m
  end
  local ready = waitIndex()
  local L = F.listed(all or G == "oX")
  local e = env()
  local zone = picks.zone == "mine" and e and tonumber(e.map) and ("m" .. e.map) or nil
  local total, showing = 0, 0
  for _, f in ipairs(L) do
    local gk = F.groupOf(f, L)
    if gk ~= nil and (not G or gk == G) then total = total + 1 end
  end
  local groups = {}
  for _, g in ipairs(F.GROUPS) do
    if not G or g.key == G then
      local rows = {}
      for _, f in ipairs(L) do
        if F.groupOf(f, L) == g.key and (not zone or (ready and F.zonesOf(f.id)[zone])) then
          local q, i = nil, nil
          if ready then q, i = F.counts(f.id) end
          rows[#rows + 1] = { id = f.id, name = f.name or ("faction " .. f.id), about = f.description, quests = q, items = i,
            standing = WF.standingCell(f, e) }
        end
      end
      showing = showing + #rows
      local name = F.groupName(g) or g.key
      local sw = (g.side == "N" or g.side == nil) and "either side" or F.sideWord(g.side)
      local sub = sw
      if sw:lower() == name:lower() or g.key == "oN" or g.key == "oX" then sub = nil end
      groups[#groups + 1] = { title = name, sub = sub, rows = rows, limit = #rows }
    end
  end
  local allAll = 0
  local AL = F.listed(true)
  for _, f in ipairs(AL) do if F.groupOf(f, AL) ~= nil then allAll = allAll + 1 end end
  local race = e and F.raceName(e.raceId)
  local note = "showing " .. showing .. " of " .. total
  if G ~= "oX" then
    note = note .. (all and " \194\183 every faction" or " \194\183 the game's reputation list")
  end
  if zone then
    local k = rawget(_G, "KoboldDB")
    local z = isTable(k) and isFn(k.zone) and select(2, pcall(k.zone, zone)) or nil
    note = note .. " \194\183 factions with quests in " .. (isTable(z) and z.name or "your zone")
  end
  note = note .. " \194\183 Quests give reputation with it, Items need a standing with it \194\183 Standing: the character's"
    .. " own where the game answers, else where " .. (race and (article(race) .. " " .. race) or "the character's race") .. " starts"
    .. ((all or G == "oX") and "; blank for a faction outside the game's list that has no starting standing in the data" or "")
  local more = nil
  if G ~= "oX" then
    more = all and { text = "only the game's reputation list", name = "all", key = "0" }
      or { text = "show all " .. allAll, name = "all", key = "1" }
  end
  local empty = zone and ready and showing == 0
  m.sections[1] = { kind = "list", columns = WF.LIST_COLUMNS, groups = groups, rows = EMPTY, link = factionLink,
    loading = (zone and not ready) or nil, note = note, more = more,
    empty = empty and "No faction has quests in your zone." or nil,
    picker = { name = "zone", label = "Zone", options = { { "all", "All zones" }, { "mine", "My zone" } } } }
  if G then
    m.sub = total .. " factions" .. ((G == "oX") and "" or (" \194\183 " .. ((g0.side == "N" or g0.side == nil) and "either side" or F.sideWord(g0.side))))
  else
    m.sub = total .. " factions \194\183 grouped as the game groups them, then by side"
  end
  if not ready then m.sub = m.sub .. " \194\183 counting quests and items..." end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- One faction (rep.js page())
---------------------------------------------------------------------------------------------------------------

local function questLink(r) return { kind = "quest", id = r.quest } end
local function itemLink(r) return { kind = "item", id = r.item, quality = r.quality } end
local function vendorLink(r) return r.known and { kind = "creature", id = r.npc } or nil end
local function itemOf(r) return r.item end

-- the items grouped by the standing they need, lowest first (the prototype's order)
function WF.itemGroups(rows)
  local F = FD()
  local G = {}
  for s = 0, 7 do
    local gr = {}
    for _, r in ipairs(rows) do if r.standing == s then gr[#gr + 1] = r end end
    if #gr > 0 then G[#G + 1] = { title = F.ST[s], rows = gr, limit = #gr } end
  end
  local other = {}
  for _, r in ipairs(rows) do if not F.ST[r.standing or -1] then other[#other + 1] = r end end
  if #other > 0 then G[#G + 1] = { title = "A standing not stated", rows = other, limit = #other } end
  return G
end

function WF.model(id, ctx)
  local F = FD()
  id = tonumber(id)
  local name = id and F.name(id) or nil
  if id and W().hidden("faction", id) then
    return { title = name or ("Faction " .. tostring(id)), tag = "Faction", lead = W().HIDDEN }
  end
  local f = id and F.faction(id) or nil
  local m = { title = name or ("Faction " .. tostring(id)), tag = "Faction", icon = WF.ICON, sections = {} }
  if not id or (not f and not name) then
    m.lead = "Faction " .. tostring(id) .. ": no data yet."
    return m
  end
  local ready = waitIndex()
  local L = F.hasPart() and F.listed(true) or EMPTY
  local kids = f and F.children(L, id) or EMPTY
  local par = f and f.parent and F.faction(f.parent) or nil
  local shown = f and F.shown(f)
  -- the sub line and the lead
  local sub = {}
  if f and (f.side or shown) then sub[#sub + 1] = F.sideWord(f.side) end
  if par then sub[#sub + 1] = "part of " .. (par.name or ("faction " .. par.id)) end
  if #kids > 0 then sub[#sub + 1] = #kids .. " factions in it" end
  m.sub = #sub > 0 and concat(sub, " \194\183 ") or nil
  if f and f.description then m.lead = f.description
  elseif #kids > 0 then m.lead = (name or "It") .. " groups " .. #kids .. " factions." end
  local S = m.sections
  if f and not shown then S[#S + 1] = { kind = "text", text = "Not in the game's reputation list." } end
  if not f then
    S[#S + 1] = { kind = "text", text = "Kobold DB's Compendium part (KoboldDB_Compendium) is not installed: the game's"
      .. " record of this faction (its description, side and starting standings) is not here." }
  end
  -- Factions in it
  if #kids > 0 then
    local rows = {}
    for i, k in ipairs(kids) do
      local q, n = nil, nil
      if ready then q, n = F.counts(k.id) end
      rows[i] = { id = k.id, name = k.name, quests = q, items = n }
    end
    S[#S + 1] = { title = "Factions in it", kind = "list", columns = WF.KIDS_COLUMNS, rows = rows, link = factionLink,
      limit = #rows, loading = (not ready) or nil }
  end
  -- the tabs
  local Q, left, IT, VE = EMPTY, 0, EMPTY, EMPTY
  if ready then
    Q, left = F.questRows(id)
    IT = F.itemRows(id) or EMPTY
    VE = F.vendorRows(id) or EMPTY
    Q = Q or EMPTY
  end
  if ready and (left or 0) == 0 and #Q == 0 and #IT == 0 and #VE == 0 then
    S[#S + 1] = { kind = "text", text = "The data ties no quests, items or vendors to this faction." }
  else
    local qNote = "Reputation: the amount the quest data states, before any racial bonus. " .. WF.MARKS_NOTE
      .. ((left or 0) > 0 and (" \194\183 " .. left .. " more quests are marked \"not in the game yet\" and left out") or "")
    local quests = { { kind = "list", columns = WF.QUEST_COLUMNS, rows = Q, link = questLink, limit = WF.PER,
      loading = (not ready) or nil, note = ready and #Q > 0 and qNote or nil,
      expandText = function(t) return "show all " .. num(t) .. " quests" end } }
    local items
    if ready and #IT > 0 then
      items = { { kind = "list", columns = WF.ITEM_COLUMNS, groups = WF.itemGroups(IT), rows = EMPTY, link = itemLink,
        itemOf = itemOf, note = "Grouped by the standing the item needs \194\183 Costs: the price at the faction's vendor"
          .. " (the item's list price), G read in the game's window, F a WoW Forever source, ~ the original game's"
          .. " \194\183 Sells for: what a vendor pays for it" } }
    else
      items = { { kind = "list", columns = WF.ITEM_COLUMNS, rows = EMPTY, loading = (not ready) or nil } }
    end
    local vend = { { kind = "list", columns = WF.VENDOR_COLUMNS, rows = VE, link = vendorLink, limit = 25,
      loading = (not ready) or nil,
      note = (ready and #IT == 0 and #VE > 0) and "The game's item data gives this faction's goods no standing, so they are not listed under Items" or nil } }
    local dflt = (#Q > 0 and "quests") or (#IT > 0 and "items") or (#VE > 0 and "vendors") or "quests"
    m.tabs = {
      { key = "quests", label = "Quests", count = ready and num(#Q) or nil, sections = quests },
      { key = "items", label = "Items", count = ready and num(#IT) or nil, sections = items },
      { key = "vendors", label = "Vendors", count = ready and tostring(#VE) or nil, sections = vend },
    }
    m.tab = dflt           -- the tab shown first (the prototype's: Quests, else Items, else Vendors)
    m.tabsAt = "body"
  end
  -- the info box
  local e = env()
  local race = e and F.raceName(e.raceId)
  local st = f and F.startFor(f, e and e.raceId, e and e.classId) or nil
  local BR = f and F.byRace(f, e and e.classId) or nil
  local startTxt
  if st then
    if (tonumber(st.max) or 0) <= -42000 then startTxt = "Hated, and cannot rise" .. (race and (" (" .. race .. ")") or "")
    else startTxt = F.word(st.base) .. " (" .. num(st.base) .. ((BR and race) and (", " .. race) or "") .. ")" end
  end
  local rows = {}
  rows[#rows + 1] = { "Side", (f and (f.side or shown)) and F.sideWord(f.side) or nil }
  if par then rows[#rows + 1] = { label = "Part of", value = par.name, link = { kind = "faction", id = par.id } } end
  rows[#rows + 1] = { "Starts at", startTxt }
  if BR then
    local parts = {}
    for _, b in ipairs(BR) do parts[#parts + 1] = b[1] .. ": " .. concat(b[2], ", ") end
    rows[#rows + 1] = { "By race", concat(parts, "; ") }
  end
  local p = F.mine(id, e)
  rows[#rows + 1] = { "Standing", p and (p.standing .. "  " .. num(p.within) .. " of " .. num(p.cap)) or nil }
  rows[#rows + 1] = { "Rewards by standing", (ready and #IT > 0) and "see the Items tab" or nil }
  rows[#rows + 1] = { "Reputation a kill", nil }
  rows[#rows + 1] = { "Faction id", tostring(id) }
  m.infobox = { groups = { { rows = rows } } }
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The page kinds, the tree's lines, letting the index go after leaving
---------------------------------------------------------------------------------------------------------------

function WF.crumbs(id)
  local F = FD()
  local f = F.faction(id)
  if not f then return {} end
  local L = F.listed(true)
  local gk = F.groupKey(f, L)
  local g = F.group(gk)
  if g and g.parent ~= f.id then return { { F.groupName(g) or gk, "repGroup", gk } } end
  return {}
end

function WF.children()
  local F = FD()
  local out = { { title = "All factions", kind = "rep" } }
  for _, g in ipairs(F.GROUPS) do
    if g.key ~= "oX" then out[#out + 1] = { title = F.groupName(g) or g.key, kind = "repGroup", id = g.key } end
  end
  return out
end

local inSection = false
local function onWiki(why)
  if why ~= "page" then return end
  local Wk = W()
  local c = isFn(Wk.current) and Wk.current() or nil
  local here = c and (c.kind == "rep" or c.kind == "repGroup" or c.kind == "faction") or false
  if inSection and not here then
    local function free()
      local now = isFn(Wk.current) and Wk.current() or nil
      if now and (now.kind == "rep" or now.kind == "repGroup" or now.kind == "faction") then return end
      local F = FD()
      if F then F.free() end
    end
    if isFn(NS.after) then NS.after(WF.LIST_KEEP, free) else free() end
  end
  inSection = here
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register) and isTable(FD())) then return false end
  Wk.register("rep", { build = function(_, _, ctx) return WF.listModel(nil, ctx) end, children = WF.children() })
  Wk.register("repGroup", { section = "rep",
    title = function(id) local g = FD().group(id) return g and FD().groupName(g) or nil end,
    build = function(id, _, ctx) return WF.listModel(id, ctx) end })
  Wk.register("faction", { section = "rep", title = function(id) return FD().name(id) end, crumbs = WF.crumbs,
    build = function(id, _, ctx) return WF.model(id, ctx) end })
  if not WF.listening and isFn(Wk.listen) then WF.listening = true Wk.listen(onWiki) end
  return true
end
WF.register = register
register()

return WF
