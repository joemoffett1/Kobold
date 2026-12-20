-- Kobold's Candle: "Your quests", the cards' model (slice S05, ticket M1-064; S00 landed the stub, 2026-12-13).
-- LOGIC ONLY: no game call, no frame. THE CONTRACT IS notes/hub.md, "3.3.5 The cards' model"; what
-- this file adds to it is in notes/hub-cards-data.md. NOT SEEN IN GAME. In short:
--
--   HubCardsData.model(state, env [, query, searchFolds]) -> {
--     title = "Your quests", held, cap, partial, count ("7 of 40 in your log" | "7 in your log" | nil), known,
--     chip, chips = { { key, label, n } x 3 }, allFolded, empty,
--     groups = {                                        only the groups that hold something, in this order:
--       { key = "goals", title, n, folded, rows = { goal row } }                 (chip "all" only)
--       { key = "ready", title, n, tone = "good", folded, cards = { card } }
--       { key = "todo",  title, n, folded, cards = { card } }
--       { key = "dungeon", title = "In a dungeon", n, folded, cards = { card } }   (2026-12-14: dungeon quests to do)
--       { key = "elseReady", title, n, tone = "good", folded, rows = { else row }, zones = { { key, name, n, rows } } }
--       { key = "else",  title, n, folded, rows = { else row }, zones = { { key, name, zone, n, rows } } } } }
--   (M1-228) both groups elsewhere are cut by zone, every zone under its own heading (no "Other zones"): `rows` is
--   the zones' rows in the zones' order, and each row says the heading it stands under (`under`, the zone's name).
--   Every card and row has a `key` unique in the model: "card:<id>", "row:<id>", "goal:<id>" (a held goal is also
--   its card or row). xpText is the experience ready to draw ("2,800 xp"), nil when none.
--   Chips (the mock-up's): All = every held quest; Done / To do = the cards here; "else" and goals under All only.
--   card and else row: dungeon = nil | { key, name, kind = "dungeon" | "raid", words, entrance = nil | { zone, x, y,
--            map, name, seen } } (Model.dungeonOf); a card of "In a dungeon" has dungeonGroup = true; an objective
--            with no place outdoors gets place = { text = "in City of Dalaran (dungeon)", at = the entrance | nil,
--            dungeon = true }
--   card = { key, quest, name (View's list name, tagged), level, xpText, mark = "turnin" | "progress", colour, markColour, done, failed,
--            folded, tracked (true | false | nil = not known), chain = nil | { at, of }, xp, xpEst, money (copper),
--            listed (nil | the zone the game files it under), unknown (Candle has no data for it),
--            handIn = nil | { who, link = nil | { kind = "creature", id }, place = nil | text, at = nil | { zone, x, y, map } },
--            objectives = { { text, count, have, need, done, buy = itemId | nil,
--                             place = nil | { text, at = nil | { zone, x, y, map } } } } }
--   else row = { quest, name, zone (the zone's name), zoneKey, level, mark, colour, markColour, done, failed, tracked,
--                xp, xpEst, money, chain }; a ready one's handIn also has zone and where ("Ashenvale, Zoram'gar Outpost")
--   card and else row (M1-089): repText = nil | "250 Undercity" | "250 Undercity ..." (the biggest faction, "..." for more),
--            reps = nil | { "250 Undercity", "75 Darkspear Trolls", ... } (every faction, for the tooltip),
--            repShort = nil | "250 rep ..." (the amounts alone, for a line short of room); a loss is never hidden:
--            "100 Booty Bay, -500 Bloodsail Buccaneers".
--   card and else row (M1-102): lvText = "33" | "all" | nil, minText = "min 28" | nil, minLevel (the shelf's own words,
--            HubShelfData.levelWords), kinds = nil | { { key = "raid"|"dungeon"|"pvp"|"elite"|"group", tip, why }, ... }
--            (HubShelfData.kindsOf: the first is the symbol before the name)
--   HubCardsData.repText(quest | id, env) -> repText, reps, repShort, leadAmount (the shelf sorts by this amount)
--   HubCardsData.setChip(key) -> ok             HubCardsData.chip() -> key
--   HubCardsData.fold(questId [, on]) -> ok, folded           on = nil toggles
--   HubCardsData.foldGroup(key [, on]) -> ok, folded          key "goals" | "ready" | "todo" | "else"
--   HubCardsData.foldAll(on) -> ok              on = false opens every card; anything else folds every card
--   HubCardsData.reset()                        forgets the chip and every fold (tests); HubCardsData.forget() drops
--                                               the objective places worked out (a data reload)
--   (M1-237) what the column shows, one switch an element; (M1-240) out of the box the quiet set is off (the Settings
--   panel's "Your quests"; the list, the words and the start are further down, "what the column shows"):
--   HubCardsData.show(key) -> true | false      HubCardsData.setShow(key, on) -> ok, why
--   HubCardsData.rewards() -> "all" | "ready"   HubCardsData.setRewards(v) -> ok, why
--   HubCardsData.level() -> "all" | "quiet" | "bare" | nil      HubCardsData.setLevel(key) -> ok, why
--   HubCardsData.onShow(fn)                     fn(what) after one of them changed (HubCards.lua repaints)
--   HubCardsData.anyOff() -> true | false       is anything switched off at all
--   With "All / Done / To do" switched off the model's list is every quest (the chip stored is kept, not used).
--   (M1-243) the quest colours, two settings in the row "Beside a quest's name" (further down, "the quest colours"):
--   HubCardsData.nameColour() -> "yellow" | "level"     HubCardsData.setNameColour(v) -> ok, why
--   HubCardsData.levelColour() -> "level" | "yellow"    HubCardsData.setLevelColour(v) -> ok, why
--   HubCardsData.nameKey(key), HubCardsData.levelKey(key) -> the colour key a quest's name / level is drawn in
--
-- The rows come from NS.View.rows(state.zone, env, {}): "ready" and "todo" are section "log" cut by Panel.logSplit,
-- "else" is section "elsewhere" cut by Panel.groups; held and cap from Panel.logCount(env). Never Panel.items (it
-- drops folded sections: "In your log, elsewhere" starts folded in the old list). state.find, state.folded, the
-- marker filter and the filter bar are not read. Folds are saved per character, the column's switches for the
-- account (settings.cardShow, settings.cardRewards). Search and chip stay local.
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
-- where it is handed in), then "else", still to do. This zone's two groups are as before.
-- (M1-228, the owner in game 2026-12-15: "we need to have it be zone sorted and remove the zones name out of the
-- completed quests and have them like the rest the quests are sorted") Both are cut by zone: a ready quest stands
-- under the zone it is HANDED IN, one still to do under the zone the log files it under.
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
-- (M1-228, the owner in game 2026-12-15: "why does it break down to other zones. Id be ok with it sorting by zones
-- even if its just 1 quest in that zone instead of sending it to other") Every zone has its own heading, however few
-- its quests: the gathered "Other zones" block and its two settings (ZONE_MIN, OTHER_ZONES) are gone.
-- the words when the column has nothing to show (ours: the owner has not read them)
HubCardsData.EMPTY = "Your quest log is empty."
HubCardsData.EMPTY_UNKNOWN = "Your quest log has not been read yet."
HubCardsData.EMPTY_DONE = "Nothing here is ready to hand in."          -- CHIP_SCOPE "here"
HubCardsData.EMPTY_TODO = "Nothing is left to do here."
HubCardsData.EMPTY_DONE_ALL = "Nothing is ready to hand in."            -- CHIP_SCOPE "all"
HubCardsData.EMPTY_TODO_ALL = "Nothing is left to do."

-- ---------------------------------------------------------------- the chip and this character's folds
local CHIP_OK = { all = true, done = true, todo = true }
local GROUP_OK = { goals = true, ready = true, todo = true, dungeon = true, elseReady = true, ["else"] = true }
local chip = "all"
local session = { cards = {}, groups = {} }
local places = {}                -- ["<side>:<questId>"] = { [objective index] = place | false }: worked out once

-- Ask Core on demand. A reset can replace the settings table and a login can supply a name after the first paint.
-- Never file an unidentified character's folds under a shared saved key.
local function folds()
  local key = isFn(NS.charKey) and NS.charKey()
  if type(key) ~= "string" or key == "" or not (isFn(NS.settings) and isFn(NS.rdObj) and isFn(NS.rdBool)) then return session end
  local f = NS.rdObj(NS.rdObj(NS.settings(), "hubFolds"), key)
  NS.rdObj(f, "cards")
  NS.rdObj(f, "groups")
  NS.rdBool(f, "all", false)
  return f
end

local function folded(t, key, default)
  if isFn(NS.rdBool) then return NS.rdBool(t, key, default) end
  if type(t[key]) == "boolean" then return t[key] end
  return default
end

function HubCardsData.chip() return chip end

function HubCardsData.setChip(key)
  if not CHIP_OK[key] then return false, "not a chip: " .. tostring(key) .. " (all, done or to do)" end
  chip = key
  return true
end

function HubCardsData.fold(questId, on)
  local id = tonumber(questId)
  if not id then return false, "not a quest: " .. tostring(questId) end
  local f = folds()
  local now = on and true or false
  if on == nil then now = not folded(f.cards, id, f.all == true) end
  -- Store only exceptions. An explicit false opens one card after Minimize all.
  if now == (f.all == true) then f.cards[id] = nil else f.cards[id] = now end
  return true, now
end

function HubCardsData.foldGroup(key, on)
  if not GROUP_OK[key] then return false, "not a group: " .. tostring(key) end
  local groups = folds().groups
  local now = on and true or false
  if on == nil then now = not folded(groups, key, false) end
  groups[key] = now or nil
  return true, now
end

function HubCardsData.foldAll(on)
  local f = folds()
  f.all, f.cards = on ~= false, {}
  return true
end

function HubCardsData.reset()
  local f = folds()
  chip, f.all, f.cards, f.groups = "all", false, {}, {}
end

function HubCardsData.forget() places = {} end

-- ---------------------------------------------------------------- what the column shows (M1-237, 2026-12-17)
-- The owner, after his friends looked at the window: "its too noisy and I think we want to settings be able to
-- disable each elemeent on the cards on the right". One switch an element of the column, in the groups the Settings
-- panel shows them in (the round M3-021, design A; notes/hub-cards.md "The switches").
-- (M1-240, the owner 2026-12-18: "I think I like quieter window A but ... I think no rep or gold should show on the
-- completed lines.") THE COLUMN STARTS QUIET: out of the box the switches of HubCardsData.START_OFF are off and
-- what a quest gives is shown on ready quests only (HubCardsData.START_REWARDS). That start IS the quick start
-- "Quiet". Saved for the account, in the settings, ONLY WHERE THE PLAYER'S ANSWER DIFFERS FROM THE START:
--   settings.cardShow = { [key] = false }      a switch that starts on, switched off
--                       { [key] = true }       a switch that starts off, switched on
--   settings.cardRewards = "all"               what a quest gives on every quest (absent: the start, ready ones only)
-- No entry is the start. Anything else met in the saved table is taken out and reads as the start: a value that is
-- no true / false, a key no switch has, an answer that says what the start says. So a table saved by M1-237's
-- build (it stored only `false`, and started with everything on) is read like this: a switch it lists off stays
-- off; a switch it does not list takes the start of now; its "ready" is the start (notes/hub-cards.md).
-- Logic only: this file answers and stores; HubCards.lua draws by it and repaints when told (HubCardsData.onShow).
-- Never switched: a quest's name, its objectives' words, a card's fold arrow, the headings, a timed quest's clock,
-- "Failed" (HubCardsData.SHOW_ALWAYS says so in the panel).
--   HubCardsData.show(key) -> true | false          HubCardsData.setShow(key, on) -> ok, why
--   HubCardsData.rewards() -> "all" | "ready"       HubCardsData.setRewards(v) -> ok, why
--   HubCardsData.level() -> "all" | "quiet" | "bare" | nil (the player's own mix)
--   HubCardsData.setLevel(k) -> ok, why             the three quick starts: Everything, Quiet, Bare
--   HubCardsData.onShow(fn)                         fn(what) after any of them changed something
HubCardsData.SHOW_GROUPS = {
  { key = "head", label = "The column's head",
    line = "Off: the list shows every quest, and the search on the top bar still finds one.",
    el = { { "count", "Log count" }, { "foldall", "Minimize all" }, { "chips", "All / Done / To do" }, { "search", "Search log" } } },
  { key = "heads", label = "Headings",
    line = "The headings themselves stay: a press on one folds its group.",
    el = { { "hcount", "Counts on headings" }, { "zname", "Zone names" }, { "zcount", "Zone counts and rules" } } },
  { key = "name", label = "Beside a quest's name",
    line = "Off: the name's hover still says the level, the kind and the part of its chain.",
    -- (M1-243) "Name in the level's colour" (`colour`) is gone from this row: its place is the two quest colours below
    el = { { "level", "Level" }, { "kind", "Kind symbol" }, { "chain", "Chain mark" }, { "qmark", "? when ready" },
      { "done", "DONE" } } },
  { key = "gives", label = "What a quest gives",
    line = "Off: it is in the name's hover and on the quest's page.",
    el = { { "rep", "Reputation" }, { "faction", "Faction's name" }, { "xp", "Experience" }, { "money", "Money" } } },
  { key = "far", label = "How far along",
    line = "Off: a quest's hover lists every objective with its count, finished ones too.",
    el = { { "prog", "Progress on one-line rows" }, { "ocount", "Counts" }, { "bar", "Bars" },
      { "objdone", "Finished objectives" }, { "tick", "Tick boxes" } } },
  { key = "where", label = "Where to go",
    line = "Off: a press on the objective itself shows its place; the hand-in is on the quest's page, one click.",
    el = { { "oplace", "Places on objectives" }, { "handin", "Hand-in line" }, { "place", "Place on a one-line row" },
      { "coin", "Seller's coin" } } },
  { key = "shape", label = "A card's shape",
    line = "Off: cards are told apart by a thin line; a ready quest keeps its green name.",
    el = { { "box", "Box around a card" }, { "band", "Green ground when ready" } } },
  { key = "track", label = "Tracking",
    line = "Off: Track stays in the right-click menu of a quest's name. Tracked quests keep their marks on the map.",
    el = { { "track", "Track box" } } },
}
HubCardsData.SHOW_ALWAYS = "Always shown: the quest's name, its objectives' words, a card's fold arrow, the headings, a timed quest's clock, Failed."
HubCardsData.REWARDS = { { "all", "Every quest" }, { "ready", "Ready ones only" } }
-- (M1-240) The start: what is OFF out of the box, and where what a quest gives is shown. The round's quiet set (the
-- log count, zone counts and rules, the chain mark, DONE, bars, finished objectives, tick boxes) and, in the owner's
-- words, "no rep or gold": reputation, the faction's name and money. With "ready ones only" a ready quest's line
-- shows its experience and nothing else of what it gives; a quest that is not ready shows none.
HubCardsData.START_OFF = { "count", "zcount", "chain", "done", "bar", "objdone", "tick", "rep", "faction", "money" }
HubCardsData.START_REWARDS = "ready"
-- "Quiet" is that start, by name (one table: the quick start cannot drift from what a fresh column shows)
HubCardsData.QUIET_OFF = HubCardsData.START_OFF
HubCardsData.SHOW_KEYS = {}
local SHOW_OK = {}
for _, g in ipairs(HubCardsData.SHOW_GROUPS) do
  for _, e in ipairs(g.el) do
    HubCardsData.SHOW_KEYS[#HubCardsData.SHOW_KEYS + 1] = e[1]
    SHOW_OK[e[1]] = true
  end
end
HubCardsData.LEVELS = {
  { key = "all", label = "Everything", off = {}, rewards = "all" },
  { key = "quiet", label = "Quiet", off = HubCardsData.QUIET_OFF, rewards = HubCardsData.START_REWARDS },
  { key = "bare", label = "Bare", off = HubCardsData.SHOW_KEYS, rewards = "ready" },
}
local REWARDS_OK = { all = true, ready = true }
-- is the switch on at the start? (every switch of ours has an answer here: true or false)
local START_ON = {}
for _, k in ipairs(HubCardsData.SHOW_KEYS) do START_ON[k] = true end
for _, k in ipairs(HubCardsData.START_OFF) do START_ON[k] = false end
-- with no saved settings: this session only, the same shape as the saved values, and THE SAME START (no entry is
-- the start: ten switches off, ready ones only; never "everything on"). In the game this path does not run: Core.lua
-- gives NS.settings, NS.rdObj and NS.rdEnum, and the .toc loads it long before this file (were Core.lua not to load,
-- the hub that draws the column would never start: its starter is Core's NS.onStart, Hub.lua). It is the path of a
-- logic test, which loads this file without Core.lua (tests/lua/fixtures_logic.lua); tests/lua/hubstart_mock.lua
-- section 8 pins its start.
local sessionShow = { off = {}, rewards = nil }
local showHeard = {}

-- the saved table of the answers that differ from the start, read on demand (a reset replaces the settings table).
-- A read makes nothing: with no table saved (or a damaged one) every switch reads as it starts; the table is made
-- by the first answer that differs.
local NONE = {}
-- (M1-243) A table saved before the quest colours holds the old switch "Name in the level's colour" as
-- cardShow.colour. It is read once, as the first read meets it, and taken out: `true` (on) says "By level" for the
-- name (settings.cardNameColour = "level"), `false` (off: the plain ink, which is no choice now) takes the start,
-- Yellow. Out of the box that switch was on and saved nothing, so a player who never touched it gets the new start.
local function oldColour(s)
  local cs = isTable(s) and isTable(s.cardShow) and s.cardShow or nil
  if not cs or cs.colour == nil then return end
  if cs.colour == true and s.cardNameColour == nil then s.cardNameColour = "level" end
  cs.colour = nil
end
local function offs(make)
  if isFn(NS.settings) and isFn(NS.rdObj) then
    local s = NS.settings()
    oldColour(s)
    if make then return NS.rdObj(s, "cardShow") end
    return isTable(s) and isTable(s.cardShow) and s.cardShow or NONE
  end
  return sessionShow.off
end
local function told(what)
  for _, fn in ipairs(showHeard) do pcall(fn, what) end
end

function HubCardsData.onShow(fn) if isFn(fn) then showHeard[#showHeard + 1] = fn end end

function HubCardsData.show(key)
  if not SHOW_OK[key] then return true end
  local t = offs()
  local v = t[key]
  local start = START_ON[key]
  -- a saved answer is `true` or `false` AND differs from the start; anything else heals to the start
  if (v == true or v == false) and v ~= start then return v end
  if v ~= nil then t[key] = nil end
  return start
end

-- Is anything switched off at all (a switch, or what a quest gives kept to the ready quests)? The drawing file asks
-- it for every row (anything off: the row's name is promised the width it had as if nothing were, HubCards.lua,
-- V:planCut). (M1-240) Out of the box the answer is yes. A key no switch has (a hand edit, another version's file) is taken out of the saved table here as
-- it is met; a switch's own damaged value is taken out by `show`.
function HubCardsData.anyOff()
  local t = offs()
  for k in pairs(t) do
    if not SHOW_OK[k] then t[k] = nil end              -- (clearing a field while walking a table is allowed)
  end
  if HubCardsData.rewards() ~= "all" then return true end
  for _, k in ipairs(HubCardsData.SHOW_KEYS) do
    if HubCardsData.show(k) == false then return true end
  end
  return false
end

function HubCardsData.rewards()
  if isFn(NS.settings) and isFn(NS.rdEnum) then
    local s = NS.settings()
    local v = NS.rdEnum(s, "cardRewards", HubCardsData.START_REWARDS, REWARDS_OK)   -- (a value that is no choice: taken out)
    if v == HubCardsData.START_REWARDS and isTable(s) then s.cardRewards = nil end  -- the start is never stored
    return v
  end
  return REWARDS_OK[sessionShow.rewards] and sessionShow.rewards or HubCardsData.START_REWARDS
end

-- only an answer that differs from the start is stored
local function putShow(key, on)
  if on == START_ON[key] then
    local t = offs()
    if t ~= NONE then t[key] = nil end
  else
    offs(true)[key] = on
  end
end
local function putRewards(v)
  local keep = (v ~= HubCardsData.START_REWARDS) and v or nil
  if isFn(NS.settings) and isFn(NS.rdEnum) then NS.settings().cardRewards = keep
  else sessionShow.rewards = keep end
end

function HubCardsData.setShow(key, on)
  if not SHOW_OK[key] then return false, "not a part of the quest column: " .. tostring(key) end
  on = on == true
  if HubCardsData.show(key) == on then return true end
  putShow(key, on)
  told(key)
  return true
end

function HubCardsData.setRewards(v)
  if not REWARDS_OK[v] then return false, "not a choice: " .. tostring(v) .. " (all or ready)" end
  if HubCardsData.rewards() == v then return true end
  putRewards(v)
  told("rewards")
  return true
end

-- Which quick start the switches match now; nil for the player's own mix. Bare matches whatever "Shown on" says:
-- with nothing a quest gives switched on, that choice shows nothing either way.
function HubCardsData.level()
  local rw = HubCardsData.rewards()
  for _, l in ipairs(HubCardsData.LEVELS) do
    local off = {}
    for _, k in ipairs(l.off) do off[k] = true end
    local same = true
    for _, k in ipairs(HubCardsData.SHOW_KEYS) do
      if HubCardsData.show(k) == (off[k] == true) then same = false break end
    end
    if same and (l.key == "bare" or rw == l.rewards) then return l.key end
  end
  return nil
end

function HubCardsData.setLevel(key)
  local level = nil
  for _, l in ipairs(HubCardsData.LEVELS) do if l.key == key then level = l end end
  if not level then return false, "not a quick start: " .. tostring(key) .. " (all, quiet or bare)" end
  local off = {}
  for _, k in ipairs(level.off) do off[k] = true end
  for _, k in ipairs(HubCardsData.SHOW_KEYS) do putShow(k, not off[k]) end
  putRewards(level.rewards)
  told("level")
  return true
end

-- ---------------------------------------------------------------- the quest colours (M1-243, 2026-12-19)
-- The owner, on the hub's mix (M3-037): "we should allow colors for fritz on quest text to be yellow only or level
-- based same with the quests level. default yellow all levels are variable." Two settings, in the Settings panel's
-- row "Beside a quest's name" where the switch "Name in the level's colour" was:
--   Name colour    Yellow (the start) | By level      a quest's name in Friz: the cards and the All quests table
--   Level colour   By level (the start) | Yellow      a quest's level: the cards, the one-line rows, the table
-- Yellow is the game's quest yellow (Skin.colour("yellow")); By level is the colour the hub gave them before this
-- ticket (the game's difficulty colour against the character's level). States are not levels and stay: a ready
-- quest's green (the drawing file's), a repeatable's blue and the red of a quest you cannot take yet (View.mark's
-- colour keys "blue" and "red" on a NAME). Saved for the account, only where the answer differs from the start:
--   settings.cardNameColour = "level"      settings.cardLevelColour = "yellow"
-- Not part of the quick starts (Everything, Quiet and Bare say what is shown, not in what colour). A change is told
-- through HubCardsData.onShow ("nameColour" / "levelColour"): the column and the table under the map paint again.
HubCardsData.COLOURS = {
  { key = "nameColour", label = "Name colour", saved = "cardNameColour", start = "yellow",
    values = { { "yellow", "Yellow" }, { "level", "By level" } } },
  { key = "levelColour", label = "Level colour", saved = "cardLevelColour", start = "level",
    values = { { "level", "By level" }, { "yellow", "Yellow" } } },
}
local COLOUR_OK = { yellow = true, level = true }
local sessionColour = {}
-- a key of the game's difficulty colours (Rules.difficulty), the keys "Yellow" turns into the quest yellow
local DIFFICULTY = { grey = true, green = true, yellow = true, orange = true, red = true, impossible = true }
local NAME_DIFFICULTY = { grey = true, green = true, yellow = true, orange = true }

local function colourOf(c)
  if isFn(NS.settings) and isFn(NS.rdEnum) then
    local s = NS.settings()
    oldColour(s)
    local v = NS.rdEnum(s, c.saved, c.start, COLOUR_OK)        -- (a value that is no choice: taken out)
    if v == c.start and isTable(s) then s[c.saved] = nil end   -- the start is never stored
    return v
  end
  return COLOUR_OK[sessionColour[c.key]] and sessionColour[c.key] or c.start
end
local function setColour(c, v)
  if not COLOUR_OK[v] then return false, "not a choice: " .. tostring(v) .. " (yellow or level)" end
  if colourOf(c) == v then return true end
  local keep = (v ~= c.start) and v or nil
  if isFn(NS.settings) and isFn(NS.rdEnum) then NS.settings()[c.saved] = keep
  else sessionColour[c.key] = keep end
  told(c.key)
  return true
end

function HubCardsData.nameColour() return colourOf(HubCardsData.COLOURS[1]) end
function HubCardsData.levelColour() return colourOf(HubCardsData.COLOURS[2]) end
function HubCardsData.setNameColour(v) return setColour(HubCardsData.COLOURS[1], v) end
function HubCardsData.setLevelColour(v) return setColour(HubCardsData.COLOURS[2], v) end

-- The colour key a quest's NAME is drawn in, from the key the hub had for it (View.mark's `colour`): with Yellow a
-- difficulty (grey, green, yellow, orange) is the quest yellow; blue (repeatable) and red (you cannot take it yet)
-- stay. nil (no key) is yellow, as before.
function HubCardsData.nameKey(key)
  if key == nil then return "yellow" end
  if HubCardsData.nameColour() == "yellow" and NAME_DIFFICULTY[key] then return "yellow" end
  return key
end
-- The colour key a quest's LEVEL is drawn in (its `levelColour`, else its `colour`): with Yellow every difficulty
-- (red too: a level is always a difficulty) is the quest yellow; anything else (a repeatable's blue) stays.
function HubCardsData.levelKey(key)
  if key == nil then return "yellow" end
  if HubCardsData.levelColour() == "yellow" and DIFFICULTY[key] then return "yellow" end
  return key
end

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

HubCardsData.trackedOf = trackedOf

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
            found = { text = text, where = where, source = t.kind == "item" and s.name or nil,
              zoneName = zoneName(p.zoneKey or ("m" .. tostring(p.map)), env),
              at = x and y and { zone = p.zoneKey or ("m" .. tostring(p.map)), x = x, y = y, map = p.map } or nil }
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
      objective = index,    -- same index as the map spot even when the log orders its lines differently
      text = tostring(o.name or "Objective"), item = o.item,
      buy = o.item and try(NS.Where and NS.Where.vendorItem, o.item, env) or nil,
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

-- (M1-228, review S4) Is this ready row handed in in the zone shown? By the hand-in spot's zone key, by its map, or
-- by the zone's name. View already files a quest of another zone whose receiver stands on the map shown under this
-- zone (View.lua, hereFor), so this is the model's own guard: a hand-in HERE is never a row under a heading of
-- "Ready to hand in, elsewhere" that names the zone the player is looking at.
function HubCardsData.handInHere(e, zoneKey, env)
  local h = isTable(e) and e.done == true and e.handIn or nil
  if not isTable(h) or type(zoneKey) ~= "string" or zoneKey == "" then return false end
  local at = isTable(h.at) and h.at or nil
  if at and (at.zone == zoneKey or (at.map ~= nil and "m" .. tostring(at.map) == zoneKey)) then return true end
  local here = zoneName(zoneKey, env)
  return type(here) == "string" and here ~= "" and h.zone == here
end

-- XP for the card. Leave it out when unknown or zero.
local function xpTextOf(r)
  local P = NS.Panel
  local t = isTable(P) and try(P.xpText, r) or nil
  if type(t) == "string" and t ~= "" then return t end
  local x = tonumber(r.xp)
  if not x or x <= 0 then return nil end
  return tostring(x) .. " xp"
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
-- (WikiQuest.visibleReps). One faction: "250 Undercity". Several: the biggest and "+N". Each
-- one in `all` for the tooltip. ONE wording for every list of quests in the window: the shelf's "You can take" tab
-- uses this too (HubShelfData). Not seen in game.
local function num(n)
  -- Reputation can be fractional (e.g. 12.5 for Snowbound). Group only the whole part.
  local whole, fraction = tostring(math.abs(n)):match("^(%d+)(%.?%d*)$")
  if not whole then return tostring(n) end
  local grouped = whole:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  return (n < 0 and "-" or "") .. grouped .. fraction
end
-- -> { { faction, amount, name, text }, ... } (biggest first). Origin stays on the quest.
function HubCardsData.reps(q)
  if not (isTable(q) and isTable(q.repReward)) then return nil end
  local R = NS.Rules
  local out = {}
  for _, rr in ipairs(q.repReward) do
    if isTable(rr) and rr[1] and tonumber(rr[2]) then
      local nm = isTable(R) and try(R.factionName, rr[1]) or nil
      out[#out + 1] = { faction = rr[1], amount = tonumber(rr[2]), name = type(nm) == "string" and nm or ("faction " .. tostring(rr[1])) }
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
  for _, x in ipairs(out) do
    x.amountText = num(x.amount)
    x.text = x.amountText .. " " .. tostring(x.name)
  end
  return out
end
-- HubCardsData.repText(quest, env) -> repText, reps, repShort, leadAmount (all nil for none).
--   repText: the biggest gain, "250 Undercity"; a LOSS is never hidden behind the dots (review L2): the biggest
--   loss follows the gain, "100 Booty Bay, -500 Bloodsail Buccaneers"; the others as "..." (HubCardsData.REP_MORE:
--   the owner of the shelf's Rep cell, 2026-12-15: "If its multiple we can show a ... with a hover state"; the cards
--   wrote "+2" until the review of M1-228: one notation for both now, every faction in the hover).
--   A quest that only loses: its biggest loss. reps: every faction's text, for the tooltip. repShort: the amounts
--   alone for a line short of room, "250 rep ...", "100, -500 rep".
-- quest: the record, or its id (read for env.side, then the other side's view).
HubCardsData.REP_MORE = " ..."
function HubCardsData.repText(quest, env)
  local q = quest
  if type(q) == "number" then q = questOf(q, isTable(env) and env or {}) end
  local list = HubCardsData.reps(q)
  if not list then return nil, nil, nil end
  local all = {}
  for i, x in ipairs(list) do all[i] = x.text end
  local lead, loss = list[1], nil
  if lead.amount <= 0 then lead = list[#list]              -- only losses (or nothing gained): the biggest loss
  elseif list[#list].amount < 0 then loss = list[#list] end
  local more = #list - 1 - (loss and 1 or 0)
  local extra = more > 0 and HubCardsData.REP_MORE or ""
  local text = lead.text .. (loss and (", " .. loss.text) or "") .. extra
  local short = lead.amountText .. (loss and (", " .. loss.amountText) or "") .. " rep" .. extra
  return text, all, short, lead.amount, list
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

-- The shelf uses the same first hand-in and first unfinished objective as the cards.
-- A nearest-place record can fill in a missing hub, but only for this person's actual spawn.
function HubCardsData.awayHandIn(r, env, zone)
  local hand = withZone(handInOf(r, env, zone), r, env)
  if not hand then return nil end
  local place, at = hand.place, hand.at
  if at and (not place or place == hand.zone) then
    local p = r.place or (r.enders and r.enders[1])
    local db = try(NS.WikiData and NS.WikiData.compendium)
    local near = p and try(db and db.nearest, p.kind, p.id)
    if isTable(near) and near.map == at.map and tonumber(near.x) and tonumber(near.y)
        and type(near.name) == "string" and near.name ~= "" then
      local dx, dy = near.x - at.x, (near.y - at.y) * 0.6667
      local reach = NS.WikiPlaceData and NS.WikiPlaceData.NEAR
      if reach and dx * dx + dy * dy <= reach * reach then place = near.name end
    end
  end
  return hand.who .. (place and place ~= hand.zone and (", " .. place) or ""), hand.zone
end

function HubCardsData.awayObjective(row, env)
  local objectives = objectivesOf(row, row.quest, env)
  for _, o in ipairs(objectives) do
    if not o.done then
      local place = o.place
      local destination = place and place.zoneName
      local stop = place and place.text
      -- Don't repeat the Zone cell. Show the actual target when the zone is all we know.
      if place and place.where == (destination or row.filingZone) then stop = place.source or o.text end
      if not stop then
        local dungeon = dungeonOf(row.id, env)
        stop = dungeon and dungeon.words or (o.text ~= "Objective" and o.text or nil)
      end
      local fraction = o.have and o.need and o.need > 0 and o.have / o.need or nil
      return o.count or "In progress", stop, o.text, fraction, destination
    end
  end
  return "In progress"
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
  local repText, reps, repShort, _, changes = HubCardsData.repText(q, env)
  local lvText, minText, minLevel, kinds = levelsAndKinds(r, q, env)
  return {
    lvText = lvText, minText = minText, minLevel = minLevel, kinds = kinds,
    dungeon = dg,
    progress = (not done) and progressOf(objectives) or nil,
    key = "card:" .. tostring(r.id),
    timer = NS.Box and try(NS.Box.timerSeconds, r.id, env),
    quest = r.id, name = nameOf(r, env), level = r.level,
    mark = m.mark == "turnin" and "turnin" or "progress",
    colour = m.colour, levelColour = m.levelColour, markColour = markColour(m),
    done = m.mark == "turnin", failed = m.failed and true or nil,
    tracked = trackedOf(r, env),
    chain = chainOf(r), xp = tonumber(r.xp), xpEst = r.xpEst and true or nil, xpText = xpTextOf(r), money = moneyOf(q),
    reputation = repOnly(r, q),
    repText = repText, reps = reps, repShort = repShort, changes = changes,
    listed = type(r.listed) == "string" and r.listed or nil, unknown = r.unknown == true or nil,
    handIn = handInOf(r, env, zoneKey),
    objectives = objectives,
  }
end

local function elseRowOf(r, env, zoneKey)
  local m = isTable(r.mark) and r.mark or {}
  local q = r.unknown ~= true and questOf(r.id, env) or nil
  local done = m.mark == "turnin"
  local repText, reps, repShort, _, changes = HubCardsData.repText(q, env)
  local lvText, minText, minLevel, kinds = levelsAndKinds(r, q, env)
  return {
    lvText = lvText, minText = minText, minLevel = minLevel, kinds = kinds,
    dungeon = r.unknown ~= true and dungeonOf(r.id, env) or nil,
    -- a ready row says where it is handed in (who, the zone and the place in it, the spot); one still to do how far
    handIn = done and withZone(handInOf(r, env, zoneKey), r, env) or nil,
    repText = repText, reps = reps, repShort = repShort, changes = changes,
    progress = (not done) and rowProgress(r, q, env) or nil,
    group = r.group,                                      -- View's group key (the zone's key, a log header, "?")
    key = "row:" .. tostring(r.id),
    timer = NS.Box and try(NS.Box.timerSeconds, r.id, env),
    quest = r.id, name = nameOf(r, env), level = r.level,
    zone = type(r.groupName) == "string" and r.groupName or nil, zoneKey = r.zone,
    mark = m.mark == "turnin" and "turnin" or "progress", colour = m.colour, levelColour = m.levelColour, markColour = markColour(m),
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
-- Match the same folded text as the tab searches. Only inspect data already on a held card or row.
local function matches(e, needle)
  local holds = NS.HubShelfData.holds
  if holds(needle, e.name) or holds(needle, e.zone) or holds(needle, e.listed) then return true end
  if e.dungeon and holds(needle, e.dungeon.name) then return true end
  local h = e.done and e.handIn
  if h and (holds(needle, h.who) or holds(needle, h.where or h.place)) then return true end
  for _, o in ipairs(e.objectives or {}) do
    if holds(needle, o.text) or (o.place and holds(needle, o.place.text)) then return true end
  end
  return false
end

function HubCardsData.model(state, env, query, searchFolds)
  env = isTable(env) and env or {}
  -- (M1-237) the chips switched off in Settings: the list shows every quest, whatever chip was lit (the chip itself
  -- is kept for when they come back)
  local chip = HubCardsData.show("chips") and chip or "all"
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
    elseif HubCardsData.handInHere(e, zoneKey, env) then
      -- (review S4) ready, and handed in on the zone shown: a card of "Ready to hand in here"
      readyCards[#readyCards + 1] = cardOf(r, env, zoneKey)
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

  -- Tag duplicate titles before searching. Count and regroup the matching rows only, leaving held/cap intact.
  local finding = isTable(D) and isFn(D.needle) and D.needle(query) ~= nil
  if finding then
    readyCards = D.narrow(readyCards, query, matches)
    todoCards = D.narrow(todoCards, query, matches)
    dungeonCards = D.narrow(dungeonCards, query, matches)
    elseAll = D.narrow(elseAll, query, matches)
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

  local f = folds()
  local groupFold = finding and (searchFolds or {}) or f.groups
  local groups = {}
  local function add(g)
    g.title = HubCardsData.TITLES[g.key]
    g.folded = folded(groupFold, g.key, false)
    for _, c in ipairs(g.cards or {}) do c.folded = folded(f.cards, c.quest, f.all == true) end
    groups[#groups + 1] = g
  end
  if chip == "all" and not finding then
    -- Panel.goalRow reads state.zone: with no state, a state of the zone alone (never an error row a goal)
    local goals = goalRowsOf(isTable(state) and state or { zone = zoneKey }, env)
    if #goals > 0 then add({ key = "goals", n = #goals, rows = goals }) end
  end
  if chip ~= "todo" and #readyCards > 0 then add({ key = "ready", n = #readyCards, tone = "good", cards = readyCards }) end
  if chip ~= "done" and #todoCards > 0 then add({ key = "todo", n = #todoCards, cards = todoCards }) end
  if chip ~= "done" and #dungeonCards > 0 then add({ key = "dungeon", n = #dungeonCards, cards = dungeonCards }) end
  -- The rows elsewhere cut by zone, in a stable order: the zone with the most quests first, then by name (then by
  -- key). EVERY zone has its own heading, even with one quest (M1-228: no "Other zones"); each row says the heading
  -- it stands under (`under`), so the drawing does not write that name on the row again.
  -- zoneOf(e) -> key, name, the zone's own key (nil when the heading names no zone Candle can show).
  -- -> zones = { { key, name, zone, n, rows } }, flat = the zones' rows in the zones' order
  local noZone = isTable(V) and V.NO_ZONE or "?"
  local noZoneName = isTable(V) and V.NO_ZONE_NAME or "Zone not known"
  local function byZone(list, zoneOf)
    local byKey, zones = {}, {}
    for _, e in ipairs(list) do
      local key, name, zone = zoneOf(e)
      local z = byKey[key]
      if not z then
        z = { key = key, name = name, zone = zone, n = 0, rows = {} }
        byKey[key] = z
        zones[#zones + 1] = z
      end
      if z.zone == nil then z.zone = zone end
      e.under = z.name
      z.rows[#z.rows + 1] = e
      z.n = z.n + 1
    end
    table.sort(zones, function(a, b)
      if a.n ~= b.n then return a.n > b.n end
      local na, nb = tostring(a.name):lower(), tostring(b.name):lower()
      if na ~= nb then return na < nb end
      return tostring(a.key) < tostring(b.key)
    end)
    local flat = {}
    for _, z in ipairs(zones) do for _, e in ipairs(z.rows) do flat[#flat + 1] = e end end
    return zones, flat
  end
  -- "Ready to hand in, elsewhere": OPEN, one plain row a quest, green as the ready cards (tone "good"), under the
  -- heading of the zone it is handed in (withZone's: the zone of the hand-in's spot, else the zone the log files the
  -- quest under). Under All, and under Done when the chips count every quest.
  -- (review M1) The headings are keyed by the zone's NAME, also for a quest with no hand-in in the data (it stands
  -- under the zone the log files it under): one name, one heading. (It was keyed by the log's zone key then, so
  -- "Snowy Peaks" stood twice: once for the quests handed in there, once for that quest.)
  -- (review S5) A heading's `zone` is the key of the zone it names: the hand-in spot's, else the log's when the
  -- log's zone is the one named.
  local showReadyElse = chip == "all" or (chip == "done" and scopeAll)
  if showReadyElse and #readyElse > 0 then
    local zones, flat = byZone(readyElse, function(e)
      local h = isTable(e.handIn) and e.handIn or nil
      local zn = h and type(h.zone) == "string" and h.zone ~= "" and h.zone or nil
      if zn then
        local at = isTable(h.at) and h.at or nil
        -- (review N1 of round 2) when the spot's map is no Candle zone the heading is named after the log's zone but this key stays the map's; nothing reads it today
        local zk = at and (at.map ~= nil and ("m" .. tostring(at.map)) or (type(at.zone) == "string" and at.zone)) or nil
        if not zk and zn == e.zone then zk = e.zoneKey end
        return "name:" .. zn, zn, zk or nil
      end
      local name = e.zone or noZoneName
      return "name:" .. name, name, e.zoneKey
    end)
    add({ key = "elseReady", n = #flat, tone = "good", rows = flat, zones = zones })
  end
  -- "Still to do, elsewhere": OPEN, one plain row a quest, under the heading of the zone the log files it under.
  -- Under All, and under To do when the chips count all.
  local showTodoElse = chip == "all" or (chip == "todo" and scopeAll)
  if showTodoElse and #todoElse > 0 then
    local zones, flat = byZone(todoElse, function(e) return e.group or e.zoneKey or noZone, e.zone or noZoneName, e.zoneKey end)
    add({ key = "else", n = #flat, rows = flat, zones = zones })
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
  if held == 0 and known then empty = HubCardsData.EMPTY
  elseif finding and known then empty = "No matching quests in this list." end

  return {
    title = HubCardsData.TITLE,
    held = held, cap = cap, partial = partial, count = count, known = known,
    chip = chip, chips = chips, finding = finding,
    allFolded = cards > 0 and folded == cards,
    empty = empty,
    groups = groups,
  }
end
