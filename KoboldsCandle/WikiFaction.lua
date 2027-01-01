-- Kobold's Candle: the Compendium's reputation pages (ticket M1-047, notes/wiki-faction.md). LOGIC ONLY: no game call,
-- no frame. M1-205: one searchable directory of factions and groups. Facts come from WikiFactionData.lua and the
-- character's own standing from the env (NS.env: the game's reputation calls live in Game.lua, read only).
--
--   Page kinds: "rep" (the section's own page: every faction, grouped as the game groups them, then by side),
--   "repGroup" (id = a group key: "67" Horde, "892" Horde Forces, "oH", "469", "891", "oA", "169", "oN", "oX") and
--   "faction" (id = the faction's id).
--   WF.listModel(groupKey, ctx) / WF.model(id, ctx) -> the page model (pure: read the index when it is built)
--
-- M1-206: filter a single faction's gains, unlocks and sellers independently.
-- Character standing and static starting reputation are separate facts.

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
WF.LIST_KEEP = 30                                         -- seconds the index is kept after leaving the section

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

local faction = { key = "name", title = "Faction", kind = "link", min = 165, flex = 1.4 }
local quests = { key = "quests", title = "Quests", kind = "number", width = 64, align = "RIGHT" }
local items = { key = "items", title = "Items", kind = "number", width = 56, align = "RIGHT" }
local function byValue(r) return r.value end
local standing = { key = "standing", title = "Standing", width = 98, sort = byValue,
  text = function(r) return r.standing or (r.faction and "Unknown" or "") end,
  colour = function(r, palette) return not r.standing and palette and palette.hubDim or nil end }
local progress = { key = "progress", title = "Progress", width = 118, align = "RIGHT", sort = byValue }
local start = { key = "start", title = "Starts at", width = 98, drop = 1 }
local side = { key = "side", title = "Side", width = 90, drop = 2 }
local group = { key = "group", title = "Group", kind = "link", min = 146, flex = 1 }
WF.LIST_COLUMNS = { faction, group, side, start, quests, items, standing, progress }
WF.MEMBER_COLUMNS = { faction, start, quests, items, standing, progress }
WF.GROUP_COLUMNS = {
  { key = "name", title = "Group", kind = "link", min = 180, flex = 1 },
  side, { key = "members", title = "Members", kind = "number", width = 84, align = "RIGHT" },
  start, standing, progress,
}
WF.KIDS_COLUMNS = { faction, quests, items, standing, progress }

local function levels(r)
  local lo, hi = r.minLevel, r.maxLevel
  if not lo then return hi and ("Up to " .. hi) or "" end
  if not hi then return lo < NS.Xp.MAX_LEVEL and (lo .. "+") or tostring(lo) end
  return lo == hi and tostring(lo) or (lo .. "–" .. hi)
end
local function kind(r) return r.kind == "repeat" and "Repeatable" or r.kind and "One-time" or "" end
local function rep(r)
  if r.amount == nil then return "" end
  return (r.amount > 0 and "+" or "") .. num(r.amount)
end
local function money(r)
  if r.money and r.money ~= 0 then return (r.money < 0 and "-" or "") .. W().money(math.abs(r.money)) end
end
-- (M1-236) the name's least width 245 (237) and Type 64 (72: "Repeatable" needs 58 with its padding): the small face
-- is wider, and a long quest name at the smallest window was newly cut
WF.QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 245, flex = 1.6 },
  { key = "minLevel", title = "Levels", width = 53, text = levels },
  { key = "kind", title = "Type", width = 64, text = kind },
  { key = "giver", title = "Starts with", kind = "link", min = 108, flex = 1, drop = 1 },
  { key = "requires", title = "Requires", min = 129, flex = 0.75 },
  { key = "xp", title = "Base XP", kind = "number", width = 75, align = "RIGHT", drop = 3 },
  { key = "money", title = "Money", kind = "money", width = 110, align = "RIGHT", text = money, drop = 2 },
  { key = "amount", reward = "rep", title = "Rep", kind = "number", width = 55, align = "RIGHT", text = rep },
}

local function costText(r)
  if r.cost then return W().money(r.cost) end
  if r.offersKnown and not r.sold then return "No seller" end
  return ""
end
WF.ITEM_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 204, flex = 1.5, quality = true },
  { key = "level", title = "Lv", kind = "number", width = 38, text = function(r) return r.level ~= 0 and r.level or "" end },
  { key = "ilvl", title = "iLvl", kind = "number", width = 42, drop = 3 },
  { key = "slot", title = "Slot", width = 76, drop = 2 },
  { key = "type", title = "Type", width = 82, drop = 4 },
  { key = "armor", title = "Armor", kind = "number", width = 57, drop = 5 },
  { key = "dps", title = "DPS", kind = "number", width = 54, drop = 6 },
  { key = "standing", title = "Standing", width = 92, text = function(r) return FD().ST[r.standing] end },
  { key = "source", title = "Vendor or quest", kind = "link", min = 148, flex = 1, drop = 1 },
  { key = "cost", title = "Base price", kind = "money", width = 113, align = "RIGHT", text = costText },
}

local function zoneOfNpc(r)
  if r.spot then return r.spot.zone end
  local WI = NS.WikiItem
  return isTable(WI) and isFn(WI.zoneOf) and WI.zoneOf("creature", r.npc) or nil
end
WF.VENDOR_COLUMNS = {
  { key = "name", title = "Vendor", kind = "link", min = 160, flex = 1, value = function(r) return r.name end,
    text = function(r) return r.name or (nd() .. "  " .. faint("npc " .. r.npc)) end },
  { key = "zone", title = "Zone", min = 100, flex = 0.6, drop = 1, value = zoneOfNpc,
    text = function(r) return zoneOfNpc(r) or nd() end },
  { key = "position", title = "Location", width = 115, drop = 1, value = function(r)
      if r.spot and r.spot.x and r.spot.y then return string.format("%.2f, %.2f", r.spot.x, r.spot.y) end
    end },
  { key = "why", title = "Tied by", min = 150, flex = 0.8, value = function(r)
      if r.how == "title" then return faint("its title names the faction") end
      if r.goods > 0 then return r.goods .. " of its goods need a standing" end
      return faint("sells goods that need a standing")
    end },
}

---------------------------------------------------------------------------------------------------------------
-- The directory and a single group's members
---------------------------------------------------------------------------------------------------------------

-- Only an ID returned by the part can own a reading. In particular, a
-- side heading is not a faction and a parent never borrows a child's value.
local function addStanding(r, f, e)
  if not f then return end
  local F = FD()
  r.faction = f.id
  local p = F.mine(f.id, e)
  if p then
    r.standing, r.value = p.standing, p.value
    r.progress = num(p.within) .. " / " .. num(p.cap)
  end
  local s = F.startFor(f, e and e.raceId, e and e.classId)
  if s then r.start = (tonumber(s.max) or 0) <= -42000 and "Other side" or F.word(s.base) end
end

local function directoryLink(r, key)
  if key == "group" then return { kind = "repGroup", id = r.groupKey } end
  return factionLink(r)
end
local function groupLink(r) return { kind = "repGroup", id = r.id } end
local function memberTip(r)
  local lines = { r.name }
  if r.about then lines[#lines + 1] = r.about end
  if r.start then lines[#lines + 1] = r.start == "Other side" and r.start or "Starts at " .. r.start end
  return lines
end

local function directoryControls(single)
  local controls = { { kind = "edit", key = "q", hint = single and "Find a faction" or "Faction or group", width = 195 } }
  if not single then
    controls[#controls + 1] = { kind = "choice", key = "all", width = 118, options = {
      { key = "", label = "Listed only" }, { key = "1", label = "All factions" } } }
  end
  controls[#controls + 1] = { kind = "choice", key = "zone", width = 104, options = {
    { key = "", label = "All zones" }, { key = "mine", label = "My zone" } } }
  controls[#controls + 1] = { kind = "choice", key = "standing", width = 133, options = {
    { key = "", label = "All standings" }, { key = "known", label = "Known" }, { key = "unknown", label = "Unknown" } } }
  return controls
end

local function toolbar(name, picks, controls, count, total)
  controls[#controls + 1] = { kind = "button", key = "reset", label = "Reset", width = 64 }
  local visit = W().visit()
  return { controls = controls, values = picks, status = count and count .. " / " .. num(total),
    change = function(key, value)
      if W().visit() ~= visit then return end
      local nextPick = {}
      if key ~= "reset" then
        for k, v in pairs(picks) do nextPick[k] = v end
        nextPick[key] = value
      end
      W().pick(name, nextPick)
    end }
end

function WF.listModel(G, ctx)
  local F = FD()
  local input = ctx and ctx.picks or EMPTY
  local picks = isTable(input.reputation) and input.reputation or { all = input.all, zone = input.zone }
  local m = { title = "Reputation", icon = WF.ICON, sections = {} }
  G = G ~= nil and tostring(G) or nil
  local selected = G and F.group(G)
  if G and not selected then m.lead = "This group is unavailable." return m end
  if selected then m.title, m.tag = F.groupName(selected), "Factions" end
  if not F.hasPart() then
    m.sections[1] = { kind = "list", rows = EMPTY, columns = WF.LIST_COLUMNS,
      empty = "The reputation list is unavailable." }
    return m
  end
  local ready, e = waitIndex(), env()
  local visibility = ready and F.visibility(e)
  local index = ready and F.index()
  local zone = picks.zone == "mine" and e and tonumber(e.map) and ("m" .. e.map) or nil
  local waiting = picks.zone == "mine" and not ready
  local problem
  if picks.zone == "mine" and not zone then problem = "Your zone is unavailable."
  elseif picks.zone == "mine" and index and index.missing.quests then problem = "Quest locations are unavailable." end
  local listed = F.listed(picks.all == "1" or G == "oX")
  local parents, buckets = {}, {}
  for _, f in ipairs(listed) do
    local key = F.groupOf(f, listed)
    if not key then parents[f.id] = f
    elseif not G or key == G then
      buckets[key] = buckets[key] or {}
      local b = buckets[key]
      b[#b + 1] = f
    end
  end
  local fold = NS.Names and NS.Names.fold or string.lower
  local q = fold(picks.q or "")
  local function matches(name) return not q or (fold(name) or ""):find(q, 1, true) end
  local function included(r)
    if picks.standing == "known" then return r.value ~= nil end
    if picks.standing == "unknown" then return r.faction and r.value == nil end
    return true
  end
  local factions, groups, totalFactions, totalGroups = {}, {}, 0, 0
  for _, g in ipairs(F.GROUPS) do
    local members = buckets[g.key]
    if members then
      local name = F.groupName(g)
      local parent = parents[g.parent]
      local sw = g.side and g.side ~= "N" and F.sideWord(g.side) or "Either"
      local gr = { id = g.key, name = name, members = #members, side = g.key ~= "oX" and sw or nil }
      addStanding(gr, parent, e)
      local matchGroup, hit = not G and matches(name), false
      totalGroups = totalGroups + 1
      for _, f in ipairs(members) do
        totalFactions = totalFactions + 1
        local label = f.name or ("Faction " .. f.id)
        if not waiting and not problem and (matchGroup or matches(label)) and
          (not zone or F.zonesOf(f.id, visibility)[zone]) then
          hit = true
          local r = { id = f.id, name = label, group = name, groupKey = g.key, about = f.description,
            side = f.side and F.sideWord(f.side) or "Either" }
          addStanding(r, f, e)
          if included(r) then
            if ready then r.quests, r.items = F.counts(f.id, visibility) end
            factions[#factions + 1] = r
          end
        end
      end
      if hit and included(gr) then groups[#groups + 1] = gr end
      if G and parent then
        local rows = { { label = "Faction", value = name, link = factionLink(parent) },
          { "Standing", gr.standing or "Unknown" } }
        if gr.progress then rows[#rows + 1] = { "Progress", gr.progress } end
        if gr.start then rows[#rows + 1] = { "Starts at", gr.start } end
        m.infobox = { title = "Group reputation", groups = { { rows = rows } } }
      end
    end
  end
  local function tab(key, label, rows, total, columns, link, tip)
    local count = not waiting and not problem and num(#rows) or nil
    local empty = problem or (total == 0 and "No factions in this list.")
      or (zone and not q and (picks.standing or "") == "" and "No faction has quests in your zone.") or "No matching rows."
    return { key = key, label = label, count = count,
      sections = { { kind = "list", key = key, columns = columns, rows = rows, link = link, tip = tip,
        loading = not ready and not problem, empty = empty, toolbar = toolbar("reputation", picks, directoryControls(G), count, total) } } }
  end
  m.tabs = { tab("factions", "Factions", factions, totalFactions, G and WF.MEMBER_COLUMNS or WF.LIST_COLUMNS, directoryLink, memberTip) }
  if not G then m.tabs[2] = tab("groups", "Groups", groups, totalGroups, WF.GROUP_COLUMNS, groupLink) end
  if not ready then m.sub = "Counting quests and items..."
  elseif index.missing.items then m.sub = "Item counts are unavailable."
  elseif index.missing.quests then m.sub = "Quest counts are unavailable."
  elseif ctx and ctx.tab == "groups" then m.sub = "Select a group to browse its members."
  else m.sub = "Quests change reputation. Items require a standing." end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- One faction (rep.js page())
---------------------------------------------------------------------------------------------------------------

local function questLink(r, key)
  if key == "giver" then return r.giverLink end
  return { kind = "quest", id = r.quest }
end
local function itemLink(r, key)
  if key == "source" then return r.sourceLink end
  return { kind = "item", id = r.item, quality = r.quality, questReward = r.questReward }
end
local function vendorLink(r) return r.known and { kind = "creature", id = r.npc } or nil end
local function itemOf(r) return r.item end
local function questTip(r)
  local lines = { r.name }
  if r.zoneName then lines[#lines + 1] = r.zoneName end
  if r.giver and r.giver ~= "" then lines[#lines + 1] = "Starts with " .. r.giver end
  if r.requires then lines[#lines + 1] = "Requires " .. r.requires end
  if r.xp then lines[#lines + 1] = num(r.xp) .. " XP" end
  if money(r) then lines[#lines + 1] = money(r) end
  return lines
end

local function controls(key, hint)
  local out = { { kind = "edit", key = "q", hint = hint, width = 180 } }
  if key == "vendors" then return out end
  if key == "quests" then
    out[#out + 1] = { kind = "choice", key = "kind", width = 112, options = {
      { key = "", label = "All quests" }, { key = "repeat", label = "Repeatable" }, { key = "once", label = "One-time" } } }
  end
  local ranks = { { key = "", label = "All standings" } }
  if key == "quests" then ranks[2] = { key = "none", label = "No standing" } end
  for i = 0, 7 do
    local word = FD().ST[i]
    if word then ranks[#ranks + 1] = { key = word, label = word } end
  end
  out[#out + 1] = { kind = "choice", key = "standing", width = 133, options = ranks }
  out[#out + 1] = { kind = "edit", key = "level", hint = "Level", width = 72 }
  return out
end

local function detailTab(key, label, hint, columns, link, data, picks)
  local source = data and data[key] or EMPTY
  local fold = NS.Names and NS.Names.fold or string.lower
  local q = fold(picks.q or "")
  local function match(t) return q and (fold(t or "") or ""):find(q, 1, true) end
  local rank, level = picks.standing, tonumber(picks.level)
  local bad = (picks.level or "") ~= "" and not (tostring(picks.level):match("^%d+$")
    and level and level >= 1 and level <= NS.Xp.MAX_LEVEL)
  local rows = {}
  local function include(r)
    if q and not (match(r.name) or match(r.giver) or match(r.source) or match(r.otherVendors) or match(r.slot) or match(r.type)
      or (key == "vendors" and match(zoneOfNpc(r)))) then return false end
    if (picks.kind or "") ~= "" and picks.kind ~= r.kind then return false end
    if (rank or "") ~= "" then
      if rank == "none" then
        if r.requires then return false end
      elseif rank ~= FD().ST[r.standing] and rank ~= r.rank and rank ~= r.ceiling then return false end
    end
    if level then
      local lo = r.minLevel or r.level
      return lo and lo <= level and (not r.maxLevel or r.maxLevel >= level)
    end
    return true
  end
  if not bad then
    for _, r in ipairs(source) do if include(r) then rows[#rows + 1] = r end end
  end
  local missing = data and (data.missing[key] or (key == "vendors" and (data.missing.offers or data.missing.items)))
  local count = data and not missing and num(#rows) or nil
  local empty = missing and #source == 0 and (key == "items" and "Item data is unavailable." or "Quest data is unavailable.")
    or bad and ("Enter a level from 1 to " .. NS.Xp.MAX_LEVEL .. ".")
    or #source == 0 and ("No known " .. (key == "items" and "unlocks" or key) .. ".") or "No matching rows."
  local s = { kind = "list", key = key, columns = columns, link = link, rows = rows, loading = not data,
    toolbar = toolbar(key, picks, controls(key, hint), count, #source), empty = empty }
  if key == "quests" then
    s.tip = questTip
    if data then
      s.note = "Reputation amounts exclude racial bonuses." .. (data.left > 0 and
        (" " .. data.left .. " more quests are marked as unreleased and hidden in Settings.") or "")
    end
  elseif key == "items" then
    s.itemOf = itemOf
    if data and data.missing.offers then s.note = "Vendor offers are unavailable." end
  else
    s.rowKey = function(r) return r.npc end
    if data and (data.missing.offers or data.missing.items) then
      s.note = "Vendor offers are unavailable."
      if #source == 0 then s.empty = s.note end
    elseif data and #data.items == 0 and #source > 0 then
      s.note = "These vendors have no standing requirements recorded for their goods."
    end
  end
  return { key = key, label = label, count = count, sections = { s } }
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
  local par = f and f.parent and not W().hidden("faction", f.parent) and F.faction(f.parent) or nil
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
    S[#S + 1] = { kind = "text", text = "Description, side and starting standings are unavailable." }
  end
  local e = env()
  -- Factions in it
  if #kids > 0 then
    local rows = {}
    local visibility = F.visibility(e)
    for i, k in ipairs(kids) do
      local q, n = nil, nil
      if ready then q, n = F.counts(k.id, visibility) end
      rows[i] = { id = k.id, name = k.name, quests = q, items = n }
      addStanding(rows[i], k, e)
    end
    S[#S + 1] = { title = "Factions in it", kind = "list", columns = WF.KIDS_COLUMNS, rows = rows, link = factionLink,
      limit = #rows, loading = (not ready) or nil }
  end
  local data = ready and F.details(id, F.visibility(e)) or nil
  local input = ctx and ctx.picks or EMPTY
  local function filters(key) return isTable(input[key]) and input[key] or EMPTY end
  if data and not (ctx and ctx.tab) and not input.quests and not next(data.missing)
    and data.left == 0 and #data.quests + #data.items + #data.vendors == 0 then
    S[#S + 1] = { kind = "text", text = "No known quests, items or vendors for this faction." }
  else
    m.tabs = {
      detailTab("quests", "Gain standing", "Quest or giver", WF.QUEST_COLUMNS, questLink, data, filters("quests")),
      detailTab("items", "Unlocks", "Item, slot or source", WF.ITEM_COLUMNS, itemLink, data, filters("items")),
      detailTab("vendors", "Vendor", "Vendor or zone", WF.VENDOR_COLUMNS, vendorLink, data, filters("vendors")),
    }
    m.tab = "quests"
    if data and #data.quests == 0 and not input.quests then
      if #data.items > 0 then m.tab = "items" elseif #data.vendors > 0 then m.tab = "vendors" end
    end
  end
  -- the info box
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
  local summary = { { "Standing", p and (p.standing .. "  " .. num(p.within) .. " of " .. num(p.cap)) or nil } }
  local groups = { { rows = summary } }
  local box = { groups = groups, summaryFirst = true }
  if data then
    local ranks, totals = {}, {}
    for _, item in ipairs(data.items) do
      if item.standing then totals[item.standing] = (totals[item.standing] or 0) + 1 end
    end
    for i = 0, 7 do
      local word = F.ST[i]
      if totals[i] and word then
        local count = totals[i] == 1 and "1 item" or (num(totals[i]) .. " items")
        ranks[#ranks + 1] = { label = word, value = count,
          choice = { text = count, name = "items", key = { standing = word }, tab = "items" } }
      end
      if p and p.standing == word and F.ST[i+1] and not (st and (tonumber(st.max) or 0) <= -42000) then
        summary[#summary + 1] = { "Next", num(p.cap - p.within) .. " to " .. F.ST[i+1] }
        -- The preview follows the character, never the race's starting rank.
        local query = filters("quests")
        if totals[i+1] and e.level and (query.q or "") == "" and (query.level or "") == ""
          and (query.kind or "") == "" and (query.standing or "") == "" then
          local preview = {}
          for _, item in ipairs(data.items) do
            if item.standing == i+1 and item.level and item.level <= e.level then preview[#preview+1] = item end
          end
          if #preview > 0 then
            m.tabs[1].sections[2] = { title = "Next standing · " .. F.ST[i+1] .. " · Level " .. e.level .. " or below",
              key = "next", kind = "list", columns = WF.ITEM_COLUMNS, rows = preview, link = itemLink, itemOf = itemOf }
          end
        end
      end
    end
    if #ranks > 0 then groups[#groups + 1] = { title = "Items by standing", rows = ranks } end
    if #data.vendors == 1 then
      local v = data.vendors[1]
      local spot = v.spot
      local where = { { label = "Vendor", value = v.name, link = vendorLink(v) } }
      if spot and spot.map and spot.x and spot.y then
        where[#where + 1] = { "Zone", spot.zone }
        box.picture = { map = spot.map, x = spot.x, y = spot.y, zone = spot.zone, label = spot.zone }
      end
      groups[#groups + 1] = { rows = where }
    end
    local seen = {}
    for _, r in ipairs(data.quests) do
      if r.home and not seen[r.home] then
        seen[r.home] = true
        local bg = NS.WikiPvpData and NS.WikiPvpData.find(r.home)
        if bg then rows[#rows + 1] = { "Battleground", bg.name, { kind = "battleground", id = bg.id } } end
      end
    end
  end
  groups[#groups + 1] = { title = "Faction", rows = rows }
  m.infobox = box
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The page kinds, the tree's lines, letting the index go after leaving
---------------------------------------------------------------------------------------------------------------

-- Merchant's Favor uses the existing faction page pair, so it also works with the
-- original parchment book. A local side switch never changes the character or auction house.
local function price(v) return v and NS.WikiList.money(v) or "—" end
local function costColumn(key, title)
  return { key = key, title = title, width = 76, kind = "money", searchable = false,
    text = function(r) return price(r[key]) end }
end
local function crateCost(key, title, drop, width)
  local column = costColumn(key, title)
  column.drop, column.width = drop, width or 68
  return column
end
local crateColumns = {
  { key = "name", title = "Crate", min = 77, flex = 1, wrap = true },
  { key = "class", title = "Class", width = 52, drop = 5 },
  { key = "accepted", title = "Accepted items", min = 110, flex = 6, wrap = true },
  { key = "cheapest", title = "Cheapest fill", min = 93, flex = 1.5, wrap = true,
    colour = function(r, palette) return r.cheapest and palette and palette.hubGreen end,
    text = function(r) return r.cheapest or "—" end },
  { key = "favor", title = "Favor", width = 50, kind = "number", drop = 4,
    text = function(r) return r.favor or "—" end },
  crateCost("coin", "Coin", 3, 46), crateCost("cratePrice", "Crate price", 2, 78),
  crateCost("fillCost", "Fill cost", 1), crateCost("perFavor", "Per Favor", nil, 63),
}

local function delivery(s, side)
  local id = side == "A" and s.npc_a or s.npc_h
  local npc = id and NS.DB.npc(id, side)
  local rows = { { "Deliver to", npc and npc.name or "Unknown", id and { kind = "creature", id = id } } }
  local map, points = next(npc and npc.spawns or EMPTY)
  if map and points[1] then
    local location = NS.WikiProfData.zoneName(map) or "Unknown"
    rows[2] = { "Zone", location .. (" · %.2f, %.2f"):format(points[1][1], points[1][2]),
      { kind = "place", id = map } }
  end
  return rows
end

-- Price the whole requested stack only when yield is fixed. A variable
-- recipe still has useful per-craft materials, but cannot promise an order total.
function WF.craftCount(recipe, quantity)
  local n = tonumber(recipe.made_min)
  if n and n > 0 and n == recipe.made_max and quantity then return math.ceil(quantity / n) end
end

local function craftRows(recipe, quantity, item, bags, quote, orderCost, rep)
  local count = WF.craftCount(recipe, quantity)
  local crafts = count or 1
  local makes = count and crafts * recipe.made_min or "Variable"
  local rows = { { "Makes", makes } }
  if recipe.spell then
    rows[#rows + 1] = { "Recipe", "View recipe", { kind = "recipe", id = recipe.spell } }
  end
  local materials = recipe.materials or EMPTY
  local cost = count and #materials > 0 and 0 or nil
  for _, mat in ipairs(materials) do
    local need = mat.count * crafts
    local have, short = FD().fillCounts(need, NS.HubShelf.bagCount(bags, mat.item))
    local amount = quote and quote(mat.item, need)
    cost = cost and amount and cost + amount or nil
    rows[#rows + 1] = item("× " .. need, mat.item)
    local ready = have and (have .. "/" .. need .. (short == 0 and " · Ready" or " · Short " .. short)) or "Unknown"
    rows[#rows + 1] = { price(amount), "Bags " .. ready }
  end
  if count and #materials > 0 then
    rows[#rows + 1] = { "Materials", price(cost) }
    if rep and rep > 0 then
      local total = cost and orderCost and cost + orderCost
      rows[#rows + 1] = { "With writ", price(total) }
      rows[#rows + 1] = { "Per rep", price(total and math.floor(total / rep + .5)) }
    end
  end
  local label = count and (count .. (count == 1 and " craft" or " crafts")) or "Per craft · variable yield"
  return rows, label
end

local function crateDetail(r, side, picks, e, quote)
  local s, groups = r.source, {}
  local function group(title, rows) groups[#groups + 1] = { title = title, rows = rows } end
  local function item(label, id, name)
    local it = not name and (NS.WikiProfData.item(id) or NS.DB.item(id, side))
    return { label, name or (it and it.name) or ("Item " .. id), { kind = "item", id = id } }
  end
  group(r.class .. " · Level " .. s.level, delivery(s, side))
  local info = { item("Crate", r.item), item("Deliver as", s.sealed) }
  if s.quest and not W().hidden("quest", s.quest, e) then
    -- A tagged name can contain the character's NPC, which differs when
    -- previewing the opposite trade faction.
    local quest = NS.DB.quest(s.quest, side)
    info[#info + 1] = { "Quest", (quest and quest.name or "Quest") .. " #" .. s.quest, { kind = "quest", id = s.quest } }
  end
  local chosen, choices, bagsOf = r.best or r.options[1], {}, { env = e }
  for _, f in ipairs(r.options) do
    if f.item == picks.fill then chosen = f end
  end
  for _, f in ipairs(r.options) do
    local label = (chosen == f and "Using " or "Use ") .. f.count
    local row = item(label, f.item, f.name)
    row.choice = { name = "fill", key = f.item, text = label, active = chosen == f }
    choices[#choices + 1] = row
    local carried, short = FD().fillCounts(f.count, NS.HubShelf.bagCount(bagsOf, f.item))
    local bags = carried and (carried .. "/" .. f.count .. (short == 0 and " · Ready" or " · Short " .. short)) or "Unknown"
    choices[#choices + 1] = { price(f.cost), "Bags " .. bags }
  end
  group("Choose one fill", choices)
  local rate = chosen.total and chosen.total > 0 and r.favor and r.favor * 10000 / chosen.total
  group("Order cost", { { "Crate price", price(r.cratePrice) }, { "Fill cost", price(chosen.cost) },
    { "Total", price(chosen.total) }, { "Favor / gold", rate and ("%.2f"):format(rate) or "—" },
    { "Coin back", price(r.coin) }, { "Net cost", price(chosen.net) }, { "Favor", r.favor or "—" },
    { "Per Favor", price(chosen.perFavor) } })
  group("Delivery items", info)
  for _, recipe in ipairs(FD().fillRecipes(chosen.item)) do
    local mats, label = craftRows(recipe, chosen.count, item, bagsOf, quote)
    group((NS.WikiProfData.name(recipe.skill_line) or "Recipe") .. " · " .. label, mats)
  end
  return { title = r.name, detail = true, groups = groups }
end

function WF.crates(ctx, side)
  local picks, e = ctx.picks, env() or {}
  local quote = NS.Game.auctionStackReader()
  local data = FD().crates(quote)
  local m = { title = "Crates", bare = true }
  if #data.rows == 0 then m.lead = "Crate requirements are unavailable." return m end
  local status, rows, selected = picks.crateStatus or "all", {}, nil
  for _, r in ipairs(data.rows) do
    if status == "all" or r.perFavor then
      rows[#rows + 1] = r
      if r.item == picks.crate then selected = r end
    end
  end
  local ledger = selected and NS.Game.crateLedger()
  local options = { { "H", "Horde" }, { "A", "Alliance" } }
  if selected then options[#options + 1] = { "summary", "All crates" } end
  if ledger then options[#options + 1] = { "ledger", "Open ledger" } end
  m.ribbon = { name = "tradeSide", selected = side, options = options,
    label = FD().name(side == "A" and 2586 or 2587),
    onPick = function(key)
      if key == "summary" then W().pick("crate", nil)
      elseif key == "ledger" then ledger(selected.item)
      else W().pick("tradeSide", key) end
    end }
  if selected then
    m.infobox = crateDetail(selected, side, picks, e, quote)
  else
    local counts = { data.crafted .. " crafted", (#data.rows - data.crafted) .. " raw" }
    for _, t in ipairs(data.tiers) do counts[#counts + 1] = t[1] .. " " .. t[2] end
    m.infobox = { title = "Waylaid crates", stackedNote = concat(counts, "  ·  "), groups = {
      { title = "Supplies", rows = { { "Crafted", data.crafted }, { "Raw", #data.rows - data.crafted } } },
      { title = "Tier", rows = data.tiers }, { rows = delivery(data.rows[1].source, side) },
    } }
  end
  m.sections = { { kind = "list", key = "crates", rows = rows, columns = crateColumns,
    filterHint = "Search crates, materials or IDs", clearPickOnFilter = picks.crate and "crate",
    picker = { name = "crateStatus", selected = status, options = { { "all", "All supplies" }, { "priced", "Priced" } } },
    empty = "No complete prices for these crates.",
    itemOf = function(r) return r.item end,
    link = function(r) return { pick = "crate", key = r.item } end,
    tip = function(r) return { r.class .. " · Level " .. r.source.level,
      "Crate " .. price(r.cratePrice) .. " · Fill " .. price(r.fillCost),
      (r.favor or "—") .. " Favor · Coin back " .. price(r.coin) } end,
    note = "Per Favor = (crate + one full stack − coin back) ÷ Favor.  A dash means unknown.",
  } }
  return m
end

local writColumns = {
  { key = "done", title = "Done", width = 44, drop = 0,
    text = function(r) return r.done == nil and "?" or (r.done and "Yes" or "·") end,
    sort = function(r) if r.done ~= nil then return r.done and 1 or 0 end end },
  { key = "name", title = "Writ", min = 140, flex = 3,
    text = function(r) return r.name .. (r.count > 1 and (" × " .. r.count) or "") end },
  { key = "profession", title = "Profession", min = 100, flex = 1, drop = 2 },
  { key = "tier", title = "Tier", width = 84, drop = 1, sort = function(r) return r.rank end },
  { key = "customer", title = "Deliver to", min = 108, flex = 2, drop = 4 },
  { key = "zone", title = "Zone", min = 100, flex = 2, drop = 3 },
  { key = "rep", title = "Rep", width = 38, kind = "number", tipTitle = "Base reputation" },
  costColumn("writPrice", "Writ price"), costColumn("itemPrice", "Item price"), costColumn("perRep", "Per rep"),
}

local function writProgress(data, picks)
  local bars, names = {}, {}
  local function add(c, name, value, heading)
    bars[#bars + 1] = { label = c.label, done = c.done, total = c.total, heading = heading,
      name = name, key = value, active = name and picks[name] == value }
  end
  add(data.all)
  for name in pairs(data.professions) do names[#names + 1] = name end
  table.sort(names)
  for i, name in ipairs(names) do add(data.professions[name], "profession", name, i == 1 and "Profession") end
  for i, tier in ipairs(data.tiers) do add(tier, "tier", i, i == 1 and "Tier") end
  return { title = data.all.done == nil and "Progress unknown" or "One-time writs", progress = bars,
    note = data.shared and "Shared writs count for each profession and once overall." or nil }
end

local function writDetail(r, side, e, quote)
  local w = r.source
  local groups = {}
  local function group(title, rows) groups[#groups + 1] = { title = title, rows = rows } end
  local function item(label, id, fallback)
    local it = NS.WikiProfData.item(id) or NS.DB.item(id, side)
    return { label, it and it.name or fallback or ("Item " .. id), { kind = "item", id = id } }
  end
  local function link(kind, id) if id then return { kind = kind, id = id } end end
  local q = NS.DB.quest(w.quest, side)
  local zone = w.zone or "Unknown"
  if w.x and w.y then zone = zone .. (" · %.2f, %.2f"):format(w.x, w.y) end
  group(nil, {
    { r.tier, r.done == nil and "Progress unknown" or (r.done and "Completed" or "Remaining") },
    { "Quest", NS.Model.taggedName(w.quest, e) or ("Quest " .. w.quest), link("quest", w.quest) },
    { "Order", "Writ #" .. w.item, link("item", w.item) },
    item("From", w.envelope), item("Bring × " .. w.count, w.wants, r.name),
    { "Deliver to", w.customer or "Unknown", link("creature", w.npc) },
    { "Zone", zone, link("place", w.map) },
  })
  local rewards = { { "+" .. r.rep .. " rep", FD().name(r.faction), link("faction", r.faction) } }
  for _, it in ipairs(q and q.reward and q.reward.items or EMPTY) do
    rewards[#rewards + 1] = item("Reward × " .. (it[2] or 1), it[1])
  end
  group("Reward", rewards)
  group("Order cost", { { "Writ price", price(r.writPrice) }, { "Item price", price(r.itemPrice) },
    { "Total", price(r.total) }, { "Per rep", price(r.perRep) } })
  local bags = { env = e }
  for _, craft in ipairs(r.recipes) do
    local rows, label = craftRows(craft.recipe, r.count, item, bags, quote, r.writPrice, r.rep)
    group(craft.name .. " · " .. label, rows)
  end
  -- (M1-236) the labels' share 0.285 (a detail box's 0.32): a writ's labels are short ("Journeyman", "Reward × 10")
  -- and "Craftsman's Writ: Elixir of Wisdom" beside "Quest" was newly cut at the smallest window. A crate's detail
  -- keeps 0.32: its labels can be a three-part price.
  return { title = r.name, groups = groups, detail = true, labelShare = 0.285 }
end

function WF.writs(ctx, side)
  local e, picks = env() or {}, ctx.picks
  side = side or picks.tradeSide or e.side or "A"
  local quote = NS.Game.auctionStackReader()
  local data = FD().writs(e, side, quote, picks.profession)
  local m = { title = "Writs" }
  if not data or data.all.total == 0 then
    m.lead = "Writ requirements are unavailable."
    return m
  end
  local rows, selected = {}, nil
  local status = picks.status or "all"
  for _, r in ipairs(data.rows) do
    if (not picks.tier or picks.tier == r.rank) and
      (status == "all" or status == "priced" and r.perRep or status == "done" and r.done or
        status == "remaining" and r.done == false) then
      rows[#rows + 1] = r
      if r.quest == picks.writ then selected = r end
    end
  end
  local ledger = selected and NS.Game.writLedger()
  local options = { { "H", "Horde" }, { "A", "Alliance" } }
  if selected then
    options[#options + 1] = { "progress", "Progress" }
    if ledger then
      options[#options + 1] = { "ledger", "Open ledger" }
    end
  end
  m.bare = true
  m.ribbon = { name = "tradeSide", selected = side, options = options,
    label = "Writs · " .. (FD().name(data.faction) or FD().sideWord(side)),
    onPick = function(key)
      if key == "progress" then W().pick("writ", nil)
      elseif key == "ledger" then ledger(selected.item)
      else W().pick("tradeSide", key) end
    end }
  local progress = writProgress(data, picks)
  m.progress = progress.progress
  m.infobox = selected and writDetail(selected, side, e, quote) or progress
  m.sections = { { kind = "list", key = "writs", rows = rows, columns = writColumns,
    filterHint = "Search writs, customers, zones or IDs", clearPickOnFilter = picks.writ and "writ",
    picker = { name = "status", selected = status, options = {
      { "all", "All writs" }, { "remaining", "Remaining" }, { "done", "Completed" }, { "priced", "Priced" } } },
    empty = data.all.done == nil and "Progress unknown. Choose All writs to see requirements." or "No matching writs.",
    itemOf = function(r) return r.item end,
    link = function(r) return { pick = "writ", key = r.quest } end,
    tip = function(r) return { r.profession .. " · " .. r.tier,
      (r.customer or "Unknown") .. " · " .. (r.zone or "Unknown"), "Quest " .. r.quest .. " · Click for details." } end,
    note = "Per rep = (writ + all requested items) ÷ base reputation.  A dash means no full auction quote.",
  } }
  return m
end

local deliveryColumns = {
  { key = "quest", title = "ID", width = 58 },
  { key = "name", title = "Quest", min = 151, flex = 1, kind = "link" },
  { key = "category", title = "Category", width = 101, drop = 2 },
  { key = "objective", title = "Objective", min = 178, flex = 3 },
  { key = "customer", title = "Deliver to", width = 101, drop = 1 },
  { key = "rewards", title = "Rewards", width = 146, align = "RIGHT",
    sort = function(r) return r.rep or r.favor or r.money end,
    sortGroup = function(r) return r.rep and 1 or r.favor and 2 or 3 end },
}

function WF.deliveries(ctx, side)
  local m = { title = "Quests", bare = true, ribbon = { name = "tradeSide", selected = side,
    options = { { "H", "Horde" }, { "A", "Alliance" } } } }
  local data, pending = FD().deliveries(env() or {}, side)
  if pending then
    W().wait(NS.WikiCreature.workOf(pending))
    m.sections = { { kind = "loading" } }
    return m
  end
  m.ribbon.label = FD().name(data.faction)
  local person = data.person
  local spot = person.spot
  m.infobox = { title = "Quests", groups = {
    { title = "Category", rows = {
      { "Trade quests", #data.rows - data.sealed }, { "Sealed crates", data.sealed },
    } },
    { title = "Trade hub", rows = {
      { "Contact", person.name, person.link },
      { "Zone", spot and spot.zone or "Unknown", spot and { kind = "place", id = spot.map } },
      { "Map", spot and ("%.2f, %.2f"):format(spot.x, spot.y) or "Unknown" },
    } },
  } }
  m.sections = { { kind = "list", key = "deliveries", rows = data.rows, columns = deliveryColumns,
    filterHint = "Search quests, objectives or IDs", empty = "No delivery quests found.",
    link = function(r) return { kind = "quest", id = r.quest, variant = "delivery:" .. side } end,
    tip = function(r) return { r.customer .. " · " .. r.zone, r.objective, r.rewards } end,
    note = "Writ quests are listed with their orders. A dash means the reward is unknown.",
  } }
  return m
end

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
  local trade = { section = "profs", title = "Merchant's Favor",
    children = { { title = "Merchant's Favor", kind = "writs" }, { title = "Waylaid crates", kind = "crate", allIds = true } },
    build = function(_, variant, ctx)
      -- New visits start with Crates. Keep explicit order links and legacy writ filters.
      local tab = ctx.picks.tradeTab or (ctx.picks.writ or ctx.picks.status) and "writs" or "crates"
      local side = ctx.picks.tradeSide or (variant == "H" or variant == "A") and variant or (env() or {}).side or "A"
      local build = tab == "crates" and WF.crates or tab == "quests" and WF.deliveries or WF.writs
      local m = build(ctx, side)
      m.title = "Merchant's Favor"
      local options = { { "crates", "Crates" }, { "writs", "Writs" } }
      if WF.deliveries then options[#options + 1] = { "quests", "Deliveries" } end
      m.tradeTabs = { name = "tradeTab", selected = tab, options = options }
      return m
    end }
  Wk.register("writs", trade)
  Wk.register("crate", { section = "profs", title = trade.title, build = trade.build })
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
