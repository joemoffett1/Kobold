-- Kobold's Candle: "Your quests", the cards' model (slice S05, ticket M1-064; S00 landed the stub, 2026-12-13).
-- LOGIC ONLY: no game call, no frame, nothing saved. THE CONTRACT IS notes/hub.md, "3.3.5 The cards' model"; what
-- this file adds to it is in notes/hub-cards-data.md. NOT SEEN IN GAME. In short:
--
--   HubCardsData.model(state, env) -> {
--     title = "Your quests", held, cap, partial, count ("7 of 40 in your log" | "7 in your log" | nil), known,
--     chip, chips = { { key, label, n } x 3 }, allFolded, empty,
--     groups = {                                        only the groups that hold something, in this order:
--       { key = "goals", title, n, folded, rows = { goal row } }                 (chip "all" only)
--       { key = "ready", title, n, tone = "good", folded, cards = { card } }
--       { key = "todo",  title, n, folded, cards = { card } }
--       { key = "dungeon", title = "In a dungeon", n, folded, cards = { card } }   (2026-12-14: dungeon quests to do)
--       { key = "elseReady", ... }
--       { key = "else",  title, n, ready, folded, rows = { else row }, zones = { { key, name, zone, n, ready, rows } } } } }
--   Every card and row has a `key` unique in the model: "card:<id>", "row:<id>", "goal:<id>" (a held goal is also
--   its card or row). xpText is the experience ready to draw ("~2,800 xp" when estimated), nil when none.
--   Chips (the mock-up's): All = every held quest; Done / To do = the cards here; "else" and goals under All only.
--   card and else row: dungeon = nil | { key, name, kind = "dungeon" | "raid", words, entrance = nil | { zone, x, y,
--            map, name, seen } } (Model.dungeonOf); a card of "In a dungeon" has dungeonGroup = true; an objective
--            with no place outdoors gets place = { text = "in City of Dalaran (dungeon)", at = the entrance | nil,
--            dungeon = true }
--   card = { key, quest, name (View's list name, tagged), level, xpText, mark = "turnin" | "progress", colour, markColour, done, failed,
--            folded, tracked (true | false | nil = not known), chain = nil | { at, of }, xp, xpEst, money (copper),
--            listed (nil | the zone the game files it under), unknown (Candle has no data for it),
--            handIn = nil | { who, link = nil | { kind = "creature", id }, place = nil | text, at = nil | { zone, x, y, map } },
--            objectives = { { text, count, have, need, done, place = nil | { text, at = nil | { zone, x, y, map } } } } }
--   else row = { quest, name, zone (the zone's name), zoneKey, level, mark, colour, markColour, done, failed, tracked,
--                xp, xpEst, money, chain }; a ready one's handIn also has zone and where ("Ashenvale, Zoram'gar Outpost")
--   card and else row (M1-089): repText = nil | "250 Undercity" | "~250 Undercity +2" (the biggest faction, "+N" more),
--            reps = nil | { "250 Undercity", "75 Darkspear Trolls", ... } (every faction, for the tooltip),
--            repShort = nil | "250 rep +2" (the amounts alone, for a line short of room); a loss is never hidden:
--            "100 Booty Bay, -500 Bloodsail Buccaneers"; Wowhead's numbers end in " W", the original game's start "~"
--   card and else row (M1-102): lvText = "33" | "all" | nil, minText = "min 28" | nil, minLevel (the shelf's own words,
--            HubShelfData.levelWords), kinds = nil | { { key = "raid"|"dungeon"|"pvp"|"elite"|"group", tip, why }, ... }
--            (HubShelfData.kindsOf: the first is the symbol before the name)
--   HubCardsData.repText(quest | id, env) -> repText, reps, repShort     the ONE wording (the shelf's "You can take" uses it)
--   HubCardsData.setChip(key) -> ok             HubCardsData.chip() -> key
--   HubCardsData.fold(questId [, on]) -> ok, folded           on = nil toggles
--   HubCardsData.foldGroup(key [, on]) -> ok, folded          key "goals" | "ready" | "todo" | "else"
--   HubCardsData.foldAll(on) -> ok              on = false opens every card; anything else folds every card
--   HubCardsData.reset()                        forgets the chip and every fold (tests); HubCardsData.forget() drops
--                                               the objective places worked out (a data reload)
--
-- The rows come from NS.View.rows(state.zone, env, {}): "ready" and "todo" are section "log" cut by Panel.logSplit,
-- "else" is section "elsewhere" cut by Panel.groups; held and cap from Panel.logCount(env). Never Panel.items (it
-- drops folded sections: "In your log, elsewhere" starts folded in the old list). state.find, state.folded, the
-- marker filter and the filter bar are not read. The chip and the folds are this file's own, kept for the session
-- in this file's locals: a /reload or a new login forgets them (the plan's S16 saves them later).
-- No action is carried: nothing here accepts, hands in, shares, abandons or tracks. `tracked` is data only.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubCardsData = NS.HubCardsData or {}
NS.HubCardsData = HubCardsData

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

HubCardsData.TITLE = "Your quests"
HubCardsData.CHIPS = { { key = "all", label = "All" }, { key = "done", label = "Done" }, { key = "todo", label = "To do" } }
-- (2026-12-14, after the owner's first look in game: "having some better organization/clarity on what is finished vs
-- what isn't would help") The quests elsewhere are TWO groups: "elseReady", ready to hand in (plain rows, each with
-- where it is handed in), then "else", still to do, cut by zone. This zone's two groups are as before.
-- (2026-12-14, the owner in game on "The Grave Knight": "this also isn't showing as a dungeon quest like it should")
-- "dungeon": the held quests done in a dungeon or raid (Model.dungeonOf, the one rule) that are not ready, shown here
-- when this zone holds the instance's entrance or the quest's giver / hand-in (View's "here"), as cards under their
-- own heading after "Still to do here"; elsewhere they stay rows of "Still to do, elsewhere", their place the
-- dungeon's name. One ready to hand in stays under its "ready" group. Not seen in game.
HubCardsData.GROUPS = { "goals", "ready", "todo", "dungeon", "elseReady", "else" }
HubCardsData.TITLES = { goals = "Goals", ready = "Ready to hand in here", todo = "Still to do here",
  dungeon = "In a dungeon", elseReady = "Ready to hand in, elsewhere", ["else"] = "Still to do, elsewhere" }
-- What Done and To do count. "all" (2026-12-14): every held quest, here and elsewhere, so the chips agree with the
-- four headings and All = Done + To do; under Done the two "ready" groups show, under To do the two "to do" groups.
-- "here": this zone's cards only, as the mock-up's picture counted them ("All 7 . Done 2 . To do 3"; the reading until
-- 2026-12-14): the two elsewhere groups then show under All only. One word to change back.
HubCardsData.CHIP_SCOPE = "all"
-- A zone gets a heading of its own in "Still to do, elsewhere" from this many quests; the zones with fewer are listed
-- together last, under OTHER_ZONES, each row saying its zone (a heading a quest would cost a line a quest: the owner
-- asked to see a lot more at a time). 1 gives every zone its own heading.
HubCardsData.ZONE_MIN = 2
HubCardsData.OTHER_ZONES = "Other zones"
-- the words when the column has nothing to show (ours: the owner has not read them)
HubCardsData.EMPTY = "Your quest log is empty."
HubCardsData.EMPTY_UNKNOWN = "Your quest log has not been read yet."
HubCardsData.EMPTY_DONE = "Nothing here is ready to hand in."          -- CHIP_SCOPE "here"
HubCardsData.EMPTY_TODO = "Nothing is left to do here."
HubCardsData.EMPTY_DONE_ALL = "Nothing is ready to hand in."            -- CHIP_SCOPE "all"
HubCardsData.EMPTY_TODO_ALL = "Nothing is left to do."

-- ---------------------------------------------------------------- the session's state (folds and the chip)
local CHIP_OK = { all = true, done = true, todo = true }
local GROUP_OK = { goals = true, ready = true, todo = true, dungeon = true, elseReady = true, ["else"] = true }
local chip = "all"
local allMode = false            -- "Minimize all" pressed: every card folded unless folded / opened one by one since
local cardFold = {}              -- [questId] = true | false: a card folded or opened by itself
local groupFold = {}             -- [groupKey] = true: a group folded to its line
local places = {}                -- ["<side>:<questId>"] = { [objective index] = place | false }: worked out once

function HubCardsData.chip() return chip end

function HubCardsData.setChip(key)
  if not CHIP_OK[key] then return false, "not a chip: " .. tostring(key) .. " (all, done or to do)" end
  chip = key
  return true
end

local function cardFolded(id)
  local v = cardFold[id]
  if v == nil then return allMode end
  return v
end

function HubCardsData.fold(questId, on)
  local id = tonumber(questId)
  if not id then return false, "not a quest: " .. tostring(questId) end
  local now
  if on == nil then now = not cardFolded(id) else now = on and true or false end
  cardFold[id] = now
  return true, now
end

function HubCardsData.foldGroup(key, on)
  if not GROUP_OK[key] then return false, "not a group: " .. tostring(key) end
  local now
  if on == nil then now = groupFold[key] ~= true else now = on and true or false end
  groupFold[key] = now or nil
  return true, now
end

function HubCardsData.foldAll(on)
  allMode = on ~= false
  cardFold = {}
  return true
end

function HubCardsData.reset()
  chip, allMode, cardFold, groupFold = "all", false, {}, {}
end

function HubCardsData.forget() places = {} end

-- ---------------------------------------------------------------- reading the logic (every call guarded)
local function try(fn, ...)
  if not isFn(fn) then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if not ok then return nil end
  return a, b, c
end

local function questOf(id, env)
  local d = NS.DB
  if not (isTable(d) and isFn(d.quest)) then return nil end
  local side = env.side
  local q = try(d.quest, id, side)
  if isTable(q) then return q end
  q = try(d.quest, id, side == "H" and "A" or "H")      -- a held quest the data has for the other side's view only
  return isTable(q) and q or nil
end

local function zoneName(key, env)
  local d = NS.DB
  if not (key and isTable(d) and isFn(d.zone)) then return nil end
  local z = try(d.zone, key, env.side)
  return isTable(z) and type(z.name) == "string" and z.name or nil
end

-- the words for a place: the data's hub there, else the zone's name
local function placeWords(map, x, y, env, zoneText)
  local d = NS.DB
  if isTable(d) and isFn(d.hubName) and x and y then
    local hub = try(d.hubName, map, x, y)
    if type(hub) == "string" and hub ~= "" then return hub end
  end
  if type(zoneText) == "string" and zoneText ~= "" then return zoneText end
  return map and zoneName("m" .. tostring(map), env) or nil
end

-- View's list name first: it is tagged by Model.distinct over the whole list, which also tags a held quest the data
-- has for the other side's view only (Model.taggedName tags within this side's family alone: review S05, SF2);
-- Model.taggedName when the row has no name.
local function nameOf(r, env)
  if type(r.name) == "string" and r.name ~= "" then return r.name end
  local M = NS.Model
  local full = isTable(M) and try(M.taggedName, r.id, env) or nil
  if type(full) == "string" and full ~= "" then return full end
  return "Quest " .. tostring(r.id)
end

local function markColour(m)
  local P = NS.Panel
  local c = isTable(P) and try(P.iconColour, m) or nil
  return type(c) == "string" and c or (isTable(m) and m.colour) or nil
end

local function trackedOf(r, env)
  local P = NS.Panel
  if not isTable(P) then return nil end
  local v = try(P.tracked, r, env)
  if v == true or v == false then return v end
  return nil
end

local function chainOf(r)
  local c = isTable(r.chain) and r.chain or nil
  local at, of = c and tonumber(c.index), c and tonumber(c.count)
  if at and of then return { at = at, of = of } end
  return nil
end

local function moneyOf(q)
  local rw = isTable(q) and isTable(q.reward) and q.reward or nil
  local m = rw and tonumber(rw.money)
  if m and m > 0 then return m end
  return nil
end

-- Where each of the data's objectives is done: the first source with a known place, its spot nearest the middle
-- of that place (Where.thin), named by the data's hub there or the zone. -> { [objective index] = place | false }
local function placesOf(q, env)
  local key = tostring(env.side) .. ":" .. tostring(q.id)
  local known = places[key]
  if known then return known end
  local out = {}
  local W = NS.Where
  local targets = isTable(W) and try(W.targets, q, env.side) or nil
  for _, t in ipairs(isTable(targets) and targets or {}) do
    if t.role == "objective" and t.objective and out[t.objective] == nil then
      local found = false
      for _, s in ipairs(isTable(t.sources) and t.sources or {}) do
        local p = isTable(s.places) and s.places[1] or nil
        if p and p.map and (tonumber(p.spots) or 0) > 0 then
          local spots = try(W.spots, s.kind, s.id, p.map)
          spots = isTable(spots) and spots or {}
          local one = try(W.thin, spots, 1)
          local spot = isTable(one) and one[1] or spots[1]
          local x, y = spot and tonumber(spot.x), spot and tonumber(spot.y)
          local where = placeWords(p.map, x, y, env, p.zone)
          local text = where
          -- an item got from someone or something: say from whom ("Skeletal Flayer, Andorhal")
          if t.kind == "item" and type(s.name) == "string" and s.name ~= "" then
            text = where and (s.name .. ", " .. where) or s.name
          end
          if text then
            found = { text = text, at = x and y and { zone = p.zoneKey or ("m" .. tostring(p.map)), x = x, y = y, map = p.map } or nil }
          end
          break
        end
      end
      out[t.objective] = found
    end
  end
  places[key] = out
  return out
end

-- Every objective, each with its count and its place (View.objectives: the game's own lines first).
local function objectivesOf(r, q, env)
  local V = NS.View
  if not isTable(V) then return {} end
  local objs = try(V.objectives, q or { id = r.id, objectives = {} }, env)
  local out = {}
  if not isTable(objs) then return out end
  -- the data's objective index of each line: by the target's id, each data objective used once
  local byId, used = {}, {}
  for i, o in ipairs(isTable(q) and isTable(q.objectives) and q.objectives or {}) do
    if isTable(o) and tonumber(o.id) then
      local id = tonumber(o.id)
      byId[id] = byId[id] or {}
      byId[id][#byId[id] + 1] = i
    end
  end
  local where = q and placesOf(q, env) or {}
  for _, o in ipairs(objs) do
    local index = nil
    for _, i in ipairs(o.id and byId[o.id] or {}) do
      if not used[i] then index = i; used[i] = true; break end
    end
    local place = index and where[index] or nil
    out[#out + 1] = {
      text = tostring(o.name or "Objective"),
      count = type(o.text) == "string" and o.text or nil,          -- "14 / 15", "? / 5", "2 in bags"
      have = tonumber(o.have), need = tonumber(o.need),
      done = o.done == true,
      place = place or nil,
    }
  end
  return out
end

-- Who takes the quest back, from the zone's row (the first who takes it, standing on the zone's map when one does),
-- and where: on the map shown when that person stands there, else their first good spawn on their own map
-- (Model.firstSpot, the reader View's own spots use). nil only when the data has no one to hand it to.
local function handInOf(r, env, zoneKey)
  local p = isTable(r.place) and r.place or nil
  if not p and isTable(r.enders) then p = r.enders[1] end
  if not (p and type(p.name) == "string" and p.name ~= "") then return nil end
  local x, y, map, zone = tonumber(p.x), tonumber(p.y), p.map, zoneKey
  if not (x and y and zone) then
    x, y, map, zone = nil, nil, nil, nil
    local d, M = NS.DB, NS.Model
    local reader = isTable(d) and (p.kind == "npc" and d.npc or p.kind == "object" and d.object) or nil
    local rec = isFn(reader) and try(reader, p.id) or nil
    if isTable(rec) and isTable(M) then
      local m, sx, sy = try(M.firstSpot, rec)
      if m and tonumber(sx) and tonumber(sy) then
        map, x, y, zone = m, tonumber(sx), tonumber(sy), "m" .. tostring(m)
      end
    end
  end
  local link = (p.kind == "npc" and tonumber(p.id)) and { kind = "creature", id = tonumber(p.id) } or nil
  local at = (x and y and zone) and { zone = zone, x = x, y = y, map = map } or nil
  return { who = p.name, link = link, at = at, place = x and y and placeWords(map, x, y, env, nil) or nil }
end

-- (M1-095, the owner in game 2026-12-14: "ready to hand in elsewhere should show the zone next to the place in the
-- zone") A ready row elsewhere: the hand-in's zone (the zone of its spot's map, else the row's own zone, View's group
-- of the hand-in), and `where` = "Ashenvale, Zoram'gar Outpost"; the zone alone when the place is the zone or none.
local function withZone(h, r, env)
  if not isTable(h) then return h end
  local at = h.at
  local zn = at and at.map and zoneName("m" .. tostring(at.map), env) or nil
  zn = zn or (at and type(at.zone) == "string" and zoneName(at.zone, env)) or nil
  if not zn and type(r.groupName) == "string" and r.groupName ~= "" then zn = r.groupName end
  h.zone = zn
  local pl = type(h.place) == "string" and h.place ~= "" and h.place or nil
  if zn and pl and pl ~= zn then h.where = zn .. ", " .. pl else h.where = zn or pl end
  return h
end

HubCardsData.withZone = withZone

-- the experience as it is drawn: "2,800 xp", "~2,800 xp" when the number is an estimate (not seen in Forever: the
-- hard rule's "~"); nil when not known or 0 (the drawing then says "reputation" or nothing)
local function xpTextOf(r)
  local P = NS.Panel
  local t = isTable(P) and try(P.xpText, r) or nil
  if type(t) == "string" and t ~= "" then return t end
  local x = tonumber(r.xp)
  if not x or x <= 0 then return nil end
  return (r.xpEst and "~" or "") .. tostring(x) .. " xp"
end

-- true when the quest gives no experience but reputation: the same reading as the shelf's xp column
-- (HubShelfData.givesRep, which says "reputation" there); nil else. HubCards draws "reputation" for it.
local function repOnly(r, q)
  local x = tonumber(r.xp)
  if x and x > 0 then return nil end
  -- (review L5) from the factions shown (the Compendium's hidden ones left out), not the raw field: "reputation"
  -- never stands with no faction behind it
  for _, x in ipairs(HubCardsData.reps(q) or {}) do if x.amount > 0 then return true end end
  return nil
end
HubCardsData.repOnly = repOnly

-- ---------------------------------------------------------------- reputation (M1-089, 2026-12-15)
-- The owner in game, 2026-12-14: "show rep next to gold/xp on right side". What a quest gives, read as the quest
-- page and the Quests table read it: the record's repReward ({ faction, amount }), each named by Rules.factionName,
-- the biggest first then by faction (Query's row.rep), less the factions the Compendium leaves out
-- (WikiQuest.visibleReps), the "~" when the record's repReward is the original game's (WikiQuest.SRC_MARK: "classic",
-- not seen in WoW Forever). One faction: "250 Undercity"; several: the biggest and "+N" ("250 Undercity +2"); each
-- one in `all` for the tooltip. ONE wording for every list of quests in the window: the shelf's "You can take" tab
-- uses this too (HubShelfData). Not seen in game.
local function num(n)
  n = tonumber(n) or 0
  local s = tostring(math.floor(math.abs(n) + 0.5)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  return (n < 0 and "-" or "") .. s
end
-- -> { { faction, amount, name, text }, ... } (biggest first), est (true: the original game's numbers) | nil,
--    mark ("W": Wowhead's number, as the quest page marks it) | nil
function HubCardsData.reps(q)
  if not (isTable(q) and isTable(q.repReward)) then return nil end
  local R = NS.Rules
  local out = {}
  for _, rr in ipairs(q.repReward) do
    if isTable(rr) and rr[1] then
      local nm = isTable(R) and try(R.factionName, rr[1]) or nil
      out[#out + 1] = { faction = rr[1], amount = tonumber(rr[2]) or 0, name = type(nm) == "string" and nm or ("faction " .. tostring(rr[1])) }
    end
  end
  table.sort(out, function(a, b)
    if a.amount ~= b.amount then return a.amount > b.amount end
    return (tonumber(a.faction) or 0) < (tonumber(b.faction) or 0)
  end)
  local WQ = NS.WikiQuest
  if isTable(WQ) and isFn(WQ.visibleReps) then
    local v = try(WQ.visibleReps, out)
    if isTable(v) then out = v end
  end
  if #out == 0 then return nil end
  local marks = isTable(WQ) and isTable(WQ.SRC_MARK) and WQ.SRC_MARK or { classic = "~", wowhead = "W" }
  local m = marks[isTable(q.src) and q.src.repReward or ""]
  local est = m == "~"
  -- (review L3) Wowhead's number keeps the "W" the quest page and the Quests table show; "~" the original game's
  local w = (m == "W") and " W" or ""
  for _, x in ipairs(out) do x.amountText = (est and "~" or "") .. num(x.amount) x.text = x.amountText .. " " .. tostring(x.name) .. w end
  return out, est or nil, (m == "W") and "W" or nil
end
-- HubCardsData.repText(quest, env) -> repText, reps, repShort (all nil for none).
--   repText: the biggest gain, "250 Undercity"; a LOSS is never hidden behind "+N" (review L2): the biggest loss
--   follows the gain, "100 Booty Bay, -500 Bloodsail Buccaneers"; the others as "+N"; "~" / " W" as the quest page.
--   A quest that only loses: its biggest loss. reps: every faction's text, for the tooltip. repShort: the amounts
--   alone for a line short of room, "250 rep +2", "100, -500 rep".
-- quest: the record, or its id (read for env.side, then the other side's view).
function HubCardsData.repText(quest, env)
  local q = quest
  if type(q) == "number" then q = questOf(q, isTable(env) and env or {}) end
  local list, _, mark = HubCardsData.reps(q)
  if not list then return nil, nil, nil end
  local all = {}
  for i, x in ipairs(list) do all[i] = x.text end
  local lead, loss = list[1], nil
  if lead.amount <= 0 then lead = list[#list]              -- only losses (or nothing gained): the biggest loss
  elseif list[#list].amount < 0 then loss = list[#list] end
  local more = #list - 1 - (loss and 1 or 0)
  local w = mark and (" " .. mark) or ""
  local function strip(t) return (w ~= "" and t:sub(-#w) == w) and t:sub(1, -#w - 1) or t end
  local text = strip(lead.text) .. (loss and (", " .. strip(loss.text)) or "") .. (more > 0 and (" +" .. more) or "") .. w
  local short = lead.amountText .. (loss and (", " .. loss.amountText) or "") .. " rep" .. (more > 0 and (" +" .. more) or "") .. w
  return text, all, short
end

-- How far a quest is: { done, of } = its objectives finished, of all its objectives (the lines a card lists: the
-- game's own first). nil when it has none to count. A folded card and a row elsewhere draw it as "2/5".
local function progressOf(objs)
  local n, d = 0, 0
  for _, o in ipairs(isTable(objs) and objs or {}) do
    if isTable(o) then
      n = n + 1
      if o.done == true then d = d + 1 end
    end
  end
  if n == 0 then return nil end
  return { done = d, of = n }
end

-- the same figure for a row elsewhere: View.objectives alone (no place is worked out for a quest that has no card)
local function rowProgress(r, q, env)
  local V = NS.View
  if not isTable(V) then return nil end
  return progressOf(try(V.objectives, q or { id = r.id, objectives = {} }, env))
end

-- The dungeon or raid a quest is done in (Model.dungeonOf, the one rule): { key, name, kind, words, entrance =
-- nil | { zone, x, y, map, name, seen } } | nil. words: "City of Dalaran (dungeon)" (Model.dungeonWords).
local function dungeonOf(id, env)
  local M = NS.Model
  if not (isTable(M) and isFn(M.dungeonOf) and type(id) == "number") then return nil end
  local d = try(M.dungeonOf, id, env)
  if not isTable(d) then return nil end
  local e = isTable(d.entrance) and d.entrance or nil
  return { key = d.key, name = d.name, kind = d.kind, words = try(M.dungeonWords, d) or tostring(d.name),
    entrance = e and { zone = e.zone, x = e.x, y = e.y, map = e.map, name = e.name, seen = e.seen } or nil }
end
HubCardsData.dungeonOf = dungeonOf
-- an objective's place when the data has none outdoors: "in City of Dalaran (dungeon)", at the entrance when known
local function dungeonPlace(dg)
  local e = dg.entrance
  return { text = "in " .. tostring(dg.words), dungeon = true,
    at = e and { zone = e.zone, x = e.x, y = e.y, map = e.map } or nil }
end

-- (M1-102) the level words and the kinds, the shelf's own (ONE wording): HubShelfData.levelWords ("33", "min 28";
-- "all" for a quest that scales) and HubShelfData.kindsOf ({ key, tip, why }, the icon's kind first). -> lvText,
-- minText, minLevel, kinds
local function levelsAndKinds(r, q, env)
  local S = NS.HubShelfData
  if not isTable(S) then return nil, nil, nil, nil end
  local mn = isTable(q) and tonumber(q.minLevel) or nil
  local lv, mt = nil, nil
  if isFn(S.levelWords) then lv, mt = try(S.levelWords, { level = r.level, minLevel = mn }) end
  local kinds = nil
  if isFn(S.kindsOf) and r.unknown ~= true then kinds = try(S.kindsOf, r.id, q, env) end
  return lv, mt, mn, isTable(kinds) and kinds or nil
end
HubCardsData.levelsAndKinds = levelsAndKinds

local function cardOf(r, env, zoneKey)
  local m = isTable(r.mark) and r.mark or {}
  local q = r.unknown ~= true and questOf(r.id, env) or nil
  local done = m.mark == "turnin"
  local objectives = objectivesOf(r, q, env)
  local dg = r.unknown ~= true and dungeonOf(r.id, env) or nil
  if dg then
    for _, o in ipairs(objectives) do if o.place == nil and not o.done then o.place = dungeonPlace(dg) end end
  end
  local repText, reps, repShort = HubCardsData.repText(q, env)
  local lvText, minText, minLevel, kinds = levelsAndKinds(r, q, env)
  return {
    lvText = lvText, minText = minText, minLevel = minLevel, kinds = kinds,
    dungeon = dg,
    progress = (not done) and progressOf(objectives) or nil,
    key = "card:" .. tostring(r.id),
    quest = r.id, name = nameOf(r, env), level = r.level,
    mark = m.mark == "turnin" and "turnin" or "progress",
    colour = m.colour, markColour = markColour(m),
    done = m.mark == "turnin", failed = m.failed and true or nil,
    folded = cardFolded(r.id), tracked = trackedOf(r, env),
    chain = chainOf(r), xp = tonumber(r.xp), xpEst = r.xpEst and true or nil, xpText = xpTextOf(r), money = moneyOf(q),
    reputation = repOnly(r, q),
    repText = repText, reps = reps, repShort = repShort,
    listed = type(r.listed) == "string" and r.listed or nil, unknown = r.unknown == true or nil,
    handIn = handInOf(r, env, zoneKey),
    objectives = objectives,
  }
end

local function elseRowOf(r, env, zoneKey)
  local m = isTable(r.mark) and r.mark or {}
  local q = r.unknown ~= true and questOf(r.id, env) or nil
  local done = m.mark == "turnin"
  local repText, reps, repShort = HubCardsData.repText(q, env)
  local lvText, minText, minLevel, kinds = levelsAndKinds(r, q, env)
  return {
    lvText = lvText, minText = minText, minLevel = minLevel, kinds = kinds,
    dungeon = r.unknown ~= true and dungeonOf(r.id, env) or nil,
    -- a ready row says where it is handed in (who, the zone and the place in it, the spot); one still to do how far
    handIn = done and withZone(handInOf(r, env, zoneKey), r, env) or nil,
    repText = repText, reps = reps, repShort = repShort,
    progress = (not done) and rowProgress(r, q, env) or nil,
    group = r.group,                                      -- View's group key (the zone's key, a log header, "?")
    key = "row:" .. tostring(r.id),
    quest = r.id, name = nameOf(r, env), level = r.level,
    zone = type(r.groupName) == "string" and r.groupName or nil, zoneKey = r.zone,
    mark = m.mark == "turnin" and "turnin" or "progress", colour = m.colour, markColour = markColour(m),
    done = m.mark == "turnin", failed = m.failed and true or nil, tracked = trackedOf(r, env),
    unknown = r.unknown == true or nil,
    xp = tonumber(r.xp), xpEst = r.xpEst and true or nil, xpText = xpTextOf(r), money = moneyOf(q), chain = chainOf(r),
    reputation = repOnly(r, q),
  }
end

-- the one rule for quests marked "not in the game yet" (Model.notInGameHidden), except that a quest IN the log is
-- always shown (the rule says so itself; asked here too so a held quest can never be lost by this file)
local function hidden(r, env)
  if type(r.id) ~= "number" then return false end
  if isTable(env.log) and env.log[r.id] ~= nil then return false end
  local M = NS.Model
  return isTable(M) and try(M.notInGameHidden, r.id, env) == true or false
end

local function goalRowsOf(state, env)
  local P = NS.Panel
  local rows = isTable(P) and try(P.goalRows, state, env) or nil
  local out = {}
  for _, r in ipairs(isTable(rows) and rows or {}) do
    local m = isTable(r.mark) and r.mark or {}
    out[#out + 1] = { key = "goal:" .. tostring(r.id), quest = r.id, name = tostring(r.name or ("Quest " .. tostring(r.id))), level = r.level,
      line = type(r.line) == "string" and r.line or nil, zoneKey = r.zone, mark = m.mark, colour = m.colour,
      missing = r.missing and true or nil, notInGame = r.notInGame }
  end
  return out
end

-- ---------------------------------------------------------------- the model
function HubCardsData.model(state, env)
  env = isTable(env) and env or {}
  local zoneKey = isTable(state) and state.zone or nil
  local P, V = NS.Panel, NS.View

  -- the count line: Panel.logCount (held from env.log; the cap only as the game reports it, env.logCap)
  local _, held, cap = nil, nil, nil
  if isTable(P) then _, held, cap = try(P.logCount, env) end
  -- another character's env (the window showing an alt) has log = {} and logKnown = false: not read, not empty
  local known = type(held) == "number" and env.logKnown ~= false
  held = known and held or 0
  cap = tonumber(cap)
  local partial = env.logPartial == true or nil
  local count = nil
  if known then
    count = tostring(held) .. (partial and "+" or "") .. (cap and (" of " .. cap) or "") .. " in your log"
  end

  -- the rows: View.rows, the default view (no search), sections "log" and "elsewhere" only
  local secs = nil
  if isTable(V) and known then secs = try(V.rows, zoneKey, env, {}) end
  local logRows, elseRows = {}, {}
  for _, s in ipairs(isTable(secs) and secs or {}) do
    if s.key == "log" or s.key == "elsewhere" then
      local into = s.key == "log" and logRows or elseRows
      for _, r in ipairs(isTable(s.rows) and s.rows or {}) do
        if isTable(r) and not hidden(r, env) then into[#into + 1] = r end
      end
    end
  end
  local open, ready = {}, {}
  if isTable(P) and isFn(P.logSplit) then
    local a, b = try(P.logSplit, logRows)
    open, ready = isTable(a) and a or {}, isTable(b) and b or {}
  end

  local readyCards, todoCards, dungeonCards = {}, {}, {}
  for _, r in ipairs(ready) do readyCards[#readyCards + 1] = cardOf(r, env, zoneKey) end
  for _, r in ipairs(open) do
    local c = cardOf(r, env, zoneKey)
    if c.dungeon then c.dungeonGroup = true dungeonCards[#dungeonCards + 1] = c else todoCards[#todoCards + 1] = c end
  end
  local elseAll = {}
  for _, r in ipairs(elseRows) do
    local e = elseRowOf(r, env, zoneKey)
    -- a dungeon quest still to do whose entrance is on this zone's map: a card of "In a dungeon" here
    local en = e.dungeon and not e.done and e.dungeon.entrance or nil
    if en and zoneKey and en.zone == zoneKey then
      local c = cardOf(r, env, zoneKey)
      c.dungeonGroup = true
      dungeonCards[#dungeonCards + 1] = c
    else
      elseAll[#elseAll + 1] = e
    end
  end
  -- (S11 review MF1) the names over the quests this column shows (the cards and the "elsewhere" rows), not over the
  -- zone's whole list: View's list name was tagged against the zone's hidden "not yet" quests too ("Return to the
  -- Bulwark (part 1 of 4)" beside its chain mark "4/10", with no other quest of that name on screen). The quests
  -- the data does not hold keep View's name.
  local D = NS.HubShelfData
  if isTable(D) and isFn(D.listNames) then
    local shown, ids = {}, {}
    for _, l in ipairs({ readyCards, todoCards, dungeonCards, elseAll }) do
      for _, e in ipairs(l) do
        shown[#shown + 1] = e
        if not e.unknown and type(e.quest) == "number" then ids[#ids + 1] = e.quest end
      end
    end
    local names = try(D.listNames, ids, env)
    if isTable(names) then
      for _, e in ipairs(shown) do
        local nm = not e.unknown and names[e.quest] or nil
        if isTable(nm) then e.name, e.base, e.tag = nm.name, nm.base, nm.tag end
      end
    end
  end

  -- The quests elsewhere, cut in two: ready to hand in (in View's order: by zone name), and still to do.
  local readyElse, todoElse = {}, {}
  for _, e in ipairs(elseAll) do
    if e.done then readyElse[#readyElse + 1] = e else todoElse[#todoElse + 1] = e end
  end

  -- The chips. CHIP_SCOPE "all" (2026-12-14): All = every held quest (one card or one row each); Done = every quest
  -- ready to hand in, here and elsewhere; To do = every quest still to do: All = Done + To do, and each chip is the
  -- sum of the two headings it shows. "here" (the mock-up's picture, hub-a-spec part 12): Done = the cards ready
  -- here, To do = the cards still to do here ("All 7 · Done 2 · To do 3").
  local scopeAll = HubCardsData.CHIP_SCOPE ~= "here"
  local chips = {}
  local nOf = { all = #readyCards + #todoCards + #dungeonCards + #elseAll,
    done = #readyCards + (scopeAll and #readyElse or 0), todo = #todoCards + #dungeonCards + (scopeAll and #todoElse or 0) }
  for i, c in ipairs(HubCardsData.CHIPS) do chips[i] = { key = c.key, label = c.label, n = nOf[c.key] } end

  local groups = {}
  local function add(g)
    g.title = HubCardsData.TITLES[g.key]
    g.folded = groupFold[g.key] == true
    groups[#groups + 1] = g
  end
  if chip == "all" then
    -- Panel.goalRow reads state.zone: with no state, a state of the zone alone (never an error row a goal)
    local goals = goalRowsOf(isTable(state) and state or { zone = zoneKey }, env)
    if #goals > 0 then add({ key = "goals", n = #goals, rows = goals }) end
  end
  if chip ~= "todo" and #readyCards > 0 then add({ key = "ready", n = #readyCards, tone = "good", cards = readyCards }) end
  if chip ~= "done" and #todoCards > 0 then add({ key = "todo", n = #todoCards, cards = todoCards }) end
  if chip ~= "done" and #dungeonCards > 0 then add({ key = "dungeon", n = #dungeonCards, cards = dungeonCards }) end
  -- "Ready to hand in, elsewhere": OPEN, one plain row a quest, green as the ready cards (tone "good"), each with
  -- where it is handed in. Under All, and under Done when the chips count every quest.
  local showReadyElse = chip == "all" or (chip == "done" and scopeAll)
  if showReadyElse and #readyElse > 0 then add({ key = "elseReady", n = #readyElse, tone = "good", rows = readyElse }) end
  -- "Still to do, elsewhere": OPEN, one plain row a quest, cut by zone in a stable order: the zone with the most
  -- quests first, then by name (then by key). A zone with fewer than ZONE_MIN quests has no heading of its own: those
  -- are listed together last (`mixed`, named OTHER_ZONES, or with no name when no zone has a heading), each row
  -- marked `showZone` so the drawing writes its zone on the row. Under All, and under To do when the chips count all.
  local showTodoElse = chip == "all" or (chip == "todo" and scopeAll)
  if showTodoElse and #todoElse > 0 then
    local byKey, zones = {}, {}
    local noZone = isTable(V) and V.NO_ZONE or "?"
    for _, e in ipairs(todoElse) do
      local key = e.group or e.zoneKey or noZone
      local z = byKey[key]
      if not z then
        z = { key = key, name = e.zone or (isTable(V) and V.NO_ZONE_NAME) or "Zone not known", zone = e.zoneKey, n = 0, rows = {} }
        byKey[key] = z
        zones[#zones + 1] = z
      end
      z.rows[#z.rows + 1] = e
      z.n = z.n + 1
    end
    table.sort(zones, function(a, b)
      if a.n ~= b.n then return a.n > b.n end
      local na, nb = tostring(a.name):lower(), tostring(b.name):lower()
      if na ~= nb then return na < nb end
      return tostring(a.key) < tostring(b.key)
    end)
    local least = tonumber(HubCardsData.ZONE_MIN) or 1
    local own, others = {}, { key = "others", name = HubCardsData.OTHER_ZONES, mixed = true, n = 0, rows = {} }
    local small = 0
    for _, z in ipairs(zones) do if z.n < least then small = small + 1 end end
    for _, z in ipairs(zones) do
      -- (review note 8) ONE zone under the least is not "Other zones 1" over a single quest: it keeps its own heading,
      -- last as the gathered block would be
      if z.n >= least or (small == 1 and #zones > 1) then own[#own + 1] = z
      else
        for _, e in ipairs(z.rows) do
          e.showZone = true
          others.rows[#others.rows + 1] = e
          others.n = others.n + 1
        end
      end
    end
    if others.n > 0 then
      if #own == 0 then others.name = nil end         -- every zone holds one quest: no heading at all, as before
      own[#own + 1] = others
    end
    local flat = {}
    for _, z in ipairs(own) do for _, e in ipairs(z.rows) do flat[#flat + 1] = e end end
    add({ key = "else", n = #flat, rows = flat, zones = own })
  end

  -- "Minimize all" reads "Open all" once every card shown is folded
  local cards, folded = 0, 0
  for _, g in ipairs(groups) do
    for _, c in ipairs(g.cards or {}) do
      cards = cards + 1
      if c.folded then folded = folded + 1 end
    end
  end

  local empty
  if not known then empty = HubCardsData.EMPTY_UNKNOWN
  elseif chip == "done" then empty = scopeAll and HubCardsData.EMPTY_DONE_ALL or HubCardsData.EMPTY_DONE
  elseif chip == "todo" then empty = scopeAll and HubCardsData.EMPTY_TODO_ALL or HubCardsData.EMPTY_TODO
  else empty = HubCardsData.EMPTY end
  if held == 0 and known then empty = HubCardsData.EMPTY end

  return {
    title = HubCardsData.TITLE,
    held = held, cap = cap, partial = partial, count = count, known = known,
    chip = chip, chips = chips,
    allFolded = cards > 0 and folded == cards,
    empty = empty,
    groups = groups,
  }
end
