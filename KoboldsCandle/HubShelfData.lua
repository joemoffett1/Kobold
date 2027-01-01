-- Kobold's Candle: the hub's shelf, the seven tabs' models (slice S03, ticket M1-062; S26 adds the "Bosses" tab).
-- LOGIC ONLY: no game call, no frame. THE CONTRACT IS notes/hub.md, "3.3.4 The shelf's model" (the one copy: the
-- model, a row's fields, every tab's column keys and kinds, where the rows come from, the one filter the shelf
-- honours). How this file meets it: notes/hub-shelf-data.md. NOT SEEN IN GAME.
--
--   HubShelfData.TABS = { "take", "mob", "npc", "item", "gath", "prof", "place" }   an outdoor zone's tabs,
--                               in this order. A dungeon or raid with a boss list begins with an eighth, "boss" (S26)
--   HubShelfData.model(state, env, tabKey) -> { zone, map, tab, tabs = { { key, label, n, ready } x 7 or 8 },
--                               columns (WikiList's column shape), rows = { row }, ready, wait, empty, note,
--                               showing = nil | { label } }
--                               (M1-088) find: { [tabKey] = text } (or the text): the shown tab's list narrowed by its own
--                               search box (FIND_TABS); then m.found = { n, of, text }, on the tab (or the chip shown)
--                               too. Matching Special groups open for the search. HubShelfData.narrow / rowTest / needle / holds: the pieces
--   HubShelfData.step() -> more, did   one slice of work for the shown zone (the last model call's): the shown tab's
--                               own first, then the other tabs' counts (gathering, places, the creature scan, the zone
--                               job). The drawing calls it from its OnUpdate. true, true after every slice; false, false
--                               when nothing is left. Every tab's n is filled by step() after the shown tab is ready;
--                               n = nil only while that work runs.
--   HubShelfData.forget(zone)   drop what is kept for a zone (nil: every zone)
--   HubShelfData.KEYS               the column keys per tab, in order (boss is S26's)
--   HubShelfData.columns(tabKey)    the tab's sortable columns (mob and npc: copies of WikiPlace's)
--
-- Where the rows come from (the same readers as the zone's own page, so the two never disagree):
--   take         All quests, from NS.View.rows(zone, env, { all = true }). Both log lists use Panel.logSplit. Never
--                Panel.items: the shelf ignores the old list's search text, folds and filter bar. The one filter it
--                honours is the marker filter (a giver's mark clicked: state.filter, state:filterIds(env)).
--   mob, npc     WikiPlaceData.scan(map) (the zone page's Creatures and People tabs), read a slice a step
--   gath         WikiPlace.gatherGroups(map) (the page's Gathering tab), places from WikiProfData.nodePoints
--   place        WikiPlace.partsRows (the page's Places tab) then WikiPlaceData.doors (the page's Dungeons box)
--   item, prof   HubZoneJob (S08): job.items (its cut: drops here, one row a vendor) and job.note, job.profs
--   boss         (S26) the dungeon page's own boss list (WikiDungeon.bossRows: Dungeon.bossList in the fights' order,
--                numbered as the page's map squares and our map's boss marks are), its creatures (WikiMap.bossCreatures,
--                the page's resolver), each boss's quests (the Maps part's quest ties). Only for a dungeon or raid the
--                Compendium lists as open (WikiDungeon.instances); a closed raid is hidden whole (every tab empty)
--   HubShelfData.chose(key)     the player pressed a tab (the shelf calls it): ends a dungeon's own pick of Bosses
-- The shown tab is worked out first; the other tabs are counted after it by step(), a slice a step, for the shown zone
-- alone (a zone or tab no longer shown is not worked on).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubShelfData = NS.HubShelfData or {}
NS.HubShelfData = HubShelfData

local type, pairs, ipairs, pcall, tostring, tonumber, next = type, pairs, ipairs, pcall, tostring, tonumber, next
local format, concat, min = string.format, table.concat, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local EMPTY = {}

HubShelfData.TABS = { "take", "mob", "npc", "item", "gath", "prof", "place" }
HubShelfData.LABELS = { take = "All quests", have = "In log here", mob = "Monsters", npc = "NPCs", item = "Items",
  gath = "Gathering", prof = "Professions", place = "Places", boss = "Bosses" }
HubShelfData.BOSS = "boss"   -- (S26) the dungeon's additional tab, first on the strip
HubShelfData.SLICE = 250     -- creature rows a step copies into the shelf's own rows (after the zone's scan is read)
HubShelfData.KEEP = 2        -- zones kept (the one shown and the one before)

-- the words (ours, not seen in game)
HubShelfData.WAIT = {
  mob = "Reading this zone's creatures...", npc = "Reading this zone's creatures...",
  item = "Items of this zone: still to come.", prof = "Professions in this zone: still to come.",
  itemWork = "Working out this zone's items...", profWork = "Working out this zone's professions...",
}
HubShelfData.EMPTY = {
  take = "Nothing to take in this zone.", have = "None of your quests is in this zone.",
  elsewhere = "None of your quests is in another zone.",
  mob = "No monsters known in this zone.", npc = "No NPCs known in this zone.", item = "No items known in this zone.",
  gath = "Nothing to gather known in this zone.", prof = "No profession lines in this zone.",
  place = "No places known in this zone.",
  takeOf = "%s has nothing for you to take.", haveOf = "None of your quests is %s's.",
  noZone = "No zone is shown.", hidden = "Not known to be in WoW Forever.",
  noGather = "Gathering: no data yet.",
  boss = "No boss of this dungeon is in Candle's data.",
}
HubShelfData.QUESTS = "%d quests"   -- (S26) a boss's quests when more than BOSS_NAMES: the count (its page lists them)
HubShelfData.BOSS_PAGE = " \194\183 its page"  -- (S26) after the Place of a boss with no one creature (a press opens its page)
HubShelfData.BOSS_NAMES = 2         -- up to this many of a boss's quests are named in the row

-- The first shelf tab keeps its "take" key. The log is a separate scope inside that tab.
HubShelfData.STATUS = { "take", "notyet", "never", "done", "special", "have", "elsewhere" }
HubShelfData.LOG_VIEW = { have = true, elsewhere = true }
HubShelfData.STATUS_AS = "chips"
HubShelfData.STATUS_LABELS = { take = "Can take", notyet = "Not yet", never = "Never", done = "Completed",
  special = "Special", have = "Here", elsewhere = "Elsewhere" }
HubShelfData.STATUS_SHORT = { take = "Take", notyet = "Not yet", never = "Never", done = "Completed",
  special = "Special", have = "Here", elsewhere = "Elsewhere" }
HubShelfData.LABELS.notyet, HubShelfData.LABELS.never, HubShelfData.LABELS.done = "Can't take yet", "Can never take", "Completed"
HubShelfData.DONE_OF = "%d of %d"   -- the Done chip's count: the zone's quests done of the zone's quests for this character
HubShelfData.QSLICE = 30            -- quests a step of the status lists' work reads (rows built, or the never scan's ids)
HubShelfData.EMPTY.special = "No special groups are available in this zone."
HubShelfData.EMPTY.notyet = "Nothing in this zone waits for you: you can take it, or never will."
HubShelfData.EMPTY.never = "Nothing in this zone is closed to you for good."
HubShelfData.EMPTY.done = "No hand-ins recorded for this zone."
HubShelfData.EMPTY.neverFolded = "Nothing else: the %s quests are folded away."
HubShelfData.EMPTY.statusOf = "None of %s's quests is in this list."
HubShelfData.WAIT.notyet = "Reading the quests you cannot take yet..."
HubShelfData.WAIT.never = "Reading the quests closed to you..."
HubShelfData.WAIT.done = "Reading the quests you have done..."
HubShelfData.REPEATABLE = "repeatable"   -- a Done row of a quest that can be done again (Labels.isRepeatable)
HubShelfData.THEIRS_FOLD = "%s quests"   -- the never list's fold: "Alliance quests" (the count after it)
HubShelfData.MIN = "min %d"         -- (M1-087) the lowest level beside the quest's level: "33 · min 28"

-- the columns' keys per tab, in order (mob and npc are WikiPlace's own column lists, as they are; boss is S26's)
-- (M1-087) no Level column on the quest lists: the level and the lowest level hang after the name (HubShelf draws them
-- in the difficulty colour and dim respectively, from row.lvText / row.minText); (M1-089) Rep on the take list
HubShelfData.KEYS = {
  take = { "mark", "name", "chain", "from", "where", "rep", "xp", "money" },
  have = { "mark", "name", "chain", "needs", "next", "xp", "money" },
  elsewhere = { "mark", "name", "zoneName", "needs", "next", "tracked" },
  notyet = { "mark", "name", "why", "from", "where" },
  never = { "mark", "name", "why", "from", "where" },
  done = { "mark", "name", "chain", "note", "from", "where" },
  item = { "name", "type", "source", "sell" },
  gath = { "name", "type", "needs", "where" },
  prof = { "prof", "what", "name", "level", "owned", "from" },
  place = { "name", "type", "what" },
  boss = { "name", "where", "quests" },
}

---------------------------------------------------------------------------------------------------------------
-- Columns
---------------------------------------------------------------------------------------------------------------

local function num(n)
  local WL = NS.WikiList
  if isTable(WL) and isFn(WL.num) then return WL.num(n) end
  return tostring(n)
end

-- the kinds: mark "icon" (row.mark, row.colour), name "link", chain "chip" (row.chain = { at, of }), level and xp
-- "number", money and sell "money", the rest "text"
local function col(key, title, kind, a, b, align)
  local c = { key = key, title = title, kind = kind, sortable = true, align = align }
  if b then c.min, c.flex = a, b else c.width = a end
  return c
end
local RIGHT = "RIGHT"
-- a quest's level: "all" below 0 (a quest that scales to the character: review L7, "scales" did not fit its column;
-- the tooltip says "Level: scales"), nothing when the data has none
HubShelfData.SCALES = "all"
local function questLevel(r)
  local l = tonumber(r.level)
  if not l then return "" end
  if l < 0 then return HubShelfData.SCALES end
  return tostring(l)
end
-- The XP column shows reputation when a quest grants reputation without XP.
local function givesRep(q)
  for _, rr in ipairs(isTable(q) and isTable(q.repReward) and q.repReward or EMPTY) do
    if isTable(rr) and (tonumber(rr[2]) or 0) > 0 then return true end
  end
  return false
end
local function xpWords(x, est, q)
  x = tonumber(x)
  if not x or x <= 0 then return givesRep(q) and HubShelfData.REPUTATION or "" end
  return num(x) .. " xp"
end
HubShelfData.REPUTATION = "reputation"
-- (M1-227) the same word in the XP cell, the first that fits it whole (seen in game 2026-12-15: "reput...")
HubShelfData.REPUTATION_FORMS = { "reputation", "rep" }
-- the same reading for the cards (HubCardsData): true when the quest record gives reputation (a gain)
HubShelfData.givesRep = givesRep
local function xpText(r)
  if type(r.xpText) == "string" then return r.xpText end
  return xpWords(r.xp, r.xpEst, r.quest)
end
HubShelfData.HAND_IN = "done, hand in"
HubShelfData.NEAR = "near "          -- Model.hubs' name of a hub the data has no place name for (Model.lua)
-- (M1-087) the level words after a quest's name: the quest's level ("33", "scales") and its lowest level ("min 28");
-- nil when the data has neither. HubShelf draws the level in its own colour and the minimum dim.
function HubShelfData.levelWords(r)
  if not isTable(r) then return nil, nil end
  local lv = questLevel(r)
  local mn = tonumber(r.minLevel)
  local minText = (mn and mn > 0) and format(HubShelfData.MIN, mn) or nil
  if lv == "" then lv = nil end
  return lv, minText
end
-- (M1-102 fix round) the same in words for a tooltip, ONE wording for the shelf and the cards: "Level 33, lowest
-- level 28", "Level: all" for a quest that scales (HubShelfData.SCALES, the word the row draws); nil for none
function HubShelfData.levelTipWords(level, minLevel)
  local lv, mn = tonumber(level), tonumber(minLevel)
  local words = lv and (lv < 0 and ("Level: " .. HubShelfData.SCALES) or ("Level " .. lv)) or nil
  if mn and mn > 0 then words = (words and (words .. ", ") or "") .. "lowest level " .. mn end
  return words
end
-- the level fields of a quest row: minLevel (the record's), lvText, minText
local function levelFields(row, q)
  row.minLevel = isTable(q) and tonumber(q.minLevel) or row.minLevel
  row.lvText, row.minText = HubShelfData.levelWords(row)
end
HubShelfData.levelFields = levelFields

-- (M1-227, the owner in game 2026-12-15: "If its multiple we can show a ... with a hover state") The Rep cell is ONE
-- line: the cards' words with the count of further factions ("+2") written "...": every faction is in the row's hover.
function HubShelfData.repDots(text)
  if type(text) ~= "string" then return "" end
  return (text:gsub(" %+%d+$", " ..."))
end
-- The cards' own reputation words, plus the numeric lead amount for sorting and every faction for the tooltip.
-- forms: what the Rep cell may draw, the first that fits its width (WikiList's `fit`), so no word is cut in half:
-- "250 Undercity ...", then the amounts alone "250 rep ...", then "250 ...".
function HubShelfData.repOf(q, env)
  local HC = NS.HubCardsData
  if not (isTable(q) and isTable(HC) and isFn(HC.repText)) then return nil end
  local okR, text, all, short, amount, changes = pcall(HC.repText, q, isTable(env) and env or {})
  if not (okR and type(text) == "string" and text ~= "") then return nil end
  local lines = {}
  for i, t in ipairs(isTable(all) and all or {}) do lines[i] = "Reputation: " .. tostring(t) end
  local forms = { HubShelfData.repDots(text) }
  if type(short) == "string" and short ~= "" then
    forms[2] = HubShelfData.repDots(short)
    forms[3] = (forms[2]:gsub(" rep", "", 1))
  end
  return { text = text, forms = forms, lines = lines, n = #lines, amount = amount, changes = changes }
end

local function questColumns(fifth, sixth, extra, logDestinations)
  local xp = col("xp", "XP", "number", 72, nil, RIGHT)
  xp.text = xpText
  -- (M1-227 review S7) a quest that gives reputation and no experience: the word "reputation" (its short form where
  -- the cell cannot hold it). On a shelf too narrow for the Rep column (the smallest window; WikiList tells `fit`
  -- what it dropped) the cell says HOW MUCH instead: the row's own short forms, "100 rep ...", "100 ...". The
  -- faction's name is in the row's hover, as every faction always is.
  xp.fit = function(r, dropped)
    if xpText(r) ~= HubShelfData.REPUTATION then return nil end
    local f = isTable(dropped) and dropped.rep and isTable(r.rep) and isTable(r.rep.forms) and r.rep.forms or nil
    if f and f[2] and f[3] then return { f[2], f[3], HubShelfData.REPUTATION_FORMS[2] } end
    return HubShelfData.REPUTATION_FORMS
  end
  -- an amount drawn there is a reputation's: the reputation's ink, not the experience's (WikiList's `rewardOf`)
  xp.rewardOf = function(r) if xpText(r) == HubShelfData.REPUTATION then return "rep" end return nil end
  -- the name: the base name, cut by the game when it must be; the tag after it, never cut (MF2: two rows of one name
  -- cut to the same "Argent Dawn Commission (c..." looked alike). The tag drops the giver the From column shows; a
  -- list that dropped the From column (a narrow shelf) shows the whole tag (WikiList's `tail`, its `dropped` keys)
  local name = col("name", "Quest", "link", 180, 1.5)
  name.text = function(r) return r.base or r.name end
  name.tail = function(r, dropped)
    local tag = r.tag
    if isTable(dropped) and dropped.from and r.tagFull then tag = r.tagFull end
    return tag and (" (" .. tag .. ")") or nil
  end
  -- (2026-12-14) a dungeon or raid quest (Model.dungeonOf, the one rule): the kind symbol before its name
  name.lead = function(r) return r.kindKey end
  local mark = col("mark", "!", "icon", 22)
  mark.tipTitle = "Quest status"
  if logDestinations then
    local tracked = col("tracked", "Track", "text", 58)
    tracked.text = function() return "" end -- the card's checkbox paints this cell
    sixth.sort = function(r) return r.ready and 1 or r.progress end
    return { mark, name, fifth, sixth, extra, tracked }
  end
  local chain = col("chain", "Chain", "chip", 46)
  chain.sortGroup = function(r) return isTable(r.chain) and tonumber(r.chain.at) or nil end
  chain.sort = function(r) return isTable(r.chain) and tonumber(r.chain.of) or nil end
  local out = { mark, name, chain, fifth, sixth }
  if extra then out[#out + 1] = extra end
  out[#out + 1] = xp
  out[#out + 1] = col("money", "Gold", "money", 64, nil, RIGHT)
  return out
end
-- (M1-089) the take list's Rep column: narrow; the row's tooltip has every faction. (M1-227) one line, the first of
-- the row's forms that fits (repOf), further factions as "..."
local function repColumn()
  local c = col("rep", "Rep", "text", 80, 0.3)
  c.text = function(r) return isTable(r.rep) and HubShelfData.repDots(r.rep.text) or "" end
  c.fit = function(r) return isTable(r.rep) and r.rep.forms or nil end
  c.sort = function(r) return isTable(r.rep) and r.rep.amount or nil end
  return c
end
-- (M1-090..092) the status lists: the name (as the take list's), why, and who gives it
local function statusColumns(kind)
  local base = questColumns(col("from", "From", "text", 110, 0.6), col("where", "Where", "text", 90, 0.4))
  local mark, name, chain, from, where = base[1], base[2], base[3], base[4], base[5]
  local why = col(kind == "done" and "note" or "why", kind == "done" and "Note" or "Why", "text", 130, 0.9)
  why.text = function(r) return tostring(r.why or "") end
  why.sort = function(r) return r.why end
  if kind == "done" then return { mark, name, chain, why, from, where } end
  return { mark, name, why, from, where }
end
HubShelfData.NO_DATA = "no data yet"
HubShelfData.NO_SALE = "no sale"
local function money(c)
  local WL = NS.WikiList
  if isTable(WL) and isFn(WL.money) then return WL.money(c) end
  return tostring(c) .. "c"
end
-- the zone job's rows (S08): the price, "no sale" when the game buys it for nothing; the level
-- (levelText); owned true / false "Yes" / "No", nil "no data yet" (no env tells it today: never guessed)
local function sellText(r)
  local s = tonumber(r.sell)
  if s then return money(s) end
  return r.noSale and HubShelfData.NO_SALE or ""
end
local function profLevel(r)
  if type(r.levelText) == "string" then return r.levelText end
  return r.level ~= nil and tostring(r.level) or ""
end
local function ownedText(r)
  if r.owned == true then return "Yes" end
  if r.owned == false then return "No" end
  if r.kind == "recipe" then return HubShelfData.NO_DATA end
  return ""
end
local function withText(c, fn) c.text = fn return c end
local COLUMNS = {
  -- the quest tabs' widths as the mock-up's (hub_0.png at 788: Quest about 240, From 156, Where 130, XP 72, Gold 60;
  -- S11 moved them there from the name-heavy first cut, which gave Quest about 295 and From and Where under 110)
  take = questColumns(col("from", "From", "text", 110, 0.7), col("where", "Where", "text", 90, 0.5), repColumn()),
  have = questColumns(col("needs", "Still needs", "text", 110, 0.7), col("next", "Where next", "text", 90, 0.5)),
  elsewhere = questColumns(col("zoneName", "Zone", "text", 82, 0.5),
    col("needs", "Progress", "text", 94, 0.6), col("next", "Next stop", "text", 104, 0.8), true),
  notyet = statusColumns("notyet"), never = statusColumns("never"), done = statusColumns("done"),
  item = { col("name", "Item", "link", 160, 1), col("type", "Kind", "text", 90, 0.4),
    col("source", "Comes from", "text", 120, 0.8), withText(col("sell", "Sells for", "money", 84, nil, RIGHT), sellText) },
  gath = { col("name", "What", "link", 160, 1), col("type", "Kind", "text", 80, 0.4),
    col("needs", "Needs", "text", 110, 0.5), col("where", "Where", "text", 110, 0.6) },
  prof = { col("prof", "Profession", "text", 100, 0.5), col("what", "What is here", "text", 90, 0.5),
    col("name", "Name", "link", 150, 1), withText(col("level", "Level", "number", 60, nil, RIGHT), profLevel),
    withText(col("owned", "Owned", "text", 80), ownedText), col("from", "From", "text", 100, 0.6) },
  place = { col("name", "Place", "link", 160, 1), col("type", "Kind", "text", 90, 0.5),
    col("what", "What is there", "text", 140, 1) },
  -- (S26) the boss's number and name in ONE text ("3. Miner Johnson": the number is the page's and the map mark's, so
  -- nothing is placed beside the name by a width). Place uses the dungeon page's floor choices.
  -- Quests are listed by name when few, else the count.
  boss = { withText(col("name", "Boss", "link", 170, 1), function(r)
      return (r.order and (tostring(r.order) .. ". ") or "") .. tostring(r.name or "")
    end),
    -- a boss with no one creature (kind "boss", noCreature): its press opens the boss's page, so its Place says so
    withText(col("where", "Place", "text", 110, 0.6), function(r)
      return r.noCreature and (tostring(r.where or "") .. HubShelfData.BOSS_PAGE) or tostring(r.where or "")
    end),
    col("quests", "Quests", "text", 150, 1) },
}

-- These cells contain words as well as counts. Compare the numbers before formatting.
COLUMNS.gath[3].sort = function(r) return r.skill end
COLUMNS.gath[4].sort = function(r) return r.spawns end

-- mob and npc: WikiPlace's own two lists, copied
-- (npc: one column more at the end, "Where": the quest hub at its first spawn, row.where; blank when none is near)
local copied = {}
local WHERE_COL = col("where", "Where", "text", 90, 0.6)
local function copyColumns(src, extra)
  if not isTable(src) then return {} end
  local hit = copied[src]
  if hit then return hit end
  local out = {}
  local function append(c)
    local d = {}
    for k, v in pairs(c) do d[k] = v end
    d.sortable = true
    out[#out + 1] = d
  end
  for _, c in ipairs(src) do append(c) end
  if extra then append(extra) end
  copied[src] = out
  return out
end

function HubShelfData.columns(tabKey)
  if COLUMNS[tabKey] then return COLUMNS[tabKey] end
  local WPl = NS.WikiPlace
  if isTable(WPl) then
    if tabKey == "mob" then return copyColumns(WPl.CREATURE_COLUMNS, NS.WikiCreature.GOLD_COLUMN) end
    if tabKey == "npc" then return copyColumns(WPl.PEOPLE_COLUMNS, WHERE_COL) end
  end
  return {}
end

---------------------------------------------------------------------------------------------------------------
-- What is kept, per zone
---------------------------------------------------------------------------------------------------------------

local zones, order = {}, {}

local function keep(zone)
  local z = zones[zone]
  if z then
    for i, k in ipairs(order) do if k == zone then table.remove(order, i) break end end
    order[#order + 1] = zone
    return z
  end
  z = { tabs = {}, quests = nil }
  zones[zone] = z
  order[#order + 1] = zone
  while #order > HubShelfData.KEEP do
    local old = table.remove(order, 1)
    zones[old] = nil
  end
  return z
end

function HubShelfData.forget(zone)
  if zone == nil then
    zones, order = {}, {}
    return
  end
  zones[zone] = nil
  for i, k in ipairs(order) do if k == zone then table.remove(order, i) break end end
end

-- the zone's record (the place pages' reader, so a zone the page knows is the zone the shelf knows)
local function zoneOf(key)
  local PD = NS.WikiPlaceData
  if isTable(PD) and isFn(PD.zone) then
    local ok, z = pcall(PD.zone, key)
    if ok and isTable(z) then return z end
  end
  local D = NS.DB
  if isTable(D) and isFn(D.zone) then
    local ok, z = pcall(D.zone, key)
    if ok and isTable(z) then return z end
  end
  return nil
end
local function placeHidden(key)
  local PD = NS.WikiPlaceData
  if isTable(PD) and isFn(PD.hidden) and PD.hidden(key) then return true end
  local W = NS.Wiki
  if isTable(W) and isFn(W.hidden) then
    local ok, h = pcall(W.hidden, "place", key)
    if ok and h == true then return true end
  end
  return false
end

---------------------------------------------------------------------------------------------------------------
-- The two quest tabs (View.rows; never Panel.items)
---------------------------------------------------------------------------------------------------------------

-- The names of ONE list the hub shows (S11 review MF1): Model.distinct over that list's own quests, so a quest is
-- tagged only against another of its name IN THAT LIST (the zone's hidden "not yet" quests and the rest of the data
-- no longer tag it; the CLAUDE.md rule's "Model.distinct for a list"). ids: the list's quest ids in order. from
-- (optional): { [id] = the giver's name the row's From column shows }: the tag's "from <that giver>" part is dropped
-- (the column says it), unless nothing else would be left of the tag (MF2). The quests the character holds are
-- never hidden as another race's or class's variant (opts.keep, Model.distinct's own rule).
-- -> { [id] = { name = "Base (tag)", base = "Base", tag = "tag" | nil, tagFull = the whole tag | nil } }
function HubShelfData.listNames(ids, env, from)
  env = isTable(env) and env or {}
  local M = NS.Model
  local out = {}
  local tags = nil
  if isTable(M) and isFn(M.distinct) then
    local keep = {}
    if isTable(env.log) then for id in pairs(env.log) do keep[id] = true end end
    local ok, t = pcall(M.distinct, ids, env, { keep = keep })
    tags = ok and isTable(t) and t or nil
  end
  for _, id in ipairs(isTable(ids) and ids or EMPTY) do
    local base = nil
    if isTable(M) and isFn(M.taggedName) then
      local ok, _, plain = pcall(M.taggedName, id, env)
      if ok and type(plain) == "string" then base = plain end
    end
    base = base or ("Quest " .. tostring(id))
    local full = tags and type(tags[id]) == "string" and tags[id] ~= "" and tags[id] or nil
    local tag = full
    local giver = isTable(from) and from[id] or nil
    if tag and type(giver) == "string" and giver ~= "" then
      local mine, kept = "from " .. giver, {}
      for part in (tag .. ", "):gmatch("(.-), ") do
        if part ~= mine then kept[#kept + 1] = part end
      end
      if #kept > 0 then tag = table.concat(kept, ", ") end
    end
    out[id] = { name = tag and (base .. " (" .. tag .. ")") or base, base = base, tag = tag, tagFull = full }
  end
  return out
end

-- never two bare identical names in one list: where the list's own tags leave two alike (a tag Model.distinct could
-- not find, a quest the data does not hold), the quest's number as the last resort
-- (a take row is told apart by its name AND its From: two "Argent Dawn Commission (choice)" from two givers are
-- two different rows to the eye; where two are still alike, the whole tag, then the number)
local function seenKey(r) return tostring(r.name) .. "\0" .. tostring(r.from or "") end
local function setName(r, nm)
  r.name, r.base, r.tag, r.tagFull = nm.name, nm.base, nm.tag, nm.tagFull or nm.tag
end
local function distinctNames(rows, names)
  local function twiceOf()
    local seen, twice = {}, {}
    for _, r in ipairs(rows) do
      local k = seenKey(r)
      if seen[k] then twice[k] = true end
      seen[k] = true
    end
    return twice
  end
  local twice = twiceOf()
  if not next(twice) then return end
  for _, r in ipairs(rows) do
    local nm = names[r.id]
    if twice[seenKey(r)] and nm and nm.tagFull and nm.tagFull ~= r.tag then
      setName(r, { name = nm.base .. " (" .. nm.tagFull .. ")", base = nm.base, tag = nm.tagFull })
    end
  end
  twice = twiceOf()
  local seen = {}
  for _, r in ipairs(rows) do
    local k = seenKey(r)
    if seen[k] then
      local tag = (r.tag and (r.tag .. ", ") or "") .. "id " .. tostring(r.id)
      setName(r, { name = tostring(r.base or r.name) .. " (" .. tag .. ")", base = r.base or r.name, tag = tag })
      k = seenKey(r)
    end
    seen[k] = true
  end
end

local function sectionOf(secs, key)
  for _, s in ipairs(secs or EMPTY) do if s.key == key then return s.rows or EMPTY end end
  return EMPTY
end
-- Panel.logSplit (the window's own rule: unfinished by level, then name, then id; the ready ones in View's order).
-- Panel.lua is a drawing file; this copy is used only when it is not loaded (a test with no frames).
local function logSplit(rows)
  local P = NS.Panel
  if isTable(P) and isFn(P.logSplit) then return P.logSplit(rows) end
  local open, ready = {}, {}
  for _, r in ipairs(rows) do
    if isTable(r.mark) and r.mark.mark == "turnin" then ready[#ready + 1] = r else open[#open + 1] = r end
  end
  local function lvl(r) return (type(r.level) == "number" and r.level >= 0) and r.level or math.huge end
  table.sort(open, function(a, b)
    local la, lb = lvl(a), lvl(b)
    if la ~= lb then return la < lb end
    local na, nb = tostring(a.name or ""), tostring(b.name or "")
    if na ~= nb then return na < nb end
    return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
  end)
  return open, ready
end

local function questRecord(id, env)
  local D = NS.DB
  if not (isTable(D) and isFn(D.quest)) then return nil end
  local ok, q = pcall(D.quest, id, env.side)
  if ok and isTable(q) then return q end
  ok, q = pcall(D.quest, id, env.side == "H" and "A" or "H")
  return ok and isTable(q) and q or nil
end
local function moneyOf(q)
  local m = isTable(q) and isTable(q.reward) and tonumber(q.reward.money) or nil
  return (m and m > 0) and m or nil
end
local MARK = { take = "take", turnin = "turnin", progress = "progress" }
local function chainOf(r)
  local c = r.chain
  if isTable(c) and tonumber(c.index) and tonumber(c.count) then return { at = c.index, of = c.count } end
  return nil
end
local function spot(zone, p)
  if isTable(p) and type(p.x) == "number" and type(p.y) == "number" then
    return { zone = zone, points = { { p.x, p.y } } }
  end
  return nil
end
-- the zone's quest hubs by key: their names (Model.hubs, the same hubs View.areas names)
local function hubNames(zone, env)
  local out = {}
  local M = NS.Model
  if not (isTable(M) and isFn(M.hubs)) then return out end
  local ok, hubs = pcall(M.hubs, zone, env.side)
  for _, h in ipairs(ok and isTable(hubs) and hubs or EMPTY) do
    if type(h.key) == "string" and type(h.name) == "string" then out[h.key] = h.name end
  end
  return out
end
-- the zone's NAMED hubs (Model.hubs with a place name from DB.hubName), with their middle on the zone's map
local function namedHubs(zone, env)
  local out = {}
  local M = NS.Model
  if not (isTable(M) and isFn(M.hubs)) then return out end
  local ok, hubs = pcall(M.hubs, zone, env.side)
  for _, h in ipairs(ok and isTable(hubs) and hubs or EMPTY) do
    if h.named and type(h.name) == "string" and tonumber(h.x) and tonumber(h.y) then out[#out + 1] = h end
  end
  return out
end
-- the nearest named hub to a spot of the zone's map: "near <its name>" (S11 review SF1: a giver no named place is
-- within DB.hubName's reach of had an empty Where); nil when the zone has none
local function nearestNamed(named, x, y)
  x, y = tonumber(x), tonumber(y)
  if not (x and y) then return nil end
  local best, bestD = nil, nil
  for _, h in ipairs(named) do
    local dx, dy = h.x - x, h.y - y
    local d = dx * dx + dy * dy
    if not bestD or d < bestD then best, bestD = h, d end
  end
  return best and (HubShelfData.NEAR .. best.name) or nil
end
local function hubAt(map, x, y)
  local D = NS.DB
  if not (isTable(D) and isFn(D.hubName) and map and x and y) then return nil end
  local ok, h = pcall(D.hubName, map, x, y)
  return ok and type(h) == "string" and h ~= "" and h or nil
end

-- "Where next" of a quest in progress: where the first objective not done is found (Box.objectiveWhere, the quest
-- page's own words), kept per quest for the build
local function nextPlace(q, env, wk)
  local list = wk[q.id]
  if list == nil then
    local B = NS.Box
    list = false
    if isTable(B) and isFn(B.objectiveWhere) then
      local ok, l = pcall(B.objectiveWhere, q.id, env)
      if ok and isTable(l) then list = l end
    end
    wk[q.id] = list
  end
  if not list or #list == 0 then return nil end
  local V = NS.View
  local open = {}
  if isTable(V) and isFn(V.objectives) then
    local ok, objs = pcall(V.objectives, q, env)
    for _, o in ipairs(ok and isTable(objs) and objs or EMPTY) do
      if o.done ~= true and o.id then open[o.id] = true end
    end
  end
  for _, e in ipairs(list) do
    if open[e.id] and not e.none then return e.text end
  end
  for _, e in ipairs(list) do if not e.none then return e.text end end
  return nil
end

local function todoOf(q, env)
  local V = NS.View
  if not (isTable(V) and isFn(V.todo) and q) then return nil end
  local ok, t = pcall(V.todo, q, env)
  return ok and type(t) == "string" and t ~= "" and t or nil
end

-- (M1-102, 2026-12-15; fix round) a quest's KINDS, the ONE reading for every list of quests in the window (the shelf's
-- quest tabs, the cards and rows of "Your quests"):
--   HubShelfData.kindsOf(id, q, env) -> { { key, tip, why }, ... } (the icon's kind first), dungeon | nil
-- key: what the quest page's labels call it (Labels.of): "raid" | "dungeon" when the game's tag says so or the quest is
-- filed under a dungeon or raid zone (the coordinator's call for the owner, 2026-12-15: the icon follows what the
-- game calls the quest), "pvp" | "elite" | "group". Labels' raid from questFlags 64 ALONE is not taken: it is on
-- battleground quests too ("The Battle for Arathi Basin!", flags 72) and on the Craftsman's Writs. tip: "Dungeon
-- quest: The Deadmines" when Model.dungeonOf places it in an instance (its kind then wins), else "Dungeon quest";
-- "PvP quest", "Elite quest", "Group quest (5)"; why: the label's own sentence (the game, Wowhead's Forever page, the
-- quest's zone). The narrow rule (Model.dungeonOf) still alone decides the "In a dungeon" heading and the map.
-- Cached per record table and side.
HubShelfData.KIND_TIP = { raid = "Raid quest", dungeon = "Dungeon quest", pvp = "PvP quest", elite = "Elite quest",
  group = "Group quest", buy = "Every item can be bought" }
HubShelfData.KIND_ORDER = { "raid", "dungeon", "pvp", "elite", "group", "buy" }
local kindCache = setmetatable({}, { __mode = "k" })
local function instanceByTagOrZone(q)
  local tag = type(q.tag) == "string" and q.tag:lower() or nil
  if tag == "raid" or tag == "dungeon" then return tag end
  local D = NS.DB
  if type(q.home) == "string" and isTable(D) and isFn(D.zone) then
    local ok, z = pcall(D.zone, q.home)
    if ok and isTable(z) and (z.kind == "raid" or z.kind == "dungeon") then return z.kind end
  end
  return nil
end
function HubShelfData.kindsOf(id, q, env)
  local cacheKey = isTable(q) and q or nil
  local sideKey = tostring(isTable(env) and env.side or "")
  local hit = cacheKey and kindCache[cacheKey]
  if hit and hit[sideKey] then return hit[sideKey].list, hit[sideKey].dungeon end
  local byKey, dg = {}, nil
  local M = NS.Model
  if type(id) == "number" and isTable(M) and isFn(M.dungeonOf) then
    local ok, d = pcall(M.dungeonOf, id, env)
    if ok and isTable(d) then dg = d end
  end
  local L = NS.Labels
  local inst = isTable(q) and instanceByTagOrZone(q) or nil
  if isTable(q) and isTable(L) and isFn(L.of) then
    local ok, ls = pcall(L.of, q, isTable(env) and env.side or nil, env)
    for _, l in ipairs(ok and isTable(ls) and ls or EMPTY) do
      local k = isTable(l) and l.key
      if (k == "raid" or k == "dungeon") and inst then
        k = dg and dg.kind or k                        -- the instance Model places it in names its kind
        if not byKey.raid and not byKey.dungeon then
          byKey[k] = { key = k, tip = HubShelfData.KIND_TIP[k] .. (dg and (": " .. tostring(dg.name or "?")) or ""),
            why = type(l.tip) == "string" and l.tip or nil }
        end
      elseif (k == "pvp" or k == "elite" or k == "group") and not byKey[k] then
        local gs = k == "group" and tostring(l.text or ""):match("%((%d+)%)") or nil
        byKey[k] = { key = k, tip = HubShelfData.KIND_TIP[k] .. (gs and (" (" .. gs .. ")") or ""),
          why = type(l.tip) == "string" and l.tip or nil }
      elseif k == "buyable" and not byKey.buy then
        -- (the owner, 2026-12-27) every item the quest asks for is sold by a vendor or on the auction house
        byKey.buy = { key = "buy", tip = HubShelfData.KIND_TIP.buy, why = "From a vendor or the auction house." }
      end
    end
  end
  -- placed in an instance by Model with no tag or zone to say it (a target inside): still that instance's kind
  if dg and not byKey.raid and not byKey.dungeon then
    local k = dg.kind == "raid" and "raid" or "dungeon"
    byKey[k] = { key = k, tip = HubShelfData.KIND_TIP[k] .. ": " .. tostring(dg.name or "?") }
  end
  local list = {}
  for _, k in ipairs(HubShelfData.KIND_ORDER) do if byKey[k] then list[#list + 1] = byKey[k] end end
  if #list == 0 then list = nil end
  if cacheKey then
    kindCache[cacheKey] = kindCache[cacheKey] or {}
    kindCache[cacheKey][sideKey] = { list = list, dungeon = dg }
  end
  return list, dg
end

-- (2026-12-14) the dungeon or raid a quest is done in (Model.dungeonOf): its facts and its kind symbol's key;
-- (M1-102) every kind of the quest (HubShelfData.kindsOf) in row.kinds, the first one's symbol in row.kindKey
local function dungeonFields(row, env, q)
  local M = NS.Model
  if not (isTable(M) and type(row.id) == "number") or row.unknown then return end
  local list, d = HubShelfData.kindsOf(row.id, q, env)
  if isTable(d) then row.dungeon = d end
  row.kinds = list
  row.kindKey = list and ("kind:" .. list[1].key) or nil
end
HubShelfData.dungeonFields = dungeonFields

-- Read the same held sections as the cards. The map can hide a quest or remember a manual "done" note.
-- Neither is a hand-in. Recheck only those records for this index, leaving the shared View rows untouched.
local function questSections(zc, zone, env)
  local V = NS.View
  if not (isTable(V) and isFn(V.rows)) then return nil end
  local ok, secs = pcall(V.rows, zone, env, { all = true })
  if not ok or not isTable(secs) then return nil end
  if zc.source == secs and zc.sourceEnv == env then return zc.sections end
  local by, out = {}, {}
  for _, s in ipairs(secs) do
    for _, r in ipairs(s.rows or EMPTY) do
      local key = s.key
      if key == "other" and r.mark and (r.mark.ignored or
          (r.mark.mark == "done" and not (env.done and env.done[r.id]))) then
        local q = questRecord(r.id, env)
        if q and isFn(V.mark) then
          local copy = {}
          for k, value in pairs(r) do copy[k] = value end
          copy.mark = V.mark(q, setmetatable({ mark = {} }, { __index = env }))
          copy.section = copy.mark.section
          key, r = copy.section, copy
        end
      end
      if not by[key] then
        by[key] = {}
        out[#out + 1] = { key = key, rows = by[key] }
      end
      by[key][#by[key] + 1] = r
    end
  end
  zc.source, zc.sourceEnv, zc.sections = secs, env, out
  return out
end

local function questTabs(zc, zone, map, env, secs, heldView)
  if not secs then return nil end
  local Q = zc.quests
  if not (Q and Q.secs == secs and Q.env == env) then
    Q = { secs = secs, env = env, take = {}, have = {}, elsewhere = {}, where = {} }
    local hubs = hubNames(zone, env)
    local named = nil
    -- View's take section as it is: it leaves out what Model.notInGameHidden hides (env.showNotInGame honoured), the
    -- one rule the map's marks (View.markers, the same build) follow; the shelf adds no filter of its own
    -- (review M3, 2026-12-15) with them View's "Might be for you" quests (a requirement Candle cannot judge): Rules'
    -- state is "unknown", so they can be taken as far as Candle knows; listed after the take section, each with
    -- View's why ("... not checked") in its tooltip. Before, they were in no list.
    local takeRows = {}
    for _, r in ipairs(sectionOf(secs, "take")) do takeRows[#takeRows + 1] = r end
    for _, r in ipairs(sectionOf(secs, "unsure")) do takeRows[#takeRows + 1] = r end
    for _, r in ipairs(takeRows) do
      local q = questRecord(r.id, env)
      local m = isTable(r.mark) and r.mark or EMPTY
      local giver = isTable(r.giver) and r.giver or nil
      local row = { id = r.id, kind = "quest", link = { kind = "quest", id = r.id },
        name = r.name, mark = MARK[m.mark] or "take", colour = m.colour, chain = chainOf(r),
        level = r.level, levelColour = m.levelColour, from = giver and giver.name or nil,
        where = (r.area and hubs[r.area]) or (giver and hubAt(giver.map, giver.x, giver.y)) or nil,
        xp = tonumber(r.xp), xpEst = r.xpEst, money = moneyOf(q),
        at = giver and giver.map == map and spot(zone, giver) or nil }
      -- an unnamed hub is "near <its main giver>"; on that giver's own row it only repeats the From column ("From:
      -- Fallen Skyborne, Where: near Fallen Skyborne", seen in the first whole picture, S11): then the giver's own
      -- place's name, else nothing
      if row.where and row.from and row.where == HubShelfData.NEAR .. row.from then
        row.where = (giver and hubAt(giver.map, giver.x, giver.y)) or nil
      end
      -- still nothing: the nearest named hub of the zone to the giver's spot (on this zone's map)
      if not row.where and giver and giver.map == map then
        named = named or namedHubs(zone, env)
        row.where = nearestNamed(named, giver.x, giver.y)
      end
      row.xpText = xpWords(row.xp, row.xpEst, q)
      levelFields(row, q)
      row.rep = HubShelfData.repOf(q, env)
      if m.unsure or r.unsure then row.unsure, row.why = true, m.why or r.why end
      dungeonFields(row, env, q)
      Q.take[#Q.take + 1] = row
    end
    local function put(rows, r, isReady)
      local q = questRecord(r.id, env)
      local m = isTable(r.mark) and r.mark or EMPTY
      local place = isTable(r.place) and r.place or nil
      local row = { id = r.id, kind = "quest", link = { kind = "quest", id = r.id },
        name = r.name, unknown = r.unknown and true or nil, mark = isReady and "turnin" or "progress",
        colour = m.colour, chain = chainOf(r), level = r.level, levelColour = m.levelColour, ready = isReady or nil,
        xp = tonumber(r.xp), xpEst = r.xpEst, money = moneyOf(q), quest = q, zoneName = r.groupName, filingZone = r.groupName,
        at = isReady and place and place.map == map and spot(zone, place) or nil }
      row.xpText = xpWords(row.xp, row.xpEst, q)
      levelFields(row, q)
      dungeonFields(row, env, q)
      if rows == Q.elsewhere and isReady and NS.HubCardsData then
        local stop, destination = NS.HubCardsData.awayHandIn(r, env, zone)
        row.needs, row.next, row.zoneName = "Ready", stop, destination or row.zoneName
      elseif isReady then
        row.needs = HubShelfData.HAND_IN
        local hub = place and hubAt(place.map, place.x, place.y)
        row.next = place and (place.name .. (hub and hub ~= place.name and (", " .. hub) or "")) or nil
      end
      rows[#rows + 1] = row
    end
    for _, key in ipairs({ "have", "elsewhere" }) do
      local open, ready = logSplit(sectionOf(secs, key == "have" and "log" or key))
      for _, r in ipairs(ready) do put(Q[key], r, true) end
      for _, r in ipairs(open) do put(Q[key], r, false) end
    end
    -- each tab's names over its own rows (MF1); the take tab drops the giver its From column shows (MF2)
    local function name(rows, withFrom)
      local ids, from = {}, {}
      for _, row in ipairs(rows) do
        if not row.unknown then
          ids[#ids + 1] = row.id
          if withFrom then from[row.id] = row.from end
        end
      end
      local names = HubShelfData.listNames(ids, env, withFrom and from or nil)
      for _, row in ipairs(rows) do
        if names[row.id] then setName(row, names[row.id]) else row.base = row.name end
      end
      distinctNames(rows, names)
    end
    name(Q.take, true)
    name(Q.have, false)
    name(Q.elsewhere, false)
    zc.quests = Q
  end
  -- what is left to do moves with the log, not with the build (View.todo is never cached): read on every model
  for _, row in ipairs(Q[heldView] or EMPTY) do
    if heldView == "elsewhere" and NS.HubCardsData then
      row.tracked = NS.HubCardsData.trackedOf(row, env)
      if not row.ready then
        local destination
        row.needs, row.next, row.objective, row.progress, destination = NS.HubCardsData.awayObjective(row, env)
        row.zoneName = destination or row.filingZone
      end
    elseif not row.ready and row.quest then
      row.needs = todoOf(row.quest, env)
      row.next = nextPlace(row.quest, env, Q.where)
    end
  end
  return Q
end

-- the marker filter: a giver's mark clicked on the map -> the set of its quest ids and the giver's name | nil
local function markerFilter(state, env)
  if not (isTable(state) and state.filter and isFn(state.filterIds)) then return nil end
  local ok, ids = pcall(state.filterIds, state, env)
  if not ok or not isTable(ids) or not state.filter then return nil end
  local name = state.filterName
  if type(name) ~= "string" or name == "" then name = isTable(state.filter) and state.filter.name or nil end
  return ids, type(name) == "string" and name or "one place"
end
local function only(rows, ids)
  if not ids then return rows end
  local out = {}
  for _, r in ipairs(rows) do if ids[r.id] then out[#out + 1] = r end end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- (M1-090, M1-091, M1-092; 2026-12-15) The quest-status lists: "Not yet", "Never", "Done". Every verdict is View's and
-- Rules' own (View.rows' "all" view: section notyet = Rules.state locked / soon with View.mark's `why`; section other =
-- done, and never / lost with Rules.stateLine's words); nothing is judged here again. Two things View leaves out of
-- every section are read here, with the same Rules.state: the other faction's quests of the zone (View counts them,
-- info.otherFaction) and another race's or class's copy of a quest of one name (Model.distinct hides it,
-- info.hiddenVariants). "Not in the game yet" stays hidden (View's rule; the scan asks Model.notInGameHidden).
-- Built a slice a step (QSLICE quests), the shown list first; counts: Not yet and Done at once (the sections' sizes),
-- Never once the scan is through.
---------------------------------------------------------------------------------------------------------------

local questView = "take"           -- the chip chosen on the "All quests" tab (kept for the session)
local theirsFolded = false         -- the other faction's quests folded away in the never list
function HubShelfData.questView() return questView end
function HubShelfData.setQuestView(key)
  local okKey = false
  for _, k in ipairs(HubShelfData.STATUS) do if k == key then okKey = true end end
  if not okKey or key == questView then return false end
  questView = key
  return true
end
function HubShelfData.theirsFolded() return theirsFolded end
function HubShelfData.setTheirsFolded(on)
  on = on == true
  if on == theirsFolded then return false end
  theirsFolded = on
  return true
end
local STATUS_KEY = { notyet = true, never = true, done = true }
HubShelfData.STATUS_KEY = STATUS_KEY

-- who gives a quest the scan found (View gave no row): the first starter of the data, its spot when on this map
local function giverOf(q, map)
  local D, M = NS.DB, NS.Model
  local s = isTable(q) and isTable(q.starts) and q.starts or nil
  if not (s and isTable(D)) then return nil end
  for _, kind in ipairs({ "npc", "object" }) do
    local ids = s[kind]
    if type(ids) == "number" then ids = { ids } end
    for _, id in ipairs(isTable(ids) and ids or EMPTY) do
      local okR, rec = pcall(D[kind], id)
      if okR and isTable(rec) then
        local p = { key = (kind == "npc" and "n:" or "o:") .. id, kind = kind, id = id, name = rec.name }
        if map and isTable(M) and isFn(M.spotOn) then
          local okS, x, y = pcall(M.spotOn, rec, map)
          if okS and x then p.x, p.y, p.map = x, y, map end
        end
        return p
      end
    end
  end
  return nil
end

local function stateOf(q, env)
  local R = NS.Rules
  if not (isTable(R) and isFn(R.state)) then return nil end
  -- Variants missing from View and the prerequisites checked below follow the same rule as questSections.
  if isTable(env.mark) and env.mark[q.id] == "done" then
    env = setmetatable({ mark = {} }, { __index = env })
  end
  local ok, st, reasons = pcall(R.state, q, env)
  if not ok then return nil end
  return st, reasons
end
local function neverWords(q, env, st, reasons)
  local R = NS.Rules
  if isTable(R) and isFn(R.stateLine) then
    local ok, t = pcall(R.stateLine, q, env, st, reasons)
    if ok and type(t) == "string" and t ~= "" then return t end
  end
  return "Not for you"
end

-- (review H2, 2026-12-15) A quest whose earlier quest can never be done by this character can never open: it is
-- Never, not Not yet. HubShelfData.doomOf(q, env [, memo]) -> { id = the earlier quest, words = why } | nil.
-- The chain is followed (preAll when no "one of" list decides, preAny, startingWith: every alternative), with a visited
-- set and a depth bound; an earlier quest is closed when it is the other faction's, when Rules.state calls it never
-- or lost, or when its own chain is closed. A quest done (or in the log) is never closed. Data the record lacks: not
-- closed (said elsewhere as missing).
HubShelfData.DOOM_THEIRS = "Needs %s, which is the other faction's"
HubShelfData.DOOM_NOT = "Needs %s (%s)"
HubShelfData.DOOM_CHAIN = "Needs %s, which can never open for you"
HubShelfData.DOOM_DEPTH = 12
local function list0(v) return isTable(v) and v or EMPTY end
local function questNameOf(id, env)
  local M = NS.Model
  if isTable(M) and isFn(M.taggedName) then
    local ok, n = pcall(M.taggedName, id, env)
    if ok and type(n) == "string" then return n end
  end
  return "quest " .. tostring(id)
end
local doomOf
local function closedOf(id, env, memo, seen, depth)
  if memo[id] ~= nil then return memo[id] or nil end
  if seen[id] or depth > HubShelfData.DOOM_DEPTH then return nil end
  if (isTable(env.done) and env.done[id]) or (isTable(env.log) and env.log[id]) then memo[id] = false return nil end
  local D = NS.DB
  local side = env.side
  local mine = nil
  if isTable(D) and isFn(D.quest) and (side == "A" or side == "H") then
    local ok, q = pcall(D.quest, id, side)
    mine = ok and isTable(q) and q or nil
  end
  local q = mine or questRecord(id, env)
  if not q then return nil end                                   -- not in the data: not judged here
  local out = nil
  if (q.side == "A" or q.side == "H") and (side == "A" or side == "H") and q.side ~= side then
    out = { id = id, words = format(HubShelfData.DOOM_THEIRS, questNameOf(id, env)) }
  else
    local st, reasons = stateOf(q, env)
    if st == "never" or st == "lost" then
      out = { id = id, words = format(HubShelfData.DOOM_NOT, questNameOf(id, env), neverWords(q, env, st, reasons)) }
    elseif st ~= "done" and st ~= "active" and st ~= "ready" then
      seen[id] = true
      local inner = doomOf(q, env, memo, seen, depth + 1)
      seen[id] = nil
      if inner then out = { id = id, words = format(HubShelfData.DOOM_CHAIN, questNameOf(id, env)) } end
    end
  end
  memo[id] = out or false
  return out
end
doomOf = function(q, env, memo, seen, depth)
  if not isTable(q) then return nil end
  env = isTable(env) and env or {}
  memo, seen, depth = memo or {}, seen or {}, depth or 0
  if type(q.id) == "number" then seen[q.id] = true end
  local function every(ids)
    local first = nil
    for _, raw in ipairs(ids) do
      local id = math.abs(tonumber(raw) or 0)
      local c = closedOf(id, env, memo, seen, depth)
      if not c then return nil end
      first = first or c
    end
    return first
  end
  -- the locks Rules says fail now (its own judgement of each: an alternative done through an exclusive passes there)
  local out = nil
  local _, reasons = stateOf(q, env)
  for _, f in ipairs(isTable(reasons) and list0(reasons.fails) or EMPTY) do
    if f.kind == "preAll" and type(f.quest) == "number" then out = closedOf(f.quest, env, memo, seen, depth)
    elseif f.kind == "preAny" or f.kind == "startingWith" then
      local ids = list0(f.quests)
      if #ids == 0 and type(f.quest) == "number" then ids = { f.quest } end
      out = every(ids)
    end
    if out then break end
  end
  if type(q.id) == "number" then seen[q.id] = nil end
  return out
end
HubShelfData.doomOf = function(q, env, memo) return doomOf(q, env, memo) end

-- (review M1) a quest's locks: the level one and the first other one (Rules' fails, not View's words), and the quest
-- that other one names (for "After:"). -> levelFail | nil, otherFail | nil, afterId | nil
local function locksOf(q, env)
  local _, reasons = stateOf(q, env)
  local level, other
  for _, f in ipairs(isTable(reasons) and list0(reasons.fails) or EMPTY) do
    if f.kind == "level" then level = level or f elseif not other then other = f end
  end
  local after = nil
  if other then
    if other.kind == "preAny" or other.kind == "startingWith" then
      for _, id in ipairs(list0(other.quests)) do
        if not (isTable(env.done) and env.done[id]) then after = id break end
      end
    end
    after = after or (type(other.quest) == "number" and other.quest) or nil
  end
  return level, other, after
end
-- the other lock in words, lower case after the level ("Level 45, after: X")
local function otherWords(f, after, env)
  local k = f.kind
  if after and (k == "preAll" or k == "preAny") then return "after: " .. questNameOf(after, env) end
  if after and k == "startingWith" then return "after taking: " .. questNameOf(after, env) end
  if after and k == "parent" then return "take first: " .. questNameOf(after, env) end
  local t = f.text
  if type(t) == "string" and t ~= "" then return t:sub(1, 1):lower() .. t:sub(2) end
  return nil
end
HubShelfData.LEVEL_AND = "Level %s, %s"

-- the zone's quests in both factions' views (DB.zone without a side), as a list and a set
local function zoneIds(zone)
  local D = NS.DB
  local ids, set = {}, {}
  if not (isTable(D) and isFn(D.zone)) then return ids, set end
  local ok, z = pcall(D.zone, zone)
  if not (ok and isTable(z)) then return ids, set end
  for _, l in ipairs({ z.quests, z.startsHere }) do
    for _, id in ipairs(isTable(l) and l or EMPTY) do
      if type(id) == "number" and not set[id] then set[id] = true ids[#ids + 1] = id end
    end
  end
  return ids, set
end

-- the work of one zone's status lists, made again when View's build changed (the env moved: a quest handed in, a level)
local function statusWork(zc, zone, map, env, secs)
  if not secs then return nil end
  local sw = zc.status
  if sw and sw.secs == secs and sw.env == env then return sw end
  local ids, set = zoneIds(zone)
  sw = { secs = secs, env = env, zone = zone, map = map, lists = {}, scanPos = 1, scanned = false, never = {} }
  local seen = {}
  local srcs = { notyet = {}, never = {}, done = {} }
  local forMe = 0                     -- the zone's quests open to this character at some point (Done's "of M")
  local memo = {}
  for _, s in ipairs(secs) do
    for _, r in ipairs(s.rows or EMPTY) do
      if type(r.id) == "number" then seen[r.id] = true end
      local mk = isTable(r.mark) and r.mark.mark or nil
      local inZone = type(r.id) == "number" and set[r.id]
      local doomed = nil
      if s.key == "notyet" then
        -- (review H2) an earlier quest closed for good: Never, with why
        local q = type(r.id) == "number" and questRecord(r.id, env) or nil
        doomed = q and doomOf(q, env, memo) or nil
        if doomed then
          srcs.never[#srcs.never + 1] = { id = r.id, q = q, st = "lost", doomWhy = doomed.words, giver = r.giver,
            area = r.area }
        else
          srcs.notyet[#srcs.notyet + 1] = r
        end
      elseif s.key == "other" and mk == "done" then srcs.done[#srcs.done + 1] = r
      elseif s.key == "other" and mk == "never" then srcs.never[#srcs.never + 1] = r end
      if inZone and not doomed and not (s.key == "other" and mk == "never") and s.key ~= "elsewhere" then forMe = forMe + 1 end
    end
  end
  -- the scan: the zone's quests no section holds (the other faction's, another race's or class's copy), less the ones
  -- "not in the game yet"
  local M = NS.Model
  local cand = {}
  for _, id in ipairs(ids) do
    if not seen[id] then
      local hiddenNG = false
      if isTable(M) and isFn(M.notInGameHidden) then
        local okH, h = pcall(M.notInGameHidden, id, env)
        hiddenNG = okH and h == true
      end
      if not hiddenNG then
        -- (review L1) the game says it is done (the data may give it to another race, class or the other faction):
        -- Done, as View keeps done variants; the game beats the data
        if isTable(env.done) and env.done[id] == true then
          srcs.done[#srcs.done + 1] = { id = id, q = questRecord(id, env) }
          forMe = forMe + 1
        else
          cand[#cand + 1] = id
        end
      end
    end
  end
  sw.forMe = forMe
  sw.cand = cand
  for key, src in pairs(srcs) do sw.lists[key] = { key = key, src = src, pos = 1, rows = {}, ready = false } end
  sw.lists.never.viewN = #srcs.never
  zc.status = sw
  return sw
end

-- Classify against the full zone before narrowing to the giver. Share the cached split
-- between the shelf, the hover and the click, even when a mark represents part of a group.
local function offerLists(Q, env)
  if not Q then return EMPTY, EMPTY end
  local G = NS.HubGroups
  if not (G and G.splitOffers and HubShelfData.STATUS_AS == "chips") then return Q.take, EMPTY end
  if not Q.special then Q.ordinary, Q.special = G.splitOffers(Q.take, env) end
  return Q.ordinary, Q.special
end

-- A hover and a press use the same lists as the chips, including a lock whose prerequisite
-- can never be met. Reading the cached sources leaves the selected tab and the scan alone.
function HubShelfData.giverView(zone, env, mark, ids)
  if not zone or not ids then return end
  local zc, z = keep(zone), zoneOf(zone)
  local map = z and z.map or tonumber(zone:match("^m(%d+)$"))
  local secs = questSections(zc, zone, env)
  local Q = questTabs(zc, zone, map, env, secs)
  local sw = statusWork(zc, zone, map, env, secs)
  if not Q or not sw then return end
  local take, special = offerLists(Q, env)
  local sources = { take = take, special = special, have = Q.have, elsewhere = Q.elsewhere,
    notyet = sw.lists.notyet.src, never = sw.lists.never.src, done = sw.lists.done.src }
  local function has(key)
    for _, row in ipairs(sources[key]) do if ids[row.id] then return true end end
  end
  local prefer = ({ lock = "notyet", turnin = "have", progress = "have", done = "done", never = "never" })[mark] or "take"
  if has(prefer) then return prefer end
  for _, key in ipairs({ "take", "special", "have", "notyet", "never", "done", "elsewhere" }) do
    if has(key) then return key end
  end
end

-- one row of a status list from View's row r (or the scan's { q, st, reasons })
local function statusRow(kind, r, env, zone, map, hubs)
  local q = r.q or questRecord(r.id, env)
  local m = isTable(r.mark) and r.mark or nil
  local giver = isTable(r.giver) and r.giver or (q and giverOf(q, map)) or nil
  local diff = m and m.diff or nil
  local level, levelColour = r.level, m and m.levelColour
  if not diff and q then
    local R = NS.Rules
    if isTable(R) and isFn(R.colour) then
      local okC, c, _, lv, key = pcall(R.colour, q, env, "open")
      if okC then diff, level, levelColour = c, lv, key end
    end
  end
  local row = { id = r.id, kind = "quest", link = { kind = "quest", id = r.id },
    name = (q and q.name) or r.name or ("Quest " .. tostring(r.id)), chain = chainOf(r),
    level = level or (q and q.level), levelColour = levelColour,
    from = giver and giver.name or nil, quest = q, status = kind,
    where = (r.area and hubs[r.area]) or (giver and hubAt(giver.map, giver.x, giver.y)) or nil,
    at = giver and giver.map == map and spot(zone, giver) or nil }
  -- the name (and the levels after it): Not yet in the difficulty colour, as the take list's; Done and Never in the
  -- game's colour of a quest that is done or not for you (Skin's "done" / "never"), a repeatable Done blue
  if kind == "notyet" then
    row.mark, row.colour = "lock", diff
    row.why = m and m.why or nil
    row.need = m and m.need or nil
    -- (review M1) the level AND the other lock, the level first ("Level 45, after: X"); the quest "After" names kept
    -- for the name's tag (review M2, statusNext)
    if q then
      local lvF, other, after = locksOf(q, env)
      row.afterId = after
      row.lockOther = other ~= nil or nil
      if lvF and other then
        local ow = otherWords(other, after, env)
        if ow then row.why = format(HubShelfData.LEVEL_AND, tostring(lvF.need), ow) end
      end
    end
  elseif kind == "done" then
    local L = NS.Labels
    local rep = q and isTable(L) and isFn(L.isRepeatable) and L.isRepeatable(q) or false
    row.mark, row.colour = "done", rep and "blue" or "done"
    row.repeatable = rep or nil
    row.why = rep and HubShelfData.REPEATABLE or nil
  else
    row.mark, row.colour = "never", "never"
    local st, reasons = r.st, r.reasons
    if not st and q then st, reasons = stateOf(q, env) end
    row.why = r.doomWhy or (q and neverWords(q, env, st, reasons)) or nil
    local side = env.side
    row.theirs = (q and (q.side == "A" or q.side == "H") and (side == "A" or side == "H") and q.side ~= side) or nil
  end
  if row.where and row.from and row.where == HubShelfData.NEAR .. row.from then
    row.where = (giver and hubAt(giver.map, giver.x, giver.y)) or nil
  end
  -- still nothing: the nearest named hub to the giver's spot, as the take list says it
  if not row.where and giver and giver.map == map then
    hubs["\0named"] = hubs["\0named"] or namedHubs(zone, env)
    row.where = nearestNamed(hubs["\0named"], giver.x, giver.y)
  end
  levelFields(row, q)
  dungeonFields(row, env, q)
  return row
end

-- how soon a quest not yet open opens: the level it opens at (its lowest level, the character's own when that is past),
-- the ones that wait for a level alone before the ones that wait for something else at that level, then the level
local function soonKey(row, env)
  local me = tonumber(env.level) or 0
  local open = math.max(tonumber(row.minLevel) or 0, me)
  local levelOnly = row.lockOther and 1 or 0      -- (review M1) Rules' fails, not the words
  return open, levelOnly, tonumber(row.level) or 999
end
local function sortStatus(kind, rows, env)
  if kind == "notyet" then
    table.sort(rows, function(a, b)
      local oa, la, va = soonKey(a, env)
      local ob, lb, vb = soonKey(b, env)
      if oa ~= ob then return oa < ob end
      if la ~= lb then return la < lb end
      if va ~= vb then return va < vb end
      return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
    end)
  else
    -- never: this faction's first, the other faction's last; done and never by level, then name
    table.sort(rows, function(a, b)
      local ta, tb = a.theirs and 1 or 0, b.theirs and 1 or 0
      if ta ~= tb then return ta < tb end
      local va, vb = tonumber(a.level) or 999, tonumber(b.level) or 999
      if va < 0 then va = tonumber(env.level) or 0 end
      if vb < 0 then vb = tonumber(env.level) or 0 end
      if va ~= vb then return va < vb end
      local na, nb = tostring(a.base or a.name), tostring(b.base or b.name)
      if na ~= nb then return na < nb end
      return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
    end)
  end
end

-- the next slice of a status list's work, or nil when it is ready. -> key, fn
local function statusNext(zc, sw, kind, env)
  local zone, map = sw.zone, sw.map
  if kind == "never" and not sw.scanned then
    return "scan", function()
      local stop = min(#sw.cand, sw.scanPos + HubShelfData.QSLICE - 1)
      for i = sw.scanPos, stop do
        local id = sw.cand[i]
        local q = questRecord(id, env)
        if q then
          local st, reasons = stateOf(q, env)
          if st == "never" or st == "lost" then
            local src = sw.lists.never.src
            src[#src + 1] = { id = id, q = q, st = st, reasons = reasons }
          end
        end
      end
      sw.scanPos = stop + 1
      if sw.scanPos > #sw.cand then sw.scanned = true end
      return true
    end
  end
  local L = sw.lists[kind]
  if not L or L.ready then return nil end
  if L.pos <= #L.src then
    return kind, function()
      sw.hubs = sw.hubs or hubNames(zone, env)
      local stop = min(#L.src, L.pos + HubShelfData.QSLICE - 1)
      for i = L.pos, stop do L.rows[#L.rows + 1] = statusRow(kind, L.src[i], env, zone, map, sw.hubs) end
      L.pos = stop + 1
      return true
    end
  end
  -- the last slice: the names told apart in this list (Model.distinct over its own quests; From drops the giver part),
  -- then the order
  return kind, function()
    local ids, from = {}, {}
    for _, row in ipairs(L.rows) do ids[#ids + 1] = row.id from[row.id] = row.from end
    local names = HubShelfData.listNames(ids, env, from)
    for _, row in ipairs(L.rows) do if names[row.id] then setName(row, names[row.id]) else row.base = row.name end end
    distinctNames(L.rows, names)
    -- (review M2) a row whose why names a quest of its own base name ("After: Raising Spirits (part 2 of 3)") is
    -- tagged as that why tags (Model.taggedName, the whole data's part numbers): the two read as one chain
    local M = NS.Model
    for _, row in ipairs(L.rows) do
      if row.afterId and isTable(M) and isFn(M.taggedName) then
        local okA, _, afterBase = pcall(M.taggedName, row.afterId, env)
        if okA and afterBase == row.base then
          local okT, full, base, t = pcall(M.taggedName, row.id, env)
          if okT and type(t) == "string" and t ~= "" then
            setName(row, { name = full, base = base, tag = t, tagFull = t })
            row.tagWide = true
          end
        end
      end
    end
    sortStatus(kind, L.rows, env)
    L.theirs = 0
    for _, row in ipairs(L.rows) do if row.theirs then L.theirs = L.theirs + 1 end end
    L.ready = true
    return false
  end
end
-- (tests) the status work kept for a zone: { lists = { notyet, never, done = { src, rows, pos, ready } }, cand, scanPos,
-- scanned, forMe } | nil
function HubShelfData._status(zone) local zc = zones[zone] return zc and zc.status or nil end

---------------------------------------------------------------------------------------------------------------
-- Monsters and NPCs: the zone page's scan, read a slice a step, then copied a slice a step
---------------------------------------------------------------------------------------------------------------

-- a row of ours over the scan's row (the scan's rows are the page's own: never written to)
local function creatureRow(r, zone, map)
  local row = {}
  for k, v in pairs(r) do row[k] = v end
  row.kind, row.link = "creature", { kind = "creature", id = r.id }
  local pts = r.pts
  if isTable(pts) and #pts >= 2 then
    local p = {}
    for i = 1, #pts - 1, 2 do p[#p + 1] = { pts[i], pts[i + 1] } end
    row.at = { zone = zone, points = p }
  end
  return row
end

-- Resolve one ID without changing the current tab, waiting on its scan or applying its text filter.
function HubShelfData.creatureAt(id, zone)
  local PD = NS.WikiPlaceData
  if not (isTable(PD) and isFn(PD.creatureAt) and type(zone) == "string") or placeHidden(zone) then return nil end
  local map = tonumber(zone:match("^m(%d+)$"))
  local r = map and PD.creatureAt(tonumber(id), map)
  if r and type(r.name) == "string" then return creatureRow(r, zone, map) end
end

local function nameKey(r) return tostring(r.name or "") end
local function byName(a, b)
  local na, nb = nameKey(a), nameKey(b)
  if na ~= nb then return na < nb end
  return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
end
-- a level the data does not give sorts last
local function byLevelName(a, b)
  local la, lb = tonumber(a.minLevel) or math.huge, tonumber(b.minLevel) or math.huge
  if la ~= lb then return la < lb end
  return byName(a, b)
end
HubShelfData.byLevelName, HubShelfData.byName = byLevelName, byName

-- Monsters and NPCs for the player's side (owner, 2026-12-14, Undercity: "Monsters 116", nearly all the city's own
-- people; review-monsters.md: "a wrong name is worse than a missing one"; WikiPlaceData.standing is the rule):
--   mob   what this side can attack here (hostile by the data, attackable by this side's own sighting, or "~" by a
--         kill list or kill XP on a creature with no side), by level then name. The other side's people are NOT
--         listed (coordinator's ruling 6): counted in the NPCs note, "+N Alliance people, attackable"
--   npc   friendly to this side or both and doing something for a player (a service flag, a battlemaster, or what
--         the data says it sells, teaches or gives); with them the ones the data gives no side that do something
--         (row.sideUnknown = true: their Friendly to reads "no data yet")
--   left out, counted in the note: friendly ones with no role (guards, townsfolk), critters, pets, totems, mounts on
--         show, and the ones with no side, no role and no kill evidence ("with no data yet")
-- side nil (not known yet): a creature of either side counts as friendly, none as "theirs"
HubShelfData.FOLK_NOTE = "+%s guards, townsfolk, critters and others not listed"
HubShelfData.UNKNOWN_NOTE = "+%s with no data yet, not listed"
HubShelfData.THEIRS_NOTE = "+%s %s people, attackable, not listed"
HubShelfData.SIDE_NAME = { A = "Alliance", H = "Horde" }
local function creatureSplit(cw, side)
  if side ~= "A" and side ~= "H" then side = nil end
  local key = side or "?"
  cw.sides = cw.sides or {}
  local hit = cw.sides[key]
  if hit then return hit end
  local PD = NS.WikiPlaceData
  local sp = (isTable(PD) and isFn(PD.split)) and PD.split(cw.all, side) or nil
  local out = { mob = {}, npc = {}, folk = 0, unknown = 0, theirs = 0 }
  if sp then
    -- copies: a row's marks depend on the side (the same scan row is a monster to one side, an NPC to the other)
    local function copy(r, extra)
      local c = {}
      for k, v in pairs(r) do c[k] = v end
      for k, v in pairs(extra or EMPTY) do c[k] = v end
      return c
    end
    for _, r in ipairs(sp.foe) do
      local _, guess = PD.standing(r, side)
      out.mob[#out.mob + 1] = guess and copy(r, { guess = true }) or r
    end
    table.sort(out.mob, byLevelName)
    local theirs = {}
    for _, r in ipairs(sp.theirs) do theirs[#theirs + 1] = copy(r, { theirs = true }) end
    table.sort(theirs, byName)
    out.theirsRows = theirs
    for _, r in ipairs(sp.friend) do
      local _, guess = PD.standing(r, side)
      local s = isFn(PD.sideOfRow) and PD.sideOfRow(r) or nil
      out.npc[#out.npc + 1] = (s == nil) and copy(r, { sideUnknown = true }) or (guess and copy(r, { guess = true }) or r)
    end
    table.sort(out.npc, byName)
    out.folk, out.unknown, out.theirs = #sp.folk, #sp.unknown, #theirs
  end
  cw.sides[key] = out
  return out
end
HubShelfData.creatureSplit = creatureSplit

local function creatureWork(zc, zone, map)
  local cw = zc.creatures
  if cw then return cw end
  local PD = NS.WikiPlaceData
  cw = { ready = false, all = {}, mob = {}, npc = {}, pos = 1 }
  zc.creatures = cw
  if not (isTable(PD) and isFn(PD.scan)) or not map then
    cw.ready = true
    return cw
  end
  function cw.step()
    if cw.ready then return false end
    local scan = cw.scan
    if not scan or scan.cancelled then
      -- the page's own scan of this map (kept by WikiPlaceData; a scan the page cancelled is asked for again)
      scan = PD.scan(map)
      cw.scan, cw.pos, cw.all, cw.mob, cw.npc, cw.sides = scan, 1, {}, {}, {}, nil
      if not scan then cw.ready = true return false end
      if not scan.ready then return true end        -- asking is the step: nothing read yet
    end
    if not scan.ready then
      scan.step()
      return true
    end
    local rows = scan.rows or EMPTY
    local stop = min(#rows, cw.pos + HubShelfData.SLICE - 1)
    for i = cw.pos, stop do
      local r = rows[i]
      local row = creatureRow(r, zone, map)
      if r.role then
        -- where an NPC stands: the quest hub at its first spawn (DB.hubName, the same words as the take tab's Where)
        local p = row.at and row.at.points[1]
        row.where = p and hubAt(map, p[1], p[2]) or nil
      end
      cw.all[#cw.all + 1] = row
    end
    cw.pos = stop + 1
    if cw.pos > #rows then
      -- the split for the player's side is made by the model (HubShelfData.creatureSplit: one per side, kept)
      cw.ready, cw.scan = true, nil
      return false
    end
    return true
  end
  return cw
end

---------------------------------------------------------------------------------------------------------------
-- Gathering and Places (the page's own lists; small, worked out when the tab is shown)
---------------------------------------------------------------------------------------------------------------

local GATHER = { Herbs = { "Herb", 182, "Herbalism" }, Ore = { "Ore", 186, "Mining" }, Fishing = { "Fishing", 356, "Fishing" } }
local function gatherRows(zone, map)
  local WPl = NS.WikiPlace
  if not (isTable(WPl) and isFn(WPl.gatherGroups) and map) then return nil end
  local ok, G = pcall(WPl.gatherGroups, map)
  if not ok then return nil end
  if G == nil then return nil end                       -- no Compendium part: the page says "no data yet" too
  local PF = NS.WikiProfData
  local rows = {}
  for _, g in ipairs(G) do
    local kind = GATHER[g.title] or { g.title, nil, nil }
    local pts = {}
    if kind[2] and kind[2] ~= 356 and isTable(PF) and isFn(PF.nodePoints) then
      local okP, nodes = pcall(PF.nodePoints, kind[2], map)
      for _, n in ipairs(okP and isTable(nodes) and nodes or EMPTY) do pts[n.object] = n end
    end
    for _, r in ipairs(g.rows or EMPTY) do
      local n = r.object and pts[r.object] or nil
      local skill = tonumber(r.skill)
      local row = { id = r.object or ("fish:" .. tostring(map)), kind = "node", name = r.name or "a node no table names",
        type = kind[1], object = r.object, gives = r.gives, spawns = r.spawns, skill = skill,
        needs = skill and (kind[3] .. " " .. skill) or nil,
        where = tonumber(r.spawns) and (num(r.spawns) .. (r.spawns == 1 and " spot" or " spots") .. " in this zone") or nil }
      if kind[2] then
        row.link = { kind = "profession", id = kind[2] }
        if not r.fish then row.link.variant = "nodes@" .. tostring(map) end
      end
      -- the page's one fishing line ("anywhere in the zone"): what it gives is its name here
      if r.fish then row.name, row.where = r.gives ~= "" and r.gives or "Fish", "anywhere in the zone's water" end
      if n and isTable(n.points) and #n.points > 0 then row.at = { zone = zone, points = n.points } end
      rows[#rows + 1] = row
    end
  end
  return rows
end

local DOOR_WORD = { dungeon = "Dungeon", raid = "Raid", battleground = "Battleground" }
local function sideName(s)
  local WPl = NS.WikiPlace
  return isTable(WPl) and isFn(WPl.sideName) and WPl.sideName(s) or nil
end
local function placeRows(zone, map)
  local WPl, PD = NS.WikiPlace, NS.WikiPlaceData
  if not (isTable(WPl) and isFn(WPl.partsRows) and isTable(PD)) then return {} end
  local id = isFn(PD.idOf) and PD.idOf(zone) or zone
  local ok, parts = pcall(WPl.partsRows, map, id, zone)
  local rows = {}
  for _, r in ipairs(ok and isTable(parts) and parts or EMPTY) do
    local t = r.town and "Town" or "Place"
    local sn = sideName(r.side)
    local what = {}
    if r.level then what[#what + 1] = "area level " .. r.level end
    if r.has then what[#what + 1] = r.has end
    rows[#rows + 1] = { id = r.area or r.name, kind = "place", name = r.name, type = t .. (sn and (", " .. sn) or ""),
      what = #what > 0 and concat(what, ", ") or nil, level = r.level, side = r.side,
      link = { kind = "place", id = r.zoneId or id, variant = r.name },
      at = (r.x and r.y) and { zone = zone, points = { { r.x, r.y } } } or nil }
  end
  local LI = isFn(PD.levelIndex) and PD.levelIndex() or nil
  local doorRows = {}
  for _, d in ipairs(map and isFn(PD.doors) and PD.doors(map) or EMPTY) do
    -- a dungeon's range only when the level index is whole already (the shelf never starts that pass)
    local L = (LI and LI.ready and isFn(PD.levels)) and PD.levels(d.key) or nil
    local lv = (L and not L.none and L.lo) and ((L.lo == L.hi) and tostring(L.lo) or (L.lo .. " to " .. L.hi)) or nil
    local row = { id = d.key, kind = "place", name = d.name,
      type = (DOOR_WORD[d.kind] or "Dungeon") .. (lv and (", levels " .. lv) or ""),
      what = (d.x and d.y) and format("door at %.0f, %.0f", d.x, d.y) or "door on this map", door = d.kind,
      link = (d.kind == "dungeon" or d.kind == "raid") and { kind = "dungeon", id = d.key } or nil,
      at = (d.x and d.y) and { zone = zone, points = { { d.x, d.y } } } or nil }
    doorRows[#doorRows + 1] = row
  end
  -- an area or town of a door's name ("Onyxia's Lair" in Dustwallow Marsh, "Maraudon" in Desolace) is that door:
  -- one row, the door's, with what the area row knew added (review S03, SF6)
  -- and two areas of one name (two "Darkwhisper Gorge" areas in Winterspring) are one row: the first, given the
  -- other's place on the map when it has none
  local byDoor, byName = {}, {}
  for _, d in ipairs(doorRows) do byDoor[d.name] = byDoor[d.name] or d end
  local out = {}
  for _, r in ipairs(rows) do
    local d = byDoor[r.name]
    local first = byName[r.name]
    if first then
      if not first.at and r.at then first.at = r.at end
      if not first.what and r.what then first.what = r.what end
    elseif d then
      local area = r.what
      if area and not d.mergedArea then d.what, d.mergedArea = d.what .. "; " .. area, true end
      if not d.at and r.at then d.at = r.at end
    else
      byName[r.name] = r
      out[#out + 1] = r
    end
  end
  for _, d in ipairs(doorRows) do d.mergedArea = nil out[#out + 1] = d end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Items and Professions: the zone job (S08)
---------------------------------------------------------------------------------------------------------------

-- the zone's job: HubZoneJob keeps it (a second start for the same zone answers the kept job, finished or not)
local function zoneJob(zc, map)
  local J = NS.HubZoneJob
  if not (isTable(J) and isFn(J.start)) or J.STUB or not map then return nil end
  local ok, j = pcall(J.start, map)
  if not ok or not isTable(j) then return nil end
  zc.job = j
  return j
end
-- the job's prof rows for this character (tone from env.skill; owned only from env.recipeKnown): once per job and env
local function applied(zc, job, env)
  local J = NS.HubZoneJob
  if not (job.ready and isTable(J) and isFn(J.apply)) then return end
  local ver = 0
  if isFn(NS.envVersion) then local okV, v = pcall(NS.envVersion) if okV and v ~= nil then ver = v end end
  local a = zc.applied
  if a and a.job == job and a.env == env and a.ver == ver then return end
  if pcall(J.apply, job, env) then zc.applied = { job = job, env = env, ver = ver } end
end

---------------------------------------------------------------------------------------------------------------
-- Bosses (S26): a dungeon's or a raid's boss list under the map, where the box over the map was (the owner, seen
-- 2026-12-12: the list "sits on top of the map and looks odd")
---------------------------------------------------------------------------------------------------------------

-- the dungeon page's reader of open dungeons and raids (WikiDungeon.instances: closed raids and unconfirmed instances
-- are not in it) -> the page's record | nil
local function openInstance(zone)
  local WDg = NS.WikiDungeon
  if not (isTable(WDg) and isFn(WDg.instances)) then return nil end
  local ok, I = pcall(WDg.instances)
  return ok and isTable(I) and isTable(I.byKey) and I.byKey[zone] or nil
end

-- One wording for boss locations on the dungeon page and the shelf.
local function bossWhere(r, os)
  local WDg = NS.WikiDungeon
  if isTable(WDg) and isFn(WDg.placeText) then
    local ok, t = pcall(WDg.placeText, r, os)
    if ok then return t end
  end
  return r.note
end

-- a quest the dungeon page would list (WikiDungeon.questIds' rule: not "not in the game yet", not left out)
local function questShown(id)
  local D, W = NS.DB, NS.Wiki
  if isTable(D) and isFn(D.notInGame) then
    local ok, ng = pcall(D.notInGame, id)
    if ok and ng then return false end
  end
  if isTable(W) and isFn(W.hidden) then
    local ok, h = pcall(W.hidden, "quest", id)
    if ok and h == true then return false end
  end
  return true
end

-- each boss's quests, from the Maps part's own ties: an original dungeon's quest places name the boss's creature (as
-- giver, hand-in or objective: DB.dungeonQuests), a dungeon new in Forever ties a quest to the boss's encounter
-- (DB.dungeonQuestBosses). -> { [row] = { quest ids, ascending } }
local function bossQuests(zone, rows, npcs)
  local out = {}
  local D = NS.DB
  if not isTable(D) then return out end
  local byNpc, byEnc = {}, {}
  for _, r in ipairs(rows) do
    out[r] = {}
    local npc = npcs[r.name]
    if npc then byNpc[npc] = byNpc[npc] or {} byNpc[npc][#byNpc[npc] + 1] = r end
    for _, e in ipairs(isTable(r.ids) and r.ids or { r.id }) do byEnc[e] = r end
  end
  local seen = {}
  local function add(r, qid)
    if not (r and tonumber(qid)) then return end
    seen[r] = seen[r] or {}
    if seen[r][qid] or not questShown(qid) then return end
    seen[r][qid] = true
    out[r][#out[r] + 1] = qid
  end
  if isFn(D.dungeonQuests) then
    local ok, rec = pcall(D.dungeonQuests, zone)
    for qid, list in pairs(ok and isTable(rec) and isTable(rec.quests) and rec.quests or EMPTY) do
      for _, e in ipairs(isTable(list) and list or EMPTY) do
        local t = isTable(e) and e.thing or nil
        if isTable(t) and t.kind == "npc" and byNpc[t.id] then
          for _, r in ipairs(byNpc[t.id]) do add(r, qid) end
        end
      end
    end
  end
  if isFn(D.dungeonQuestBosses) then
    local ok, ties = pcall(D.dungeonQuestBosses, zone)
    for qid, encs in pairs(ok and isTable(ties) and ties or EMPTY) do
      for _, e in ipairs(isTable(encs) and encs or EMPTY) do add(byEnc[e], qid) end
    end
  end
  for _, list in pairs(out) do table.sort(list) end
  return out
end

-- The Bosses tab's rows of a zone -> rows | nil (no tab: not an open dungeon or raid, or no boss list in the data).
-- One row a boss, in the dungeon page's order and numbering (row.order = the number of its square on the page's map
-- and of its mark on ours: Dungeon.bossNumbers reads the same list). A boss whose creature the page's resolver finds
-- is kind "creature" (a click shows it at the side, as a monster row: S25), else kind "boss", noCreature = true, with
-- the boss page's link { kind = "dungeon", id = zone, variant = "boss:<encounter>" } (a click opens that page) and
-- BOSS_PAGE after its Place.
-- Fields: id ("boss:<encounter>", unique in the list), key (the same), kind, link, name (the game's own, bare), order,
-- encounter, ids, npc, where, quests (the cell's words), questIds, list (Dungeon.bossList's row: its floors, for the
-- floor a click turns the map to), colour ("grey" for a boss with no mark on these pictures, as the box greys it).
local function bossRows(zone, env)
  local rec = openInstance(zone)
  local WDg = NS.WikiDungeon
  if not (rec and isTable(WDg) and isFn(WDg.bossRows)) then return nil end
  local ok, list = pcall(WDg.bossRows, zone)
  if not (ok and isTable(list) and #list > 0) then return nil end
  local npcs = {}
  local WM = NS.WikiMap
  if isTable(WM) and isFn(WM.bossCreatures) then
    local okN, n = pcall(WM.bossCreatures, zone, list)
    if okN and isTable(n) then npcs = n end
  end
  local os = nil
  if isFn(WDg.otherSet) then
    local okO, o = pcall(WDg.otherSet, zone)
    os = okO and isTable(o) and o or nil
  end
  local quests = bossQuests(zone, list, npcs)
  -- every quest of the tab named against the others of the tab (the CLAUDE.md rule: Model.distinct for a list)
  local ids, inList = {}, {}
  for _, r in ipairs(list) do
    for _, q in ipairs(quests[r]) do if not inList[q] then inList[q] = true ids[#ids + 1] = q end end
  end
  local names = HubShelfData.listNames(ids, env)
  local rows = {}
  for _, r in ipairs(list) do
    if type(r.name) == "string" and r.name ~= "" then
      local enc = tonumber(r.id)
      local npc = tonumber(npcs[r.name])
      local qs = quests[r]
      local words
      if #qs == 0 then words = ""
      elseif #qs <= HubShelfData.BOSS_NAMES then
        local nm = {}
        for i, q in ipairs(qs) do nm[i] = names[q] and names[q].name or ("Quest " .. tostring(q)) end
        words = concat(nm, "; ")
      else
        words = format(HubShelfData.QUESTS, #qs)
      end
      local key = "boss:" .. tostring(r.id)
      rows[#rows + 1] = { id = key, key = key, kind = npc and "creature" or "boss", name = r.name, zone = zone,
        order = tonumber(r.order) or (#rows + 1), encounter = enc, ids = r.ids, npc = npc,
        link = npc and { kind = "creature", id = npc } or { kind = "dungeon", id = zone, variant = "boss:" .. tostring(r.id) },
        noCreature = not npc or nil,
        where = bossWhere(r, os) or HubShelfData.NO_DATA, quests = words, questIds = qs, list = r,
        colour = r.dim and "grey" or nil }
    end
  end
  return #rows > 0 and rows or nil
end
HubShelfData.bossRows = bossRows

-- Which tab a dungeon shows (S26): entering a dungeon or raid with a boss list shows its Bosses tab, whatever tab the
-- hub had (the box over the map showed the bosses at once; the quest tabs are mostly empty inside). The hub's own tab
-- (Hub.tab) is not changed: once the player presses a tab in the dungeon (HubShelfData.chose, or the hub's tab
-- changed since entering) that tab shows. Leaving, the tab the player had outdoors shows again: a "boss" the hub
-- still holds falls back to it. A model asked for a tab other than the hub's own (a test, another reader) is given
-- that tab: the pick follows the shelf's own question only.
local visit = nil          -- { zone, entry = the hub's tab on entering | false once the player chose }
local outdoorTab = nil     -- the tab last shown in a zone with no Bosses tab
function HubShelfData.chose(key)
  if visit then visit.entry = false end
  return true
end
local function hubTab()
  local Hb = NS.Hub
  if isTable(Hb) and isFn(Hb.tab) then
    local ok, t = pcall(Hb.tab)
    if ok then return t end
  end
  return nil
end
-- -> the tab to show
-- the outdoor tabs this model lists: TABS, and (the "tabs" variant of the quest-status control) the three status tabs
-- after "Quests you have"
local function outdoorTabs()
  if HubShelfData.STATUS_AS ~= "tabs" then return HubShelfData.TABS end
  local out = {}
  for _, key in ipairs(HubShelfData.TABS) do
    out[#out + 1] = key
    if key == "take" then
      for _, k in ipairs({ "have", "notyet", "never", "done" }) do out[#out + 1] = k end
    end
  end
  return out
end
-- the status list a model shows: the chip chosen on the take tab, or (the "tabs" variant) the tab itself
local function shownStatus(tab)
  if HubShelfData.STATUS_AS == "tabs" then return STATUS_KEY[tab] and tab or nil end
  if tab == "take" and STATUS_KEY[questView] then return questView end
  return nil
end
HubShelfData.shownStatus = shownStatus

local function pickTab(zone, tabKey, hasBoss)
  local valid = false
  for _, key in ipairs(outdoorTabs()) do if key == tabKey then valid = true end end
  local own = tabKey ~= nil and tabKey == hubTab()       -- the shelf's own question (it asks with the hub's tab)
  if hasBoss then
    if tabKey == HubShelfData.BOSS then
      if own then visit = { zone = zone, entry = false } end
      return HubShelfData.BOSS
    end
    if not own then return valid and tabKey or HubShelfData.BOSS end
    if not visit or visit.zone ~= zone then visit = { zone = zone, entry = tabKey } end
    if visit.entry ~= false and visit.entry == tabKey then return HubShelfData.BOSS end
    visit.entry = false
    return valid and tabKey or HubShelfData.BOSS
  end
  local tab = valid and tabKey or nil
  if not tab then
    tab = (tabKey == HubShelfData.BOSS and outdoorTab) or HubShelfData.TABS[1]
  end
  if zone and own then visit, outdoorTab = nil, tab end
  return tab
end
-- (tests) forget the dungeon visit and the outdoor tab
function HubShelfData.resetTabs() visit, outdoorTab = nil, nil end

---------------------------------------------------------------------------------------------------------------
-- The model
---------------------------------------------------------------------------------------------------------------

-- What the drawing shows now: { zone, tab, map } (set by every model call). step() works for it alone: work of a zone or
-- tab no longer shown is never stepped again (what it read is kept with its zone; showing it again goes on from there).
local shown = nil

-- the gathering and places lists (small: one call each, one step each)
local function gathOf(zc, zone, map)
  if zc.tabs.gath == nil then zc.tabs.gath = gatherRows(zone, map) or false end
  return zc.tabs.gath
end
local function placeOf(zc, zone, map)
  if zc.tabs.place == nil then zc.tabs.place = placeRows(zone, map) end
  return zc.tabs.place
end
local function jobBusy(job) return job and not job.ready and not job.cancelled end

-- the next slice of work for the shown zone: the shown tab's own first; once it is ready, the other tabs' counts, in
-- this order: gathering, places (one slice each), the creature scan (Monsters and NPCs), the zone job (Items and
-- Professions). -> key, fn (fn() -> more) | nil
local function nextWork()
  local s = shown
  if not s then return nil end
  local zc = zones[s.zone]
  if not zc then return nil end
  local zone, map, tab = s.zone, s.map, s.tab
  -- (M1-090..092) the status list shown (a chip on the take tab), then the never scan for its count
  local sw = zc.status
  if sw and sw.env == s.env then
    local sk = shownStatus(tab)
    if sk then
      local k, fn = statusNext(zc, sw, sk, s.env)
      if fn then return k, fn end
    end
  end
  -- the shown tab's own work
  if tab == "mob" or tab == "npc" then
    local cw = creatureWork(zc, zone, map)
    if not cw.ready then return "creatures", cw.step end
  elseif (tab == "item" or tab == "prof") and not zc.jobFailed then
    local job = zoneJob(zc, map)
    if jobBusy(job) then return "job", job.step end
  end
  -- the others' counts, one slice a step: first the never list's (the scan of the quests View has no row for)
  if sw and sw.env == s.env and not sw.scanned then return statusNext(zc, sw, "never", s.env) end
  if zc.tabs.gath == nil then return "gath", function() gathOf(zc, zone, map) return false end end
  if zc.tabs.place == nil then
    -- three slices: the zone's area (WikiPlaceData's area index: one pass over the part's areas, the first time in a
    -- session), its towns and doors, then the rows
    if not zc.placeWarm then
      return "areas", function()
        local P, WPl = NS.WikiPlaceData, NS.WikiPlace
        if isTable(P) and isFn(P.zoneArea) then P.zoneArea(zone) end
        if isTable(WPl) and isFn(WPl.hiddenPlaceNames) then WPl.hiddenPlaceNames() end
        zc.placeWarm = 1
        return true
      end
    elseif zc.placeWarm == 1 then
      return "towns", function()
        local P = NS.WikiPlaceData
        if isTable(P) and map then
          if isFn(P.towns) then P.towns(map) end
          if isFn(P.doors) then P.doors(map) end
        end
        zc.placeWarm = 2
        return true
      end
    end
    return "place", function() placeOf(zc, zone, map) return false end
  end
  local cw = creatureWork(zc, zone, map)
  if not cw.ready then return "creatures", cw.step end
  if zc.jobFailed then return nil end
  local job = zc.job
  if not job or job.cancelled then
    job = zoneJob(zc, map)
    if job == nil then return nil end         -- no zone job to count with (none loaded): Items and Professions stay nil
  end
  if jobBusy(job) then return "job", job.step end
  return nil
end

---------------------------------------------------------------------------------------------------------------
-- (M1-088, 2026-12-15; notes/hub-tab-search.md) A tab's own search: the shelf's small box narrows the shown tab's list
-- as the player types. Pure: the matcher is the main search's (NS.Names.fold, NS.Names.matchFolded: one fold, a plain
-- substring of the folded text). Nothing new is read: the list narrowed is the one already built for the tab. Each
-- string is folded once (FOLD_KEEP strings kept, then the memo starts again); a narrowing is kept per list while the
-- rows table, its length and the text are the same (a repaint without a new key costs one comparison).
-- Which texts a list is searched by: FIND_KEYS (a column's key; "name" is the row's whole name, tag and all).
-- FIND_TABS: the tabs that have the box (Gathering and Bosses do not: a zone has a handful of each, all in view).
---------------------------------------------------------------------------------------------------------------
HubShelfData.FIND_TABS = { take = true, have = true, mob = true, npc = true, item = true, prof = true, place = true }
HubShelfData.FIND_KEYS = {
  take = { "name", "from" }, notyet = { "name", "from" }, never = { "name", "from" }, done = { "name", "from" },
  have = { "name", "next" }, elsewhere = { "name", "next", "zoneName", "objective" },
  mob = { "name" }, npc = { "name", "does" }, item = { "name", "source" },
  prof = { "name", "prof", "from" }, place = { "name", "type" },
}
HubShelfData.EMPTY.find = "Nothing here matches \"%s\"."
HubShelfData.FOLD_KEEP = 4000
HubShelfData.findStats = { folds = 0, looks = 0, narrows = 0, kept = 0 }
local findStats = HubShelfData.findStats
local foldMemo, foldN = {}, 0
local narrowMemo = {}

-- a text folded for matching (Names.fold, else lower case), kept; nil for nothing
local function foldOf(s)
  if type(s) ~= "string" or s == "" then return nil end
  local v = foldMemo[s]
  if v ~= nil then return v or nil end
  findStats.folds = findStats.folds + 1
  local N = NS.Names
  local f = nil
  if isTable(N) and isFn(N.fold) then
    local ok, r = pcall(N.fold, s)
    if ok then f = r end
  else
    f = s:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if f == "" then f = nil end
  end
  if foldN >= HubShelfData.FOLD_KEEP then foldMemo, foldN = {}, 0 end
  foldMemo[s], foldN = f or false, foldN + 1
  return f
end
HubShelfData.fold = foldOf

-- what is typed, folded: nil when it holds nothing to search by
function HubShelfData.needle(text)
  if type(text) ~= "string" then return nil end
  return foldOf(text)
end

-- does the text hold the (folded) needle? Names.matchFolded, the main search's own test
function HubShelfData.holds(needle, s)
  local h = foldOf(s)
  if not (h and needle) then return false end
  local N = NS.Names
  if isTable(N) and isFn(N.matchFolded) then return N.matchFolded(needle, h) ~= nil end
  return h:find(needle, 1, true) ~= nil
end

-- rows narrowed to those `test(row, needle)` answers true for. -> out, n, of, on (on: a search was on). memoKey: the
-- list's own name (one narrowing kept per name); sig: anything else the answer hangs on
function HubShelfData.narrow(rows, text, test, memoKey, sig)
  rows = isTable(rows) and rows or EMPTY
  local needle = HubShelfData.needle(text)
  if not needle then return rows, #rows, #rows, false end
  local k = memoKey and narrowMemo[memoKey] or nil
  if k and k.src == rows and k.len == #rows and k.needle == needle and k.sig == sig then
    findStats.kept = findStats.kept + 1
    return k.out, #k.out, #rows, true
  end
  findStats.narrows = findStats.narrows + 1
  local out = {}
  for _, r in ipairs(rows) do
    findStats.looks = findStats.looks + 1
    local ok, hit = pcall(test, r, needle)
    if ok and hit then out[#out + 1] = r end
  end
  if memoKey then narrowMemo[memoKey] = { src = rows, len = #rows, needle = needle, sig = sig, out = out } end
  return out, #out, #rows, true
end

-- a table list's test: the texts of its FIND_KEYS columns (the column's own text or value function, else the field)
function HubShelfData.rowTest(listKey, env)
  local keys = HubShelfData.FIND_KEYS[listKey] or { "name" }
  local by = {}
  for _, c in ipairs(HubShelfData.columns(listKey) or EMPTY) do if isTable(c) and c.key then by[c.key] = c end end
  return function(r, needle)
    if not isTable(r) then return false end
    for _, key in ipairs(keys) do
      local c, s = by[key], nil
      if key == "name" then s = r.name
      elseif c and isFn(c.text) then s = c.text(r)
      elseif c and isFn(c.value) then s = c.value(r)
      else s = r[key] end
      if type(s) == "string" and HubShelfData.holds(needle, s) then return true end
      if key == "name" and type(r.base) == "string" and r.base ~= r.name and HubShelfData.holds(needle, r.base) then return true end
    end
    local G = NS.HubGroups
    if r.kind == "quest" and (listKey == "take" or STATUS_KEY[listKey]) and G and isFn(G.classify) then
      local group = G.classify(r.id, env)
      if group and HubShelfData.holds(needle, group.title) then return true end
    end
    return false
  end
end

-- the text searched on a tab: `find` is a table by tab key, or the text itself (for tabKey alone)
local function findText(find, tab)
  local t = isTable(find) and find[tab] or (type(find) == "string" and find or nil)
  if type(t) ~= "string" or not HubShelfData.FIND_TABS[tab] then return nil end
  return HubShelfData.needle(t) and t or nil
end
HubShelfData.findText = findText

-- Special searches quest IDs before folding. The other status lists show plain rows during search.
local function foldQuestGroups(m, tab, sw, env, zone, map)
  local G = NS.HubGroups
  if not (isTable(G) and isFn(G.fold)) or HubShelfData.LOG_VIEW[m.view] then return end
  local list = m.view == "special" and "special" or shownStatus(tab)
  if (m.finding or m.showing) and list ~= "special" then return end
  if not list or m.ready == false or not isTable(m.rows) or (#m.rows == 0 and not m.supply) then return end
  local okF, out = pcall(G.fold, m.rows, env, { list = list, zone = zone, map = map, all = sw and sw.secs or nil,
    reveal = m.finding or m.showing ~= nil, giver = m.showing ~= nil,
    needle = m.found and HubShelfData.needle(m.found.text),
    holds = HubShelfData.holds, supply = m.supply })
  if okF and isTable(out) then
    m.rows = out
  elseif not okF and isFn(NS.caught) then
    pcall(NS.caught, "the shelf's quest groups", out)
  end
end
HubShelfData.foldQuestGroups = foldQuestGroups

function HubShelfData.model(state, env, tabKey, find)
  local zone = isTable(state) and type(state.zone) == "string" and state.zone or nil
  env = isTable(env) and env or {}
  local z = zone and zoneOf(zone) or nil
  local map = isTable(z) and type(z.map) == "number" and z.map or (zone and tonumber(zone:match("^m(%d+)$"))) or nil
  local hidden = zone ~= nil and placeHidden(zone)
  -- (S26) a dungeon's or raid's boss list: the eighth tab, first; read once per zone kept (one list, its creatures by
  -- the page's resolver, the quest ties: a few ms the first time, measured in hubshelf_test)
  local zc = (zone and not hidden) and keep(zone) or nil
  local bosses = nil
  if zc and isTable(z) and (z.kind == "dungeon" or z.kind == "raid") then
    -- (the quests' names hang on the character's side alone: read again only when that changes)
    if zc.bosses == nil or zc.bossSide ~= tostring(env.side) then
      local okB, rows = pcall(bossRows, zone, env)
      if not okB and isFn(NS.caught) then pcall(NS.caught, "the shelf's bosses", rows) end
      zc.bosses, zc.bossSide = okB and rows or false, tostring(env.side)
    end
    bosses = zc.bosses or nil
  end
  -- Older model readers can still ask for "have" directly without changing the player's active chip.
  local directLog = HubShelfData.LOG_VIEW[tabKey] and tabKey or nil
  local tab = directLog and "take" or pickTab(zone, tabKey, bosses ~= nil)
  local heldView = directLog or (tab == "take" and HubShelfData.LOG_VIEW[questView] and questView or nil)
  local keys = {}
  if bosses then keys[1] = HubShelfData.BOSS end
  for _, key in ipairs(outdoorTabs()) do keys[#keys + 1] = key end
  local m = { zone = zone, map = map, tab = tab, tabs = {}, columns = HubShelfData.columns(tab), rows = {}, ready = true,
    wait = nil, empty = HubShelfData.EMPTY[tab], note = nil, showing = nil }
  local count, ready = {}, {}
  for _, key in ipairs(keys) do ready[key] = false end
  shown = nil
  -- (M1-088) the shown tab's own search: groups are not folded while it is on (foldQuestGroups)
  local searched = findText(find, tab)
  m.finding = searched ~= nil or nil

  if not zone then
    m.empty = HubShelfData.EMPTY.noZone
  elseif hidden then
    m.empty = HubShelfData.EMPTY.hidden
    for _, key in ipairs(keys) do count[key], ready[key] = 0, true end
  else
    shown = { zone = zone, tab = tab, map = map, env = env }
    if bosses then
      count.boss, ready.boss = #bosses, true
      if tab == HubShelfData.BOSS then m.rows = bosses end
    end
    local secs = questSections(zc, zone, env)
    local Q = questTabs(zc, zone, map, env, secs, heldView)
    local ids, giver = markerFilter(state, env)
    local G = NS.HubGroups
    local take, special = offerLists(Q, env)
    if Q and Q.special and G and G.publish and HubShelfData.STATUS_AS == "chips" then G.publish(zone, special, env) end
    local have = only(Q and Q.have or EMPTY, ids)
    take, special = only(take, ids), only(special, ids)
    count.special, ready.special = #special, true
    count.take, count.have, ready.take, ready.have = #take, #have, true, true
    local elsewhere = only(Q and Q.elsewhere or EMPTY, ids)
    count.elsewhere, ready.elsewhere = #elsewhere, true
    if ids then
      m.showing = { label = giver }
      if tab == "take" then m.empty = format(HubShelfData.EMPTY.takeOf, giver) end
    end
    if heldView then
      m.rows = heldView == "have" and have or elsewhere
      m.view, m.columns = heldView, HubShelfData.columns(heldView)
      m.empty = ids and format(HubShelfData.EMPTY.haveOf, giver) or HubShelfData.EMPTY[heldView]
    elseif tab == "take" and questView == "special" and HubShelfData.STATUS_AS == "chips" then
      m.view, m.columns, m.rows = "special", {}, special
      m.empty = ids and format(HubShelfData.EMPTY.statusOf, giver) or HubShelfData.EMPTY.special
      if searched then
        local test = HubShelfData.rowTest("take", env)
        m.supply = G.supplySearch(special, env, HubShelfData.needle(searched), HubShelfData.holds)
        local rows, n, of = HubShelfData.narrow(special, searched, function(row, needle)
          return test(row, needle) or G.matches(row, env, needle, HubShelfData.holds, m.supply)
        end, "tab:special")
        m.rows, m.found = rows, { n = n, of = of, text = searched }
        if n == 0 and not m.supply then m.empty = format(HubShelfData.EMPTY.find, searched) end
      end
    elseif tab == "take" then m.rows = take end

    -- (M1-090..092) the status lists: their counts (Not yet and Done at once, Never once the scan is through), and the
    -- list shown (a chip of the take tab, or the "tabs" variant's tab), built a slice a step by step()
    local sw = statusWork(zc, zone, map, env, secs)
    if sw then
      local L = sw.lists
      count.notyet, ready.notyet = #only(L.notyet.src, ids), true
      count.done, ready.done = #only(L.done.src, ids), true
      if sw.scanned then count.never, ready.never = #only(L.never.src, ids), true end
      m.doneOf = sw.forMe
      local sk = shownStatus(tab)
      if sk and not heldView then
        local Lk = L[sk]
        m.view, m.columns, m.empty = sk, HubShelfData.columns(sk), HubShelfData.EMPTY[sk]
        if ids then m.empty = format(HubShelfData.EMPTY.statusOf, giver) end
        if not (Lk.ready and (sk ~= "never" or sw.scanned)) then
          m.ready, m.wait, m.rows = false, HubShelfData.WAIT[sk], {}
        else
          local rows = only(Lk.rows, ids)
          -- Search and marker results include every matching ID. Restore the player's fold when cleared.
          if sk == "never" and not searched and not ids and (Lk.theirs or 0) > 0 then
            local other = HubShelfData.SIDE_NAME[env.side == "A" and "H" or "A"]
            m.fold = { label = format(HubShelfData.THEIRS_FOLD, other), n = Lk.theirs, folded = theirsFolded }
            if theirsFolded then
              local kept = {}
              for _, r in ipairs(rows) do if not r.theirs then kept[#kept + 1] = r end end
              rows = kept
              if #rows == 0 then m.empty = format(HubShelfData.EMPTY.neverFolded, other) end
            end
          end
          m.rows = rows
        end
      end
    end
    if not sw then for _, k in ipairs({ "notyet", "never", "done" }) do count[k], ready[k] = 0, true end end
    -- (M1-094) crowded quests folded into one row each (HubGroups): the rows shown and the counts
    foldQuestGroups(m, tab, sw, env, zone, map)
    -- One shelf tab with two scopes. The last two counts concern the log.
    if HubShelfData.STATUS_AS ~= "tabs" and tab == "take" then
      m.view = m.view or "take"
      m.views = {}
      for i, k in ipairs(HubShelfData.STATUS) do
        local n = (k == "take") and count.take or count[k]
        local rd = (k == "take") or ready[k] == true
        m.views[i] = { key = k, label = HubShelfData.STATUS_LABELS[k], short = HubShelfData.STATUS_SHORT[k],
          n = rd and n or nil, of = (k == "done" and not ids and rd and m.doneOf) or nil, on = (m.view == k) or nil, ready = rd,
          log = HubShelfData.LOG_VIEW[k], found = m.view == k and m.found or nil }
      end
    end

    -- monsters and NPCs: the creature work (stepped by step(), the shown tab's first)
    local cw = zc.creatures
    if tab == "mob" or tab == "npc" then
      cw = creatureWork(zc, zone, map)
      if not cw.ready then m.ready, m.wait = false, HubShelfData.WAIT[tab] end
    end
    if cw and cw.ready then
      local sp = creatureSplit(cw, env.side)
      cw.mob, cw.npc = sp.mob, sp.npc            -- the last split read (old readers of zc.creatures)
      count.mob, count.npc, ready.mob, ready.npc = #sp.mob, #sp.npc, true, true
      if tab == "mob" or tab == "npc" then
        m.rows = sp[tab]
        -- the one line under the NPCs: what is not listed, the other side's people among it (the Monsters tab's note is
        -- HubPicks' line: hubpicks_mock)
        local parts = {}
        local side = env.side
        if tab == "npc" and sp.theirs > 0 and (side == "A" or side == "H") then
          parts[#parts + 1] = format(HubShelfData.THEIRS_NOTE, num(sp.theirs), HubShelfData.SIDE_NAME[side == "A" and "H" or "A"])
        end
        if tab == "npc" then
          if sp.folk > 0 then parts[#parts + 1] = format(HubShelfData.FOLK_NOTE, num(sp.folk)) end
          if sp.unknown > 0 then parts[#parts + 1] = format(HubShelfData.UNKNOWN_NOTE, num(sp.unknown)) end
        end
        if #parts > 0 then m.note = concat(parts, "; ") end
        m.counts = { folk = sp.folk, unknown = sp.unknown, theirs = sp.theirs }
      end
    end

    -- gathering and places: small, worked out here when shown (else by step(), one slice each)
    if tab == "gath" then gathOf(zc, zone, map) end
    if zc.tabs.gath ~= nil then
      local rows = zc.tabs.gath
      count.gath, ready.gath = rows and #rows or 0, true
      if tab == "gath" then
        m.rows = rows or {}
        if not rows then m.empty = HubShelfData.EMPTY.noGather end
      end
    end
    if tab == "place" then placeOf(zc, zone, map) end
    if zc.tabs.place ~= nil then
      count.place, ready.place = #zc.tabs.place, true
      if tab == "place" then m.rows = zc.tabs.place end
    end

    -- items and professions: the zone job's lists (S08)
    local job = zc.job
    if tab == "item" or tab == "prof" then
      job = zoneJob(zc, map)
      if zc.jobFailed then
        -- the job's slice failed (reported through NS.caught): never stepped again, the tab says so
        job = nil
        m.jobFailed = true
        m.note = (tab == "item" and "Items: " or "Recipes: ") .. HubShelfData.NO_DATA
        m.empty = m.note
      elseif not job then
        m.ready, m.wait = false, HubShelfData.WAIT[tab]
      elseif not job.ready then
        m.ready, m.wait = false, HubShelfData.WAIT[tab .. "Work"]
      else
        applied(zc, job, env)
        m.rows = (tab == "item" and job.items or job.profs) or {}
        -- the one line under the Items list: what the cut left out ("+465 world drops"), the job's note
        if tab == "item" and type(job.note) == "string" and job.note ~= "" then m.note = job.note end
        -- items and recipes could not be read (no Compendium part, or lists of another build): "no data yet"
        if job.missing then
          m.note = (tab == "item" and "Items: " or "Recipes: ") .. HubShelfData.NO_DATA
          if #m.rows == 0 then m.empty = m.note end
        end
      end
    end
    if zc.jobFailed then count.item, count.prof, ready.item, ready.prof = 0, 0, true, true end
    if job and job.ready then
      count.item, count.prof, ready.item, ready.prof = #(job.items or EMPTY), #(job.profs or EMPTY), true, true
    end
  end

  -- the picked places (HubPicks): a note when its 300-dot cap cut them
  do local P = NS.HubPicks local okN, pn = pcall(function() return P.note(zone) end) if okN and type(pn) == "string" and pn ~= "" then m.note = m.note and (m.note .. "; " .. pn) or pn end end
  -- (M1-088) the shown list narrowed by the tab's own search (the rows already built; nothing read again). found = { n,
  -- of, text }: the tab's label (or the chip of the list shown) says "n/of"; nothing left: the empty line names the text
  if searched and not m.found and zone and not hidden and m.ready ~= false then
    local listKey = m.view or tab
    -- Held rows change destinations without a new row array or character version.
    local memo = not HubShelfData.LOG_VIEW[listKey] and ("tab:" .. tostring(listKey))
    local out, n, of = HubShelfData.narrow(m.rows, searched, HubShelfData.rowTest(listKey, env), memo)
    m.rows, m.found = out, { n = n, of = of, text = searched }
    if n == 0 then m.empty = format(HubShelfData.EMPTY.find, searched) end
    for _, v in ipairs(m.views or EMPTY) do if v.on then v.found = m.found end end
  end
  -- The tab count still includes every offer. The chips above are disjoint.
  if count.special then count.take = count.take + count.special end
  for i, key in ipairs(keys) do
    m.tabs[i] ={ key = key, label = HubShelfData.LABELS[key], n = ready[key] and count[key] or nil, ready = ready[key] }
    -- the tab's label says "n/of" when no chip of its own says it (the take tab's status chips do)
    if m.found and key == tab and not (isTable(m.views) and #m.views > 0) then m.tabs[i].found = m.found end
    -- (the "tabs" variant) Done says "N of M" in its one label
    if key == "done" and ready.done and not m.showing and m.doneOf then
      m.tabs[i].label = HubShelfData.LABELS.done .. " " .. format(HubShelfData.DONE_OF, count.done or 0, m.doneOf)
      m.tabs[i].n = nil
    end
  end
  return m
end

-- One slice of work for the shown zone (nextWork's order: the shown tab's own, then the other tabs' counts). Work of
-- a zone or tab no longer shown is not done. -> more, did: true, true after every slice, the last one too, so a
-- caller that repaints when `more` turns false after a true (HubShelf.lua's pump) repaints once the rows and counts
-- are there; with nothing left, false, false. A slice that fails is reported (NS.caught) and its work dropped.
function HubShelfData.step()
  local key, fn = nextWork()
  if not fn then return false, false end
  local ok, err = pcall(fn)
  if not ok then
    local s, zc = shown, shown and zones[shown.zone]
    -- never stepped again: the tab reads as done with what it has
    if zc then
      if key == "creatures" and zc.creatures then zc.creatures.ready = true end
      if key == "job" then zc.jobFailed = true end
      if key == "gath" then zc.tabs.gath = false end
      if key == "place" or key == "areas" or key == "towns" then zc.tabs.place = {} end
      local sw = zc.status
      if sw and key == "scan" then sw.scanned = true end
      if sw and STATUS_KEY[key] and sw.lists[key] then sw.lists[key].ready = true end
    end
    if isFn(NS.caught) then pcall(NS.caught, "the shelf's reading", err) end
  end
  return true, true
end

-- tests: what step() would work on next ({ zone, key } | nil)
function HubShelfData.waiting()
  local key = nextWork()
  return key and { zone = shown.zone, key = key } or nil
end

return HubShelfData
