-- Kobold's Candle: "Your quests", the cards column at the hub's right (slice S06, ticket M1-065, 2026-12-13;
-- notes/hub-cards.md). DRAWING: the game only through type() checks and pcall, as the kit (Skin.lua) does. It fills
-- the slot "side" (notes/hub.md 3.3.2) and draws what NS.HubCardsData.model(state, env) answers (3.3.5): the header
-- ("Your quests", "7 of 40 in your log", "Minimize all"), the three chips, the groups and their cards. The owner saw
-- it in game on 2026-12-14 and asked for much more at a time and for finished against unfinished to read at a
-- glance: the sizes below, the condensed line (a quest elsewhere, a goal, a folded card: ONE look, with the track
-- box on each), the elsewhere quests in two groups with zone headings. The new look is NOT SEEN IN GAME.
--
--   HubCards.create(parent, host [, opts]) -> view     opts.data: a table shaped as NS.HubCardsData (model, setChip,
--                                                       fold, foldGroup, foldAll); tests and scenes hand made-up ones
--     view.frame                       the column (all points on parent)
--     view:Layout(w, h)                the column's size (Hub.rects().side: 410 in the mock-up, far wider on a wide
--                                      screen: past 2 x SIZE.colMin the cards flow into two or more columns)
--     view:Paint([env])                the model read again and drawn; the scroll place is kept
--     view:Scroll(px) / view:ScrollTo(px)      by pixels; the wheel moves SIZE.wheel a notch
--     view:Hidden()                    the tooltip goes
--     view.view                        what the last paint drew (tests read it): items, shown, total, off, cols, ...
--   HubCards.made                      frames this file has made (tests: the pools stay bounded)
--   HubCards.money(copper) "1g 20s"    HubCards.num(n) "6,200"     HubCards.views() the views made
--
-- M1-159: right-click shows QuestSheet's actions, Shift-click links in active chat. A plain title click is
-- host.state:openQuest(id); a place is NS.Hub.showOnMap; the track box (the owner's decision M1-078-D1, line 21, as
-- recommended: kept, on each card; on every condensed line too since 2026-12-14) is NS.Panel.rowClick with shift, the
-- one caller tests/lua/noauto_test.lua allows, inside its OnClick closure (written once: V:newTrackBox). The boxes beside objectives are pictures of a state and take no mouse. Never one text
-- beside another by a guessed width: each sits against another's edge (anchors), and every width that must be
-- known (a title's wrap, an objective's words) is the client's own measure of the text (GetStringWidth /
-- GetStringHeight); only a client that answers nothing falls back to an estimate. Long titles wrap; nothing is cut
-- (an objective's place on the objective's own line is drawn only when it fits whole by the client's measure).
-- Frames come from pools: as many cards as can show at once, whatever the log holds.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubCards = NS.HubCards or {}
NS.HubCards = HubCards

-- The track box on each card: kept by the owner's decision M1-078-D1 (line 21). The ticket's
-- first build and the mock-up have none: false here takes it away, from the cards and from the condensed lines, and
-- nothing else changes (picture hub-cards-no-track).
HubCards.TRACK_BOX = true

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end
local function guard(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then caught(where, err) end
  return ok
end
local function say(text) if type(text) == "string" and text ~= "" and isFn(NS.print) then pcall(NS.print, text) end end

-- Sizes. The mock-up's (hub-a-spec.md part 12) until the owner saw the column in game on 2026-12-14 ("the font is a
-- little too big for the quests in the zone ... I'd like to see a lot more at a time"; "I actually really like the
-- condensed view of the quests"). Now: the header 58 high (72), a group heading 21 (26), a card's title Friz 14 (17)
-- on a 17 line (20), its other lines Arial Narrow 12 on 14, an objective's place on the objective's own line when
-- both fit it; a CONDENSED LINE (a quest elsewhere, a goal, a folded card: one look) 19 high (22).
-- (M1-236, the small text in Expressway a point smaller: its lowercase and digits are wider than Arial Narrow's, so
-- a name, a place and a reward that fitted the owner's column were newly cut or said shorter. To keep them: the gaps
-- beside the small text are tighter (cutGap 8 -> 5, lvGap 5 -> 4, lineChipGap 6 -> 5, badgePadX 5 -> 4, placeGap
-- 10 -> 6, countGap 8 -> 6, titleGap 6 -> 4) and an objective's bar is 32 long (40). Which text each one keeps, and
-- the check that fails without it: notes/small-face.md, tests/lua/hub_type_scenes.lua's Scenes.FIT.)
HubCards.SIZE = {
  head = 58, countLine = 15, padX = 10, headTop = 7, chipsTop = 31, chipGap = 6, chipPadX = 8, chipPadY = 3,
  listTop = 4, listBottom = 8,
  groupH = 21, zoneH = 18, cardPadX = 6, cardPadY = 4, gap = 4, edge = 3,
  fold = 14, mark = 15, indent = 16, markGap = 5, titleGap = 4, titleLine = 17,
  reward = 14, lineGap = 0, objGap = 1, box = 10, tick = 12, boxGap = 6, bar = 32, barH = 5, barGap = 6, countGap = 6,
  zoneRule = 5,                                    -- a zone heading's hairline: this far above its texts' foot (whole pixels)
  placeGap = 6, handGap = 5,                       -- after an objective's words before its place on the same line; after "Hand in to"
  chainIcon = 16, chainGap = 3, badgePadX = 4, clusterGap = 5, trackBox = 12, trackW = 20, trackH = 18,
  chainPip = 5, chainPipGap = 2, chainPips = 6,    -- (M1-228) the "steps" chain mark: a square a quest, up to this many
  lvGap = 4,                                       -- (M1-102) between a name (or its tag) and its levels
  kindIcon = 14, kindGap = 4,                      -- a dungeon quest's kind symbol before its name (2026-12-14)
  -- a condensed line: its height, its text's top, its mark; the gaps before the DONE chip and the track box, the
  -- room at its right end. Its mark stands where an open card's does (edge + cardPadX + indent), the fold arrow of a
  -- folded card where an open card's is: an arrow pressed stays under the pointer.
  rowH = 19, rowPad = 1.5, rowMark = 14, rowGap = 0, lineMarkGap = 5, lineChipGap = 5, infoGap = 7, lineRight = 3,
  noteGap = 4,
  -- (M1-095) a ONE-LINE row elsewhere: its mark this far right of the strip (out at the left margin), the gap
  -- between the name, the place and the rest, the least room a place is drawn in (less: it is in the tooltip only)
  cutMarkX = 3, cutGap = 5, placeMin = 60,
  tailGap = 4, baseMin = 24,                       -- a same-named quest's tag after its cut name; the least name before it
  colMin = 360, colGap = 10, scrollW = 3, wheel = 48, thumbMin = 24,
}
-- The faces: the kit's roles at our sizes (no role is added). Serif = Friz Quadrata, sans = Arial Narrow.
HubCards.FONT = {
  title = { "title", 18 }, count = { "line", 12 }, chip = { "chip", 12 }, group = { "small", 11 }, zone = { "line", 12 },
  name = { "title", 14 }, reward = { "body", 12 }, amount = { "body", 14 }, faction = { "line", 12 }, words = { "pgBody", 12 }, place = { "line", 12 },
  num = { "pgBody", 12 }, chain = { "chain", 12 }, done = { "chain", 10 }, note = { "pgBody", 13 },
  row = { "pgBody", 13 }, rowInfo = { "line", 12 }, hand = { "line", 12 },
  compact = { "line", 11 },
  cardLv = { "num", 14 }, lv = { "line", 11 },     -- leading card level, compact row level and clock
}
-- One-off colours of the mock-up's code (not palette variables there either; hub-a-spec.md part 12): the ready card
HubCards.ONE = { readyFill = { 0.110, 0.165, 0.114 }, readyEdge = { 0.184, 0.420, 0.227 }, doneText = { 0.024, 0.129, 0.043 } }
-- (M1-243) The owner's mix (M3-037, prototype ds-hub, mix.js): the quest side is a lit panel and its quests are cards on
-- it. The colours drawn there, one place: the column's ground with its top lit (the lit colour fading into the ground
-- over litH), a card's ground with its own lit top, its edge, a soft shadow round it (two rings outside its edge, each
-- a black of this strength), the chosen chip's lit fill. A ready card keeps its green ground and edge (a state).
local function hexOf(s) return { tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255 } end
HubCards.LOOK = {
  ground = hexOf("2a221b"), groundLit = hexOf("352b21"), litH = 48,
  card = hexOf("332a20"), cardLit = hexOf("3d3226"), cardEdge = hexOf("5a4a30"),
  shadow = { 0.30, 0.12 },
  chipLit = hexOf("3f311f"),
  fade = "Interface\\AddOns\\KoboldsCandle\\Art\\fade.tga",    -- white, its alpha 1 at the top to 0 at the foot
}
-- Our words. The owner has not read them (handed back with the slice).
HubCards.WORDS = {
  count = "%s of %s in your log", countNoCap = "%s in your log",
  minimize = "Minimize all", open = "Open all",
  empty = "Your quest log is empty.",
  emptyMore = "Quests you can take are on the map and in \"All quests\".",
  noneHere = "None of your quests is in this zone.",
  allFolded = "Every group is folded: press a heading to open it.",
  handIn = "Hand in to", done = "DONE", failed = "Failed", reputation = "reputation", ready = "Ready to hand in",
  progressTip = "%d of %d objectives finished",
  chainTip = "Quest chain \194\183 Part %d of %d",
  chainPart = "Part %s",                           -- the chain mark in words: "Part 3/4"
  nameTip = "Open this quest at the side", placeTip = "Show this place on our map", pageTip = "Open its page",
  foldTip = "Fold this card to its first line", openTip = "Open this card",
}

-- (M1-228, the owner in game 2026-12-15: "it is kinda hard to tell what the quest chain icon means at first glance it
-- might need to be reworked a little especially in this narrow view") The chain mark's look, ONE word to change:
--   "link"   a link picture and "3/4" ("Part 3/4" when the client refuses the picture). The look built: the owner
--            on the picture of the three, 2026-12-16: "Go with B but can we make the chain a bit thinner on the
--            links" (the stroke of Art/chain.tga: tools/make_art.py, CHAIN_STROKE);
--   "part"   the words "Part 3/4", small and gold (no wider than the room the link takes);
--   "steps"  a small square a quest of the chain, gold up to this one (a chain longer than SIZE.chainPips: "part").
-- The hover says it in full in all three ("Quest chain . Part 3 of 4"). Pictures of the three: notes/hub-cards.md.
HubCards.CHAIN_STYLE = "link"
HubCards.CHAIN_DIM = 0.3                           -- "steps": how strong a square of a quest still to come is

-- (M1-237, the owner 2026-12-17: "its too noisy ... we want to settings be able to disable each elemeent on the cards
-- on the right") Every element of the column has a switch in Settings; the answers are HubCardsData's (saved; its
-- SHOW_GROUPS is the list). A switch off: the element is not planned and not drawn, and its room goes to its
-- neighbours (no gap, dot or bracket left). What a switch takes off the card is in the name's hover
-- (HubCards.cardTip, HubCards.lineTip). With EVERY switch on and what a quest gives shown on every quest (the quick
-- start "Everything") nothing below takes another path than before the ticket.
-- (M1-240) That is no longer how the column starts: out of the box ten switches are off and what a quest gives is
-- kept to the ready quests (HubCardsData.START_OFF, START_REWARDS), so anyOff() below is TRUE from the first paint.
-- With anything off, a one-line row's and an open card's name is promised the width it had "as if nothing were
-- off" (V:planCut, V:planCard). That used to cost a second plan of every row at every paint (about 1 ms of the
-- 4 ms a paint of a 31-quest log took on the tests' stand-in). It no longer does: a quest is planned for real
-- first, and the plan "as if nothing were off" is made only when its promise could change that plan (a name the
-- plan cut, or left whole by a hair). A name that stands whole with room to spare is planned ONCE, as at
-- "Everything". notes/hub-cards.md "The quiet start"; tests/lua/hubplan_mock.lua. Not measured in game.
-- sw(key) -> true | false, read when asked (a reset replaces the saved table). notes/hub-cards.md "The switches".
-- asOn: while true every switch reads on and what a quest gives is shown on every quest. V:planCut and V:planCard
-- set it for one plan of a row "as it was drawn before any switch", to learn the room the row's name had (see there).
local asOn = false
local function sw(key)
  if asOn then return true end
  local D = NS.HubCardsData
  if isTable(D) and isFn(D.show) then return D.show(key) ~= false end
  return true
end
HubCards.shows = sw
-- is anything switched off at all (a switch, or what a quest gives kept to the ready quests)? Out of the box: yes
-- (M1-240). Only with nothing off does no code below take a path it did not take before M1-237.
local function anyOff()
  if asOn then return false end
  local D = NS.HubCardsData
  if isTable(D) and isFn(D.anyOff) then return D.anyOff() == true end
  return false
end
-- is what a quest gives shown on this quest? "Shown on: Ready ones only" keeps it to the quests ready to hand in
local function givesOn(e)
  if asOn then return true end
  local D = NS.HubCardsData
  if isTable(D) and isFn(D.rewards) and D.rewards() == "ready" then return isTable(e) and e.done == true end
  return true
end
-- the track box on the cards and the lines of this column (the shelf's rows have their own)
local function trackBoxOn() return HubCards.TRACK_BOX == true and sw("track") end
-- (M1-243) the quest colours (the settings "Name colour" and "Level colour", HubCardsData): the colour KEY a quest's
-- name and its level are drawn in. Without the logic file: the key as it comes (the look before the ticket).
function HubCards.nameKey(key)
  local D = NS.HubCardsData
  if isTable(D) and isFn(D.nameKey) then return D.nameKey(key) end
  return key or "yellow"
end
function HubCards.levelKey(key)
  local D = NS.HubCardsData
  if isTable(D) and isFn(D.levelKey) then return D.levelKey(key) end
  return key or "yellow"
end

HubCards.made = 0
local function frame(kind, parent)
  HubCards.made = HubCards.made + 1
  return CreateFrame(kind, nil, parent)
end

---------------------------------------------------------------------------------------------------------------
-- Words and numbers (no game call)
---------------------------------------------------------------------------------------------------------------

function HubCards.num(n)
  n = tonumber(n)
  if not n then return "" end
  local neg = n < 0
  local s = tostring(floor(math.abs(n) + 0.5))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  if out:sub(1, 1) == "," then out = out:sub(2) end
  return (neg and "-" or "") .. out
end

-- copper -> "1g 20s", "95s", "30c" (the parts that are not 0); "" for nothing
function HubCards.money(c)
  c = tonumber(c)
  if not c or c <= 0 then return "" end
  return Skin().coins(floor(c + 0.5))
end

local function hexOf(c)
  local function h(v) return string.format("%02x", max(0, min(255, floor((tonumber(v) or 0) * 255 + 0.5)))) end
  return "ff" .. h(c[1]) .. h(c[2]) .. h(c[3])
end
local function ink(text, c) return "|c" .. hexOf(c) .. text .. "|r" end

-- The model's xpText when available, the plain amount otherwise. Empty for none.
function HubCards.xpWords(e)
  if not isTable(e) then return "" end
  if type(e.xpText) == "string" then return e.xpText end
  local xp = tonumber(e.xp)
  if not xp or xp <= 0 then return "" end
  return HubCards.num(xp) .. " xp"
end

-- A dungeon quest's words (the model's `dungeon.words`, Model.dungeonWords): "City of Dalaran (dungeon)"; nil else
function HubCards.dungeonWords(e)
  local d = isTable(e) and isTable(e.dungeon) and e.dungeon or nil
  if not d then return nil end
  if type(d.words) == "string" and d.words ~= "" then return d.words end
  return type(d.name) == "string" and d.name or nil
end
-- the kind symbol's key (Skin.kind): "kind:dungeon" | "kind:raid" | nil
function HubCards.kindKey(e)
  -- (M1-102) the model's kinds (HubShelfData.kindsOf, the shelf's own reading): the first one's symbol
  if isTable(e) and isTable(e.kinds) and isTable(e.kinds[1]) and type(e.kinds[1].key) == "string" then
    return "kind:" .. e.kinds[1].key
  end
  local d = isTable(e) and isTable(e.dungeon) and e.dungeon or nil
  if not d then return nil end
  return d.kind == "raid" and "kind:raid" or "kind:dungeon"
end

-- "6,200 xp · 1g 20s" as ONE string (each part in its own colour); "" when there is nothing to say. e: a card or a
-- row. "Failed" (red) first on a failed quest; with no experience, "reputation" (dim) when the model says the reward
-- is reputation (`reputation = true`: HubCardsData, the shelf's own reading, S11), as the mock-up.
function HubCards.rewardText(e, drop)
  local C = Skin().C
  local parts = {}
  if isTable(e) and e.failed then parts[#parts + 1] = ink(HubCards.WORDS.failed, Skin().colour("red")) end
  -- a dungeon quest (Model.dungeonOf) none of whose objective lines says it: "City of Dalaran (dungeon)" first
  local dw = HubCards.dungeonWords(e)
  if dw and isTable(e.objectives) then
    for _, o in ipairs(e.objectives) do if isTable(o.place) and o.place.dungeon then dw = nil break end end
  end
  if dw then parts[#parts + 1] = ink(dw, C.hubDim) end
  if drop ~= "gives" then HubCards.gives(HubCards.givesFor(HubCards.given(e), drop), parts) end
  return table.concat(parts, ink(" \194\183 ", C.hubFaint))
end

-- (M1-237) What a quest gives as the column DRAWS it: the same card or row with what Settings switched off left out.
-- Reputation, Experience, Money: each its own switch; "Faction's name" off says the amounts alone ("250 rep", the
-- model's repShort); "Shown on: Ready ones only" leaves all of it out of a quest that is not ready. With nothing
-- switched off this is `e` itself (the path before the ticket). Never used for a hover: the hover says everything.
function HubCards.given(e)
  if not isTable(e) then return e end
  local any = givesOn(e)
  local rep, xp, money, faction = any and sw("rep"), any and sw("xp"), any and sw("money"), sw("faction")
  if rep and xp and money and faction then return e end
  local g = {}
  for k, v in pairs(e) do g[k] = v end
  if not xp then g.xp, g.xpText = nil, nil end
  if not money then g.money = nil end
  if not rep then
    g.repText, g.repShort, g.reps, g.changes, g.reputation = nil, nil, nil, nil, nil
  elseif not faction then
    local short = HubCards.repShort(e)
    g.repText, g.repShort, g.reps, g.changes = short, short, nil, nil
  end
  return g
end

-- Measure the full set before deciding whether the labels fit. The model supplies each named change separately,
-- including losses and fractions, already sorted and formatted by HubCardsData.reps.
function HubCards.rewardPlan(e, room, measure)
  local slots, x, y, height = {}, 0, 0, 0
  local function put(value, name)
    if value == "" then return end
    local w = ceil(measure(name and "amount" or "reward", value)) + 3
    if name then w = max(w, ceil(measure("faction", name)) + 3) end
    w = min(w, room)
    if x > 0 and x + w > room then y, x, height = y + height, 0, 0 end
    slots[#slots+1] = { amount = value, name = name, x = x, y = y, w = w }
    x, height = x + w + 6, max(height, name and Skin().rewardHeight or 17)
  end
  put(HubCards.rewardText(e, "gives"))
  for i, entry in ipairs(e.reps or {}) do
    local change = e.changes and e.changes[i]
    local amount, name
    if change then amount, name = change.amountText, change.name
    else amount, name = entry:match("^([%d.,%-]+) (.+)$") end
    if amount then put((amount:sub(1,1) == "-" and "" or "+") .. amount, name) end
  end
  local parts = HubCards.gives({ xp = e.xp, xpText = e.xpText, money = e.money })
  for _, text in ipairs(parts) do put(text) end
  return slots, y + height
end

-- What a line short of room keeps of what a quest gives. drop: nil (all), "rep" (the faction's name off: "250 rep",
-- the money and the experience kept), "money" (no money, the faction named), "short" (no money, "250 rep"), "noxp"
-- (no money, no experience, "250 rep"), "gives" (nothing). The reputation's amount stays to the end. Which of them
-- a one-line row uses, and in what order: HubCards.DROP_ORDER (V:planCut). -> a table for gives
function HubCards.givesFor(e, drop)
  if not isTable(e) or drop == nil then return e end
  if drop == "gives" then return {} end
  local amounts = drop == "rep" or drop == "short" or drop == "noxp"
  return { xp = drop ~= "noxp" and e.xp or nil, xpText = drop ~= "noxp" and e.xpText or nil,
    reputation = drop ~= "noxp" and e.reputation or nil,
    money = drop == "rep" and e.money or nil,
    repText = amounts and HubCards.repShort(e) or e.repText }
end

-- The model's reputation words ("250 Undercity", "250 Undercity +2"), empty for none.
function HubCards.repWords(e)
  if isTable(e) and type(e.repText) == "string" and e.repText ~= "" then return e.repText end
  return ""
end

-- The reputation's short form for a one-line row short of room (M1-095): the amount alone, "250 rep" ("250 rep +2"),
-- the factions in the name's tooltip; nil for none
HubCards.WORDS.rep = "rep"
function HubCards.repShort(e)
  if isTable(e) and type(e.repShort) == "string" and e.repShort ~= "" then return e.repShort end   -- the model's
  local t = HubCards.repWords(e)
  if t == "" then return nil end
  local n = t:match("^(%-?[%d,]+%.?%d*)")
  if not n then return t end
  local more = t:match("( %.%.%.)$") or t:match("( %+%d+)$") or ""    -- further factions: the model's dots
  return n .. " " .. HubCards.WORDS.rep .. more
end

-- What a quest gives, each in its colour, added to `parts`: the experience, the money, the reputation (the owner,
-- 2026-12-14: "show rep next to gold/xp"). With no experience and no reputation words, "reputation" (dim) when the
-- model says the reward is reputation (`reputation = true`, the shelf's reading). -> parts
function HubCards.gives(e, parts)
  local C = Skin().C
  parts = parts or {}
  if not isTable(e) then return parts end
  local rep = HubCards.repWords(e)
  if rep ~= "" then parts[#parts + 1] = ink(rep, Skin().rewardColour(rep:sub(1,1) == "-" and "loss" or "rep")) end
  local xpw = HubCards.xpWords(e)
  if xpw ~= "" then parts[#parts + 1] = ink(xpw, C.hubXp)
  elseif rep == "" and e.reputation == true then parts[#parts + 1] = ink(HubCards.WORDS.reputation, C.hubDim) end
  local m = HubCards.money(e.money)
  if m ~= "" then parts[#parts + 1] = ink(m, C.hubGold) end
  return parts
end

-- "2/5": a quest's objectives finished, of all (the model's `progress = { done, of }`); nil when it has none to count
function HubCards.progressText(e)
  local pr = isTable(e) and isTable(e.progress) and e.progress or nil
  local d, n = pr and tonumber(pr.done), pr and tonumber(pr.of)
  if not (d and n and n > 0) then return nil end
  return tostring(d) .. "/" .. tostring(n)
end

-- Where a ready quest is handed in, in words: the model's `where` (a row elsewhere: "Ashenvale, Zoram'gar Outpost",
-- M1-095), else the hand-in's place, else the quest's zone, else who takes it
function HubCards.handWhere(e)
  local h = isTable(e) and isTable(e.handIn) and e.handIn or nil
  if h and type(h.where) == "string" and h.where ~= "" then return h.where end
  if h and type(h.place) == "string" and h.place ~= "" then return h.place end
  if isTable(e) and type(e.zone) == "string" and e.zone ~= "" then return e.zone end
  if h and type(h.who) == "string" and h.who ~= "" then return h.who end
  return nil
end

-- (M1-228) A row elsewhere stands under a zone's heading (the model's `under`, the heading's name): its place is
-- what the heading does not say already. A ready quest: the place IN that zone where it is handed in ("Camp
-- Gev'rek"; none when the place is the zone itself or is not known); one still to do: its dungeon's name. Never the
-- heading's own name again. A row under no heading (a made-up row): where it is handed in, zone and place.
-- -> the place in words | nil
function HubCards.rowPlace(e)
  if not isTable(e) then return nil end
  local under = type(e.under) == "string" and e.under ~= "" and e.under or nil
  local place = nil
  if e.done == true then
    if under then
      local h = isTable(e.handIn) and e.handIn or nil
      place = h and type(h.place) == "string" and h.place ~= "" and h.place or nil
    else
      place = HubCards.handWhere(e)
    end
  else
    local dg = isTable(e.dungeon) and e.dungeon or nil
    if dg then place = tostring(dg.name) end
  end
  if place and place == under then place = nil end
  -- (M1-237) "Place on a one-line row" switched off: the place in the zone (or the dungeon) is not said
  if not sw("place") then place = nil end
  -- (M1-237) "Zone names" switched off: no heading stands over the row, so the row says its zone itself, the place
  -- in it after it ("Ashenvale, Zoram'gar Outpost"). The zone stays with "Place on a one-line row" off too (Bare):
  -- it is what the missing heading said, and a row never stands with its zone said nowhere on the card
  if under and not sw("zname") then return place and (under .. ", " .. place) or under end
  return place
end

-- A condensed line's right-hand words, ONE string (each part in its own colour). e: a goal row or a folded card
-- (the rows elsewhere are one-line rows: HubCards.lineParts). A goal row: its own line (notInGame's label first: the
-- player chose it by name, notes/hub-cards-data.md). A failed quest says "Failed" (red). A ready quest: where it is
-- handed in. One still to do: how far it is ("2/5"), then its dungeon (M1-239: the count before the place).
-- Then the experience (or "reputation") and the money; not these two when `short` (the plan asks for the short
-- words when a name does not fit its line beside them all: the reward is then in the name's tooltip).
function HubCards.lineInfo(e, short)
  local C = Skin().C
  local parts = {}
  if not isTable(e) then return "" end
  if type(e.notInGame) == "string" and e.notInGame ~= "" then parts[#parts + 1] = ink(e.notInGame, Skin().colour("red")) end
  if type(e.line) == "string" and e.line ~= "" then parts[#parts + 1] = ink(e.line, C.hubDim) end
  if e.failed then parts[#parts + 1] = ink(HubCards.WORDS.failed, Skin().colour("red")) end
  -- (M1-237) "Place on a one-line row" and "Progress on one-line rows" off: the part is not said (it is in the hover)
  local placeOn = sw("place")
  if e.done == true then
    local where = placeOn and HubCards.handWhere(e) or nil
    if where then parts[#parts + 1] = ink(where, C.hubDim) end
  else
    -- (M1-239) how far it is comes BEFORE where it is, as on an open card's objective lines: "0/4 · Scholomance"
    local pr = sw("prog") and HubCards.progressText(e) or nil
    if pr then parts[#parts + 1] = ink(pr, (tonumber(e.progress.done) or 0) > 0 and C.hubText or C.hubDim) end
    -- a dungeon quest still to do says its dungeon as its place, in place of the zone (the zone headings name where
    -- it is handed in; the owner in game, 2026-12-14: "this also isn't showing as a dungeon quest like it should")
    local dg = placeOn and isTable(e.dungeon) and e.dungeon or nil
    if dg then parts[#parts + 1] = ink(tostring(dg.name), C.hubDim) end
  end
  if not short then HubCards.gives(HubCards.given(e), parts) end
  return table.concat(parts, ink(" \194\183 ", C.hubFaint))
end
HubCards.rowInfo = HubCards.lineInfo               -- the name it had until 2026-12-14

-- A ONE-LINE row's words in two (M1-095, the rows elsewhere): `place`, where it is (HubCards.rowPlace: under its
-- zone's heading a ready quest says the place in that zone where it is handed in, "Zoram'gar Outpost"; one still to
-- do its dungeon), and `info`, the rest (a goal's words, "Failed", how far, then what it gives: reputation,
-- experience, money: the SAME for a ready row and one still to do, M1-228). `drop`: as HubCards.givesFor ("money",
-- "short", "noxp", "gives"; each left out is in the tooltip).
-- (M1-239) The rest in its two halves as well: `head`, the quest's state ("Failed", how far it is), and `gives`,
-- what it gives. On the line the state stands BEFORE the place ("0/4 · Scholomance · 250 rep · 220 xp": the count,
-- then where, as on an open card's objective lines); `info` is the two joined, what a row with no place draws.
-- -> place ("" none), info ("" none), head ("" none), gives ("" none), each ONE string in its colours
function HubCards.lineParts(e, drop)
  local C = Skin().C
  if not isTable(e) then return "", "", "", "" end
  local parts = {}
  if type(e.notInGame) == "string" and e.notInGame ~= "" then parts[#parts + 1] = ink(e.notInGame, Skin().colour("red")) end
  if type(e.line) == "string" and e.line ~= "" then parts[#parts + 1] = ink(e.line, C.hubDim) end
  if e.failed then parts[#parts + 1] = ink(HubCards.WORDS.failed, Skin().colour("red")) end
  local place = HubCards.rowPlace(e)                              -- (M1-237) the switches "place" and "zname": there
  if e.done ~= true then
    local pr = sw("prog") and HubCards.progressText(e) or nil      -- (M1-237) "Progress on one-line rows"
    if pr then parts[#parts + 1] = ink(pr, (tonumber(e.progress.done) or 0) > 0 and C.hubText or C.hubDim) end
  end
  local dot = ink(" \194\183 ", C.hubFaint)
  local head = table.concat(parts, dot)
  local n = #parts
  if drop ~= "gives" then HubCards.gives(HubCards.givesFor(HubCards.given(e), drop), parts) end
  local gives = table.concat(parts, dot, n + 1)
  return place and ink(place, C.hubDim) or "", table.concat(parts, dot), head, gives
end
HubCards.SEP = " \194\183 "

local function chainOf(card)
  local ch = card and card.chain
  if isTable(ch) and tonumber(ch.at) and tonumber(ch.of) then return tonumber(ch.at), tonumber(ch.of) end
end

local function chainTip(card)
  local at, of = chainOf(card)
  if at then return { text = HubCards.WORDS.chainTip:format(at, of), colour = Skin().C.hubGold } end
end

-- A condensed line's tooltip (on its name): the name, what the figures at its right mean in words, how to open it
function HubCards.lineTip(e)
  local C, W = Skin().C, HubCards.WORDS
  if not isTable(e) then return {} end
  local rows = { { text = tostring(e.name or ""), colour = C.hubGold } }
  if e.failed then rows[#rows + 1] = { text = W.failed, colour = Skin().colour("red") } end
  if e.done == true then
    local h = isTable(e.handIn) and e.handIn or nil
    local where = h and ((type(h.where) == "string" and h.where ~= "" and h.where) or (type(h.place) == "string" and h.place ~= "" and h.place)) or nil
    if h and type(h.who) == "string" and h.who ~= "" then
      rows[#rows + 1] = { text = W.handIn .. " " .. h.who .. (where and (", " .. where) or ""), colour = C.hubGreen }
    else
      rows[#rows + 1] = { text = W.ready, colour = C.hubGreen }
    end
  elseif isTable(e.progress) and HubCards.progressText(e) then
    rows[#rows + 1] = { text = W.progressTip:format(tonumber(e.progress.done) or 0, tonumber(e.progress.of) or 0), colour = C.hubText }
  end
  local hz = e.done == true and isTable(e.handIn) and e.handIn.zone or nil
  if type(e.zoneKey) == "string" and type(e.zone) == "string" and e.zone ~= "" and e.zone ~= hz then rows[#rows + 1] = { text = e.zone, colour = C.hubDim } end
  HubCards.levelKindTip(e, rows)
  local dw = not isTable(e.kinds) and HubCards.dungeonWords(e) or nil
  if dw then rows[#rows + 1] = { text = "In " .. dw, colour = C.hubDim } end
  -- what it gives (the line itself leaves some out when the name needs the room): experience and money, then every
  -- faction's reputation on a line of its own (M1-089: "all in the tooltip")
  local gives = HubCards.gives({ xp = e.xp, xpText = e.xpText, money = e.money, reputation = isTable(e.reps) and #e.reps > 0 and nil or e.reputation })
  if #gives > 0 then rows[#rows + 1] = { text = table.concat(gives, ink(" \194\183 ", C.hubFaint)), colour = C.hubText } end
  if isTable(e.reps) and #e.reps > 0 then
    for _, t in ipairs(e.reps) do rows[#rows + 1] = { text = tostring(t) .. " reputation", colour = Skin().rewardColour(t:sub(1,1) == "-" and "loss" or "rep") } end
  elseif HubCards.repWords(e) ~= "" then
    rows[#rows + 1] = { text = HubCards.repWords(e) .. " reputation", colour = C.hubText }
  end
  rows[#rows + 1] = { text = W.nameTip, colour = C.hubText }
  return rows
end

-- (M1-102) the level in words and the kinds, added to a tooltip's rows: "Level 33, lowest level 28" (the shelf's
-- words), then each kind ("PvP quest", "Dungeon quest: Scarlet Monastery"). -> rows
function HubCards.levelKindTip(e, rows)
  local C = Skin().C
  if not isTable(e) then return rows end
  local S = NS.HubShelfData                        -- the shelf's wording (ONE: "Level: all" as the row draws "all")
  local words = isTable(S) and isFn(S.levelTipWords) and S.levelTipWords(e.level, e.minLevel) or nil
  if words then rows[#rows + 1] = { text = words, colour = C.hubDim } end
  for _, k in ipairs(isTable(e.kinds) and e.kinds or {}) do
    if isTable(k) then
      rows[#rows + 1] = { text = tostring(k.tip or k.key), colour = C.hubText }
      if type(k.why) == "string" then rows[#rows + 1] = { text = k.why, colour = C.hubDim } end
    end
  end
  local chain = chainTip(e)
  if chain then rows[#rows + 1] = chain end
  return rows
end

-- The quest level in its difficulty colour, optionally followed by " · min 28" dim
-- (HubShelfData.levelWords' own words, carried by the model); `short`: the level alone (a one-line row). "" for none.
HubCards.LV_SEP = " \194\183 "
function HubCards.levelText(e, short)
  if not isTable(e) then return "" end
  local C = Skin().C
  local lv = type(e.lvText) == "string" and e.lvText ~= "" and e.lvText or nil
  local mn = not short and type(e.minText) == "string" and e.minText ~= "" and e.minText or nil
  local out = lv and ink(lv, Skin().questLevelColour(HubCards.levelKey(e.levelColour or e.colour))) or ""
  if mn then out = out .. (lv and ink(HubCards.LV_SEP, C.hubFaint) or "") .. ink(mn, C.hubDim) end
  return out
end

-- An open card's name tooltip: the name, every faction's reputation (M1-089: several on the card's line show the
-- biggest and "..."), how to open it
function HubCards.cardTip(c)
  local C = Skin().C
  local rows = { { text = tostring(isTable(c) and c.name or ""), colour = C.hubGold } }
  HubCards.levelKindTip(c, rows)
  if isTable(c) and isTable(c.reps) then
    for _, t in ipairs(c.reps) do rows[#rows + 1] = { text = tostring(t) .. " reputation", colour = Skin().rewardColour(t:sub(1,1) == "-" and "loss" or "rep") } end
  end
  if isTable(c) then
    if c.failed then rows[#rows + 1] = { text = HubCards.WORDS.failed, colour = Skin().colour("red") } end
    if not c.kinds and HubCards.dungeonWords(c) then rows[#rows + 1] = { text = HubCards.dungeonWords(c), colour = C.hubDim } end
    local other = HubCards.gives({ xp = c.xp, xpText = c.xpText, money = c.money })
    if #other > 0 then rows[#rows + 1] = { text = table.concat(other, "   "), colour = C.hubText } end
  end
  if isTable(c) and not c.done then
    for _, o in ipairs(c.objectives or {}) do
      if o.text then
        -- (M1-237) a count the card no longer shows ("Counts" off, or a finished objective not listed) is said here
        local n = isTable(o) and (not sw("ocount") or (o.done == true and not sw("objdone"))) and HubCards.countOf(o) or ""
        rows[#rows + 1] = { text = o.text .. (n ~= "" and ("  " .. n) or ""), colour = C.hubText }
      end
    end
  end
  -- (M1-237) "Hand-in line" off: who takes the quest and where, as a one-line row's hover says it
  if isTable(c) and c.done == true and not sw("handin") then
    local h = isTable(c.handIn) and c.handIn or nil
    local where = h and ((type(h.place) == "string" and h.place ~= "" and h.place) or (type(h.where) == "string" and h.where ~= "" and h.where)) or nil
    if h and type(h.who) == "string" and h.who ~= "" then
      rows[#rows + 1] = { text = HubCards.WORDS.handIn .. " " .. h.who .. (where and (", " .. where) or ""), colour = C.hubGreen }
    end
  end
  rows[#rows + 1] = { text = HubCards.WORDS.nameTip, colour = C.hubText }
  return rows
end

-- (M1-231, the owner in game 2026-12-16, looking at "Still to do here": "get rid of the ! and the icon that it turns
-- to in general. (keep ? for finished is fine)") What stands before a quest's name. A held quest READY to hand in
-- keeps its "?". A held quest STILL TO DO has nothing there: no "!", no grey "?" of the map, no flag with its letter;
-- its name starts where the mark stood (the plans give it that room), on open cards, folded cards and one-line rows,
-- here and elsewhere. A goal row (a quest NOT held: "!" it can be taken, a padlock not yet) keeps its own mark: there
-- the mark says what the name does not. -> true when the slot before the name is drawn
function HubCards.marked(e)
  if not isTable(e) then return false end
  if e.done == true or e.mark == "turnin" then return sw("qmark") end   -- (M1-237) "? when ready"
  return type(e.mark) == "string" and e.mark ~= "progress"
end

-- The mark of a quest that has one (HubCards.marked): a ready one's "?" ("turnin"), in the model's markColour
-- (Panel.iconColour: yellow whatever the difficulty, the owner's P2-043); the NAME keeps the difficulty colour. Any
-- other mark (a goal's) as it is.
function HubCards.markOf(e, ready)
  local mark = (isTable(e) and type(e.mark) == "string") and e.mark or (ready and "turnin" or "progress")
  local colour = isTable(e) and e.colour or nil
  local held = (isTable(e) and type(e.markColour) == "string") and e.markColour or nil
  return mark, held or Skin().heldColour(mark, colour or "yellow")
end

function HubCards.countText(held, cap)
  held, cap = tonumber(held) or 0, tonumber(cap)
  if cap and cap > 0 then return HubCards.WORDS.count:format(held, cap) end
  return HubCards.WORDS.countNoCap:format(held)
end

-- The groups drawn: the model's, as it hands them (HubCardsData already keeps only what the chip shows: under Done
-- the ready cards AND the ready rows elsewhere, notes/hub-cards-data.md)
function HubCards.shownGroups(model)
  local out = {}
  if not isTable(model) or not isTable(model.groups) then return out end
  for _, g in ipairs(model.groups) do if isTable(g) then out[#out + 1] = g end end
  return out
end

-- Columns of cards in a column this wide: one up to twice SIZE.colMin, then as many as fit (never narrower than
-- colMin). -> n, the width of one
function HubCards.columns(innerW)
  local Z = HubCards.SIZE
  local n = max(1, floor((innerW + Z.colGap) / (Z.colMin + Z.colGap)))
  return n, (innerW - (n - 1) * Z.colGap) / n
end

---------------------------------------------------------------------------------------------------------------
-- Measuring a text: the client's own measure (GetStringWidth, GetStringHeight on a font string of the same face
-- given the width). A client that answers nothing (the plain test stand-in) gets an estimate: say it, never trust it.
---------------------------------------------------------------------------------------------------------------

-- The estimate a client that answers nothing gets: generous on purpose (a wider face than ours must still fit):
-- 0.6 em a letter, the words laid line by line at the width, one line more than that (review S06 SF2)
local EST = 0.6
local function plainOf(text)
  return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\128-\191]", ""))
end
local function estWidth(text, role, size)
  local K = Skin()
  local face = K.faceOf(role) or K.FACES.body
  return #plainOf(text) * (size or face[2]) * EST
end
local function estLines(text, role, size, width)
  local per = (size or 12) * EST
  local lines, used = 1, 0
  for word in plainOf(text):gmatch("%S+") do
    local wd = #word * per
    if used > 0 and used + per + wd > width then lines, used = lines + 1, wd
    else used = used + (used > 0 and per or 0) + wd end
  end
  return lines + 1
end

local CACHE_MAX = 4000            -- measures kept between paints (a repaint measures only the strings that changed)
local function newMeasurer(v)
  local m = { w = {}, h = {}, estimated = 0, cacheW = {}, cacheH = {}, kept = 0, asked = 0 }
  local f = frame("Frame", v.frame)
  call(f, "SetSize", 1, 1)
  call(f, "SetPoint", "TOPLEFT", v.frame, "TOPLEFT", 0, 0)
  call(f, "Hide")
  m.f = f
  local function fsFor(store, key, wrap)
    local fs = store[key]
    if fs then return fs end
    fs = f:CreateFontString(nil, "OVERLAY")
    local font = HubCards.FONT[key]
    Skin().font(fs, font[1], font[2])
    call(fs, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
    call(fs, "SetJustifyH", "LEFT")
    call(fs, "SetJustifyV", "TOP")
    call(fs, "SetWordWrap", wrap)
    store[key] = fs
    return fs
  end
  local function estimated()
    m.estimated = m.estimated + 1
    if not HubCards.saidEstimate then
      HubCards.saidEstimate = true
      say("Your quests: the client measured no text; the cards are laid out from an estimate and may sit apart.")
    end
  end
  -- (M1-236) the small face taken late (Skin.faceEpoch): every measure kept was made in the fall back's letters
  local function fresh()
    local e = Skin().faceEpoch
    if m.epoch ~= e then m.cacheW, m.cacheH, m.kept, m.epoch = {}, {}, 0, e end
  end
  local function keep(which, k, val)
    if m.kept >= CACHE_MAX then m.cacheW, m.cacheH, m.kept = {}, {}, 0 end
    m[which][k] = val
    m.kept = m.kept + 1
  end
  -- the natural width of one line
  function m.width(key, text)
    text = tostring(text or "")
    if text == "" then return 0 end
    fresh()
    local k = key .. "\1" .. text
    local hit = m.cacheW[k]
    if hit then return hit end
    m.asked = m.asked + 1
    local fs = fsFor(m.w, key, false)
    call(fs, "SetText", text)
    local ok, wd = call(fs, "GetStringWidth")
    if not (ok and type(wd) == "number" and wd > 0) then
      estimated()
      local font = HubCards.FONT[key]
      wd = estWidth(text, font[1], font[2])
    end
    keep("cacheW", k, wd)
    return wd
  end
  -- the height of the text wrapped at this width
  local function hKey(key, text, width) return key .. "\1" .. floor(width + 0.5) .. "\1" .. text end
  function m.height(key, text, width)
    text = tostring(text or "")
    if text == "" then return 0 end
    fresh()
    local k = hKey(key, text, width)
    local hit = m.cacheH[k]
    if hit then return hit end
    m.asked = m.asked + 1
    local font = HubCards.FONT[key]
    local fs = fsFor(m.h, key, true)
    call(fs, "SetWidth", max(1, width))
    call(fs, "SetText", text)
    local ok, h = call(fs, "GetStringHeight")
    if not (ok and type(h) == "number" and h > 0) then
      estimated()
      h = estLines(text, font[1], font[2], max(1, width)) * font[2] * 1.2
    end
    keep("cacheH", k, h)
    return h
  end
  -- a shown text measured taller than planned (the hidden measurer was wrong): its height is learned, the next plan
  -- uses it. -> true when it was taller
  function m.learn(key, text, width, shownH)
    text = tostring(text or "")
    if text == "" or type(shownH) ~= "number" then return false end
    fresh()
    local k = hKey(key, text, width)
    local was = m.cacheH[k] or 0
    if shownH > was + 0.5 then keep("cacheH", k, shownH) return true end
    return false
  end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- Small parts of ours
---------------------------------------------------------------------------------------------------------------

local function rect(parent, c, layer, sub, a)
  return Skin().rect(parent, c, layer, sub, a)
end

-- (M1-243) A lit top: our own art (Art/fade.tga: white, opaque at the top, clear at the foot) tinted with the lit
-- colour, over the ground from the parent's top edge down. Its height is the caller's (HubCards.litFit for a box
-- shorter than LOOK.litH: the fade is cut, never squeezed). No game texture, no gradient call: a texture of ours and
-- SetVertexColor, as every piece of Candle's art is drawn. -> the texture
function HubCards.litTop(parent, c)
  local t = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
  call(t, "SetTexture", HubCards.LOOK.fade)
  call(t, "SetVertexColor", c[1], c[2], c[3], 1)
  call(t, "SetPoint", "TOPLEFT", parent, "TOPLEFT", 0, 0)
  call(t, "SetPoint", "TOPRIGHT", parent, "TOPRIGHT", 0, 0)
  return t
end
-- the lit top on a box h high: the fade's top h of LOOK.litH (cut at the box's foot, not squeezed)
function HubCards.litFit(t, h)
  local L = HubCards.LOOK.litH
  h = math.max(1, math.min(L, tonumber(h) or L))
  call(t, "SetHeight", h)
  call(t, "SetTexCoord", 0, 1, 0, h / L)
end
-- (M1-243) A card's soft shadow: two 1 px rings of black just outside its edge, the nearer the stronger
-- (LOOK.shadow), under everything of the card. -> { ring = { top, bottom, left, right }, ... }
function HubCards.shadowOf(f)
  local rings = {}
  for i, a in ipairs(HubCards.LOOK.shadow) do
    local e = {}
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
      local t = rect(f, { 0, 0, 0 }, "BACKGROUND", -8, a)
      if side == "top" or side == "bottom" then
        local p, dy = side == "top" and "TOP" or "BOTTOM", side == "top" and i or -i
        call(t, "SetPoint", p .. "LEFT", f, p .. "LEFT", -i, dy)
        call(t, "SetPoint", p .. "RIGHT", f, p .. "RIGHT", i, dy)
        call(t, "SetHeight", 1)
      else
        local p, dx = side == "left" and "LEFT" or "RIGHT", side == "left" and -i or i
        call(t, "SetPoint", "TOP" .. p, f, "TOP" .. p, dx, i - 1)
        call(t, "SetPoint", "BOTTOM" .. p, f, "BOTTOM" .. p, dx, -(i - 1))
        call(t, "SetWidth", 1)
      end
      e[side] = t
    end
    rings[i] = e
  end
  return rings
end

-- A small triangle drawn from four rects (no glyph a client's font may lack): down when open, right when folded
local function newArrow(parent)
  local o = { f = frame("Frame", parent), r = {} }
  call(o.f, "SetSize", 9, 9)
  for i = 1, 4 do o.r[i] = rect(o.f, Skin().C.hubDim, "ARTWORK") end
  function o.Set(open, c)
    for i = 1, 4 do
      local t, len = o.r[i], 9 - 2 * i
      call(t, "ClearAllPoints")
      Skin().fill(t, c)
      if open then
        call(t, "SetSize", len, 1)
        call(t, "SetPoint", "TOP", o.f, "TOP", 0, -(i + 1))
      else
        call(t, "SetSize", 1, len)
        call(t, "SetPoint", "LEFT", o.f, "LEFT", i + 1, 0)
      end
    end
  end
  o.Set(true, Skin().C.hubDim)
  return o
end

-- A button drawn around its label (no width estimated): the label is placed, the button follows it.
-- -> button, label, paint(on)
local function newHug(parent, text, font, onPress)
  local Z, C = HubCards.SIZE, Skin().C
  local b = frame("Button", parent)
  local fs = Skin().text(b, font[1])
  Skin().font(fs, font[1], font[2])
  call(fs, "SetText", text or "")
  call(b, "SetPoint", "TOPLEFT", fs, "TOPLEFT", -Z.chipPadX, Z.chipPadY)
  call(b, "SetPoint", "BOTTOMRIGHT", fs, "BOTTOMRIGHT", Z.chipPadX, -Z.chipPadY)
  local bg = rect(b, C.hubChip, "BACKGROUND")
  call(bg, "SetAllPoints", b)
  local edge = Skin().edge(b, C.hubLine)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() if isFn(onPress) then guard("Your quests: a button", onPress) end end)
  end
  -- (M1-243, the owner's mix) the chosen chip: the lit fill with a gold edge and its words in the title colour (it was
  -- the gold fill with dark words)
  local function paint(on)
    Skin().fill(bg, on and HubCards.LOOK.chipLit or C.hubChip)
    Skin().edgeColour(edge, on and C.hubGold or C.hubLine)
    Skin().ink(fs, on and C.hubTitle or C.hubDim)
  end
  paint(false)
  return b, fs, paint
end

local function tip(owner, rows) pcall(Skin().tipShow, owner, rows) end
local function untip() pcall(Skin().tipHide) end

---------------------------------------------------------------------------------------------------------------
-- The view
---------------------------------------------------------------------------------------------------------------

local V = {}
V.__index = V
local views = setmetatable({}, { __mode = "k" })       -- frame -> view (our state is kept in tables of ours)
local made = {}
function HubCards.views() return made end

-- Read the hand-in marks actually placed by the window, after layer switches and cap rules: a ready quest's "?" is
-- drawn as the map draws it there. (M1-231: the objective badges are no longer read. A quest still to do has no
-- mark before its name, so the map's flag and its grey "?" have no slot on a card; the track box's colour is what
-- ties a card to its marks: HubCards.paintTrackBox.)
local function marksByQuest(map)
  local marks, near = {}, map.near or {}
  for _, list in ipairs({ map.markers or {}, near.givers or {} }) do
    for _, p in ipairs(list) do
      if p.mark == "turnin" then
        for _, id in ipairs(p.ids or {}) do marks[id] = marks[id] or p.marker or p end
      end
    end
  end
  return marks
end

-- The slot before the name (HubCards.marked): the "?" of a quest ready to hand in, a goal's own mark, and nothing
-- for a held quest still to do. A pooled widget can change quests: the slot is dressed anew on every paint.
function V:questMark(w, e, size, ready)
  if not HubCards.marked(e) then
    call(w.mark.frame, "Hide")
    return
  end
  local p = self.mapMarks and self.mapMarks[e.quest]
  local mark, colour = HubCards.markOf(e, ready)
  if p and p.mark == e.mark then mark, colour = p.mark, p.colour end
  w.mark:Set(mark, colour, size)
  call(w.mark.frame, "Show")
end

-- The map finishes after the side column. Update only the icons, including when neighbours finish later.
function HubCards.syncMarks(f, map)
  local v = views[f]
  if not v then return end
  v.mapMarks = marksByQuest(map)
  local Z = HubCards.SIZE
  for _, w in ipairs(v.pools.card) do
    local c = w.item and w.item.card
    if c then v:questMark(c.folded and w.line or w, c, c.folded and Z.rowMark or Z.mark, c.done) end
  end
  for _, w in ipairs(v.pools.row) do
    if w.item and w.item.plan.mark then v:questMark(w, w.item.row, Z.rowMark, w.item.row.done) end
  end
  -- (M1-231) the window's view says what the map shows now (cardColours: its colours, or false for a map with no
  -- quest marks); a caller that does not say (nil) changes nothing
  if isTable(map) and map.cardColours ~= nil then HubCards.mapColours(f, map.cardColours or nil) end
end

-- Share the shelf's search widget, including its focus, Escape, Enter, mouse and idle rules. Only this view
-- owns the text. The box lives on the fixed header and is never hidden or rewritten on a repaint.
local function releaseSearch()
  local S = NS.HubShelf
  if isTable(S) and isFn(S.dropEvery) then S.dropEvery("a quest card control") end
end

local function makeSearch(v)
  local S = NS.HubShelf
  if not (isTable(S) and isFn(S.findWidget)) then return end
  local function changed(t)
    v.query, v.searchFolds, v.findDue, v.off = t, {}, true, 0
  end
  local function clear()
    S.dropEvery("cleared")
    call(v.find.box, "SetText", "")
    v.find.shownText("")
    changed("")
    v:Paint()
  end
  local fd = S.findWidget(v, changed, clear, v.head)
  if not fd then return end
  call(fd.hint, "SetText", "Search log")
  call(fd.box, "SetFrameLevel", v.headLevel + 2)
  call(fd.box, "Show")
  fd.shown = true
  if isFn(fd.box.SetScript) then
    fd.box:SetScript("OnUpdate", function(_, elapsed)
      S.guardFind(v, elapsed)
      if v.findDue then guard("Your quests: search", v.Paint, v) end
    end)
  end
end

function HubCards.create(parent, host, opts)
  opts = opts or {}
  local Z, C = HubCards.SIZE, Skin().C
  local v = setmetatable({ host = host or {}, data = opts.data, off = 0, w = Z.colMin + 50, h = 686, headH = Z.head, items = {},
    total = 0, gen = 0, pools = { card = {}, head = {}, zone = {}, row = {}, note = {} }, view = {} }, V)
  local f = frame("Frame", parent)
  v.frame = f
  call(f, "SetAllPoints", parent)
  -- (M1-243, the owner's mix) the column is a lit panel: the panel's ground (it was the window's), its top lit
  v.ground = rect(f, HubCards.LOOK.ground, "BACKGROUND")
  call(v.ground, "SetAllPoints", f)
  v.groundLit = HubCards.litTop(f, HubCards.LOOK.groundLit)
  call(v.groundLit, "SetHeight", HubCards.LOOK.litH)
  local rule = rect(f, C.hubLine, "BORDER")
  call(rule, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(rule, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(rule, "SetWidth", 1)
  v.m = newMeasurer(v)

  -- the header: title, count, "Minimize all", the three chips, a rule
  local head = frame("Frame", f)
  v.head = head
  call(head, "SetPoint", "TOPLEFT", f, "TOPLEFT", 1, 0)
  call(head, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", 0, 0)
  call(head, "SetHeight", Z.head)
  v.titleFs = Skin().text(head, "title", C.hubTitle)         -- (M1-243, the mix) the title colour, no longer gold
  Skin().font(v.titleFs, HubCards.FONT.title[1], HubCards.FONT.title[2])
  call(v.titleFs, "SetPoint", "TOPLEFT", head, "TOPLEFT", Z.padX, -Z.headTop)
  v.countFs = Skin().text(head, "line", C.hubDim)
  Skin().font(v.countFs, HubCards.FONT.count[1], HubCards.FONT.count[2])
  call(v.countFs, "SetPoint", "BOTTOMLEFT", v.titleFs, "BOTTOMRIGHT", 8, 2)
  v.foldAllB, v.foldAllFs, v.foldAllPaint = newHug(head, HubCards.WORDS.minimize, HubCards.FONT.chip, function() v:pressFoldAll() end)
  call(v.foldAllFs, "ClearAllPoints")
  call(v.foldAllFs, "SetPoint", "TOPRIGHT", head, "TOPRIGHT", -(Z.padX + Z.chipPadX), -(Z.headTop + 2 + Z.chipPadY))
  v.chips = {}
  local prev
  for i, key in ipairs({ "all", "done", "todo" }) do
    local b, fs, paint = newHug(head, key, HubCards.FONT.chip, function() v:pressChip(key) end)
    call(fs, "ClearAllPoints")
    if prev then call(fs, "SetPoint", "TOPLEFT", prev, "TOPRIGHT", Z.chipGap + Z.chipPadX, -Z.chipPadY)
    else call(fs, "SetPoint", "TOPLEFT", head, "TOPLEFT", Z.padX + Z.chipPadX, -(Z.chipsTop + Z.chipPadY)) end
    v.chips[i] = { key = key, b = b, fs = fs, paint = paint }
    prev = b
  end
  local hr = rect(head, C.hubLine2, "BORDER")
  call(hr, "SetPoint", "BOTTOMLEFT", head, "BOTTOMLEFT", 0, 0)
  call(hr, "SetPoint", "BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 0)
  call(hr, "SetHeight", 1)

  -- the list: cut at its edges, scrolled by pixels; its own thin scroll bar at the right
  local body = frame("Frame", f)
  v.body = body
  call(body, "SetPoint", "TOPLEFT", head, "BOTTOMLEFT", 0, 0)
  call(body, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  v.clips = (isFn(body.SetClipsChildren) and pcall(body.SetClipsChildren, body, true)) == true
  call(body, "EnableMouseWheel", true)
  if isFn(body.SetScript) then
    body:SetScript("OnMouseWheel", function(_, d) guard("Your quests: the wheel", function() v:Scroll(-(tonumber(d) or 0) * Z.wheel) end) end)
  end
  v.track = rect(body, C.hubWell, "BACKGROUND", 1)
  call(v.track, "SetPoint", "TOPRIGHT", body, "TOPRIGHT", -4, -2)
  call(v.track, "SetPoint", "BOTTOMRIGHT", body, "BOTTOMRIGHT", -4, 2)
  call(v.track, "SetWidth", Z.scrollW)
  local thumb = frame("Button", body)
  v.thumb = thumb
  call(thumb, "SetWidth", Z.scrollW + 4)
  v.thumbTex = rect(thumb, C.hubLine, "ARTWORK")
  call(v.thumbTex, "SetPoint", "TOP", thumb, "TOP", 0, 0)
  call(v.thumbTex, "SetPoint", "BOTTOM", thumb, "BOTTOM", 0, 0)
  call(v.thumbTex, "SetWidth", Z.scrollW)
  call(thumb, "EnableMouse", true)
  if isFn(thumb.SetScript) then
    -- dragging the thumb: the cursor's height read each frame while the button is held (GetCursorPosition, guarded)
    local function cursorY()
      local fn = rawget(_G, "GetCursorPosition")
      if not isFn(fn) then return nil end
      local ok, _, y = pcall(fn)
      local okS, s = call(body, "GetEffectiveScale")
      if not ok or type(y) ~= "number" then return nil end
      return y / ((okS and type(s) == "number" and s > 0) and s or 1)
    end
    -- the per-frame reading runs only while the button is held (set on the press, taken off on the release)
    local function follow()
      local d = v.drag
      if not d or not d.y then return end
      local y = cursorY()
      if not y then return end
      local viewH = v:viewH()
      local room = max(1, viewH - (v.thumbH or viewH))
      local over = max(0, v.total - viewH)
      guard("Your quests: the scroll bar", function() v:ScrollTo(d.off + (d.y - y) * over / room) end)
    end
    local function stop() v.drag = nil thumb:SetScript("OnUpdate", nil) end
    thumb:SetScript("OnMouseDown", function() v.drag = { y = cursorY(), off = v.off } thumb:SetScript("OnUpdate", follow) end)
    thumb:SetScript("OnMouseUp", stop)
    thumb:SetScript("OnHide", stop)
  end

  -- the header lies over the list for the mouse at every scroll place (review S06 MF2): its level well above every
  -- frame of the list, and it takes the presses over its whole box, so nothing of a card scrolled under it is reached
  local okL, bl = call(body, "GetFrameLevel")
  local L = ((okL and type(bl) == "number") and bl or 0) + 20
  v.headLevel = L
  call(head, "SetFrameLevel", L)
  call(head, "EnableMouse", true)
  call(v.foldAllB, "SetFrameLevel", L + 1)
  for _, c in ipairs(v.chips) do call(c.b, "SetFrameLevel", L + 1) end
  makeSearch(v)

  views[f] = v
  made[#made + 1] = v
  -- (M1-236) the small face taken late: the column was planned from the fall back's widths and heights (the
  -- measurer forgets them itself, by Skin.faceEpoch). A column that was painted plans and places ITSELF again, from
  -- the model it was last given, at the size it was last given: its host may never paint it again.
  if isFn(Skin().onSmallFace) then
    Skin().onSmallFace(function() if v.model then v:Layout() end end)
  end
  return v
end

function V:viewH() return max(1, self.h - (self.headH or HubCards.SIZE.head)) end
function V:innerW() return max(60, self.w - 2 * HubCards.SIZE.padX) end
-- the host's env now (a press must not use one a paint old); the last paint's when the host has none
function V:env()
  local h = self.host
  if isTable(h) and isFn(h.env) then
    local ok, e = pcall(h.env)
    if ok and isTable(e) then return e end
  end
  return self.lastEnv
end
function V:state() return isTable(self.host) and self.host.state or nil end
function V:source()
  return isTable(self.data) and self.data or NS.HubCardsData
end

function V:Layout(w, h)
  w, h = tonumber(w), tonumber(h)
  if w and w > 0 then self.w = w end
  if h and h > 0 then self.h = h end
  if self.model then self:paintHead() self:build() self:place() end
end

function V:Paint(env)
  self.findDue = false
  self.letters = nil                                 -- the letter variant's letters: read again on need (V:letterOf)
  if env ~= nil then self.lastEnv = env end
  local src = self:source()
  local m
  if isTable(src) and isFn(src.model) then
    -- (M1-237) "Search log" switched off: the words typed stay in the hidden box and narrow nothing
    local ok, r = pcall(src.model, self:state(), env or self:env(), sw("search") and self.query or nil, self.searchFolds)
    if ok then m = r else caught("Your quests: the model", r) end
  end
  self.model = isTable(m) and m or { groups = {}, chips = {}, held = 0, cap = 0, chip = "all" }
  self:paintHead()
  self:build()
  self:place()
end

-- The cards, rows and headings already in the viewport. A hidden match must never fade a whole column.
local function matchItem(it, matches)
  if not it or not matches then return nil end
  local e = it.card or it.row
  if e then return matches[e.quest] end
  if it.kind == "head" and it.group.folded then
    for _, member in ipairs(it.group.cards or it.group.rows or {}) do
      if matches[member.quest] then return true end
    end
  end
end

-- an objective's words in the colour they stand in now: gold while a hover on the map names that objective
-- (V:highlight), else faint when done, the text's own otherwise. w: the card's widget, q: the objective's plan
local function wordsInk(w, q)
  local C = Skin().C
  local here = isTable(w) and isTable(w.match) and w.match[q.objective]
  return here and C.hubGold or (q.done and C.hubFaint or C.hubText)
end

local function outline(w, on)
  if on and not w.outline then w.outline = Skin().edge(w.open or w.f, Skin().C.hubGold, "OVERLAY") end
  for _, tex in pairs(w.outline or {}) do call(tex, on and "Show" or "Hide") end
end

function V:highlight(matches)
  if not matches and not self.matches then return end
  self.matches = matches
  local visible = false
  for _, pool in pairs(self.pools) do
    for _, w in ipairs(pool) do
      w.match = matchItem(w.item, matches)
      if w.match then visible = true end
    end
  end
  for kind, pool in pairs(self.pools) do
    for _, w in ipairs(pool) do
      local folded = w.item and w.line and w.item.plan.folded
      outline(w, w.match and not folded)
      if w.line then outline(w.line, w.match and folded) end
      if kind == "card" or kind == "row" then
        call(w.f, "SetAlpha", visible and w.item and not w.match and 0.72 or 1)
        for _, o in ipairs(w.objs or {}) do
          local q = o.q
          if q then Skin().ink(o.words, wordsInk(w, q)) end
        end
      end
    end
  end
end

-- The other direction: only the current title can release its rings. A recycled title has a new item.
function V:enterTitle(w)
  local st = self:state()
  local e = w.item and (w.item.card or w.item.row)
  if e and st and isFn(st.setHover) then
    self.titleHover = w
    self.titleQuest = e.quest
    st:setHover(e.quest)
  end
end

function V:leaveTitle(w)
  if self.titleHover and self.titleHover ~= w then return end
  local st = self:state()
  if st and st.hover == self.titleQuest and not st.hoverMatches and isFn(st.setHover) then st:setHover(false) end
  self.titleHover, self.titleQuest = nil, nil
  if not (st and st.hoverMatches) then untip() end
end

function V:Hidden()
  self:closeMenu()
  if self.find then NS.HubShelf.dropFind(self, "the quest log hid") end
  self.drag = nil
  self:highlight(nil)
  if self.titleHover then self:leaveTitle(self.titleHover) end
  untip()
end

---------------------------------------------------------------------------------------------------------------
-- The header
---------------------------------------------------------------------------------------------------------------

function V:paintHead()
  local m = self.model
  call(self.titleFs, "SetText", tostring(m.title or "Your quests"))
  -- the model's own line ("7 of 40 in your log"; no "of N" when the client reports no limit); nothing when the log
  -- has not been read (count = nil and known = false)
  local count = m.count
  if type(count) ~= "string" then count = (m.known == false) and "" or HubCards.countText(m.held, m.cap) end
  if not sw("count") then count = "" end             -- (M1-237) "Log count" off: no words, and no line kept for them
  call(self.countFs, "SetText", count)
  local foldWords = m.allFolded and HubCards.WORDS.open or HubCards.WORDS.minimize
  call(self.foldAllFs, "SetText", foldWords)
  -- "Minimize all" only when there is a card to fold (review S06 note 6)
  local anyCard = false
  for _, g in ipairs(HubCards.shownGroups(m)) do if isTable(g.cards) and #g.cards > 0 then anyCard = true end end
  if not sw("foldall") then anyCard = false end      -- (M1-237) "Minimize all" off: each card still folds on its own
  call(self.foldAllB, anyCard and "Show" or "Hide")
  -- the count line beside the title when title + 8 + count + 8 + the button fit the width (each the client's measure),
  -- else under the title, the chips and the list moving down a line (review S06 SF5): never over the button
  local Z, M = HubCards.SIZE, self.m
  local need = Z.padX + M.width("title", tostring(m.title or "Your quests")) + 8 + M.width("count", count) + 8
    + (anyCard and (M.width("chip", foldWords) + 2 * Z.chipPadX + Z.padX) or Z.padX)
  local under = count ~= "" and need > self.w
  -- (M1-237) the chips and the search box both switched off: the header is its title line alone, the list moves up
  local chipsOn, findOn = sw("chips"), self.find ~= nil and sw("search")
  local base = (chipsOn or findOn) and Z.head or Z.chipsTop
  local headH = base + (under and Z.countLine or 0)
  call(self.countFs, "ClearAllPoints")
  if under then call(self.countFs, "SetPoint", "TOPLEFT", self.titleFs, "BOTTOMLEFT", 0, -2)
  else call(self.countFs, "SetPoint", "BOTTOMLEFT", self.titleFs, "BOTTOMRIGHT", 8, 2) end
  call(self.chips[1].fs, "ClearAllPoints")
  call(self.chips[1].fs, "SetPoint", "TOPLEFT", self.head, "TOPLEFT", Z.padX + Z.chipPadX, -(Z.chipsTop + (headH - base) + Z.chipPadY))
  self.countUnder = under
  local byKey = {}
  for _, c in ipairs(isTable(m.chips) and m.chips or {}) do if isTable(c) then byKey[c.key] = c end end
  local labels = { all = "All", done = "Done", todo = "To do" }
  local chipsW = 0
  for _, c in ipairs(self.chips) do
    local mc = byKey[c.key] or {}
    local label = tostring(mc.label or labels[c.key]) .. " " .. tostring(tonumber(mc.n) or 0)
    call(c.fs, "SetText", label)
    if chipsOn then chipsW = chipsW + M.width("chip", label) + 2 * Z.chipPadX + Z.chipGap end
    c.paint((m.chip or "all") == c.key)
    call(c.b, chipsOn and "Show" or "Hide")
  end
  -- (M1-237) "Search log" off: the box goes (the keyboard first, as when the shelf hides its own); the words typed
  -- are kept for when it comes back, and narrow nothing meanwhile (V:Paint)
  if self.find and (self.find.shown ~= false) ~= findOn then
    if not findOn then NS.HubShelf.dropFind(self, "Search log is switched off") end
    call(self.find.box, findOn and "Show" or "Hide")
    self.find.shown = findOn
  end
  if self.find and findOn then
    -- Measured, like the title above. Wide fonts get a line under the chips rather than covering a chip.
    local F = NS.HubShelf.FIND
    local y = Z.chipsTop + (headH - base) + 2
    if chipsW + 2 * Z.padX + F.w + 2 > self.w then
      y = headH
      headH = headH + F.h + 6
    end
    if self.find.y ~= y then
      self.find.y = y
      call(self.find.box, "ClearAllPoints")
      call(self.find.box, "SetPoint", "TOPRIGHT", self.head, "TOPRIGHT", -Z.padX, -y)
    end
  end
  if headH ~= self.headH then
    self.headH = headH
    call(self.head, "SetHeight", headH)
  end
end

---------------------------------------------------------------------------------------------------------------
-- The items: every group heading, card, plain row and note, with its place in the list (x, y from the list's top
-- left) and its measured height. Kinds: "head" (a group's heading), "zone" (a zone's small heading in "Still to do,
-- elsewhere"), "card" (open, or folded: a condensed line), "row" (a condensed line), "note". Cards flow into the
-- column with the least in it (one column at 410).
---------------------------------------------------------------------------------------------------------------

local function objectivesOf(card) return isTable(card.objectives) and card.objectives or {} end
local function needsBar(o) return (tonumber(o.need) or 0) > 1 end
local function countOf(o)
  if type(o.count) == "string" and o.count ~= "" then return o.count end      -- the model's ("14 / 15", "2 in bags")
  local need = tonumber(o.need)
  if not need or need <= 0 then return "" end
  return tostring(tonumber(o.have) or 0) .. " / " .. tostring(need)
end
HubCards.countOf = countOf

-- Reserve the measured clock width next to the title. The title and the buttons keep their anchors while it runs.
local function afterTimer(M, e, x)
  if not e.timer then return x end
  local words = NS.Box.timerText(e.timer, true)
  local width = M.width("lv", words)
  for n = 0, 9 do
    local sample = words:gsub("%d", tostring(n))
    width = max(width, M.width("lv", sample))
  end
  return x + ceil(width) + HubCards.SIZE.lvGap
end

-- The chain mark's words and room (HubCards.CHAIN_STYLE). "link" keeps room for either drawing, so no other layout
-- is needed if a pooled texture fails; "steps" is squares of a known size (no text measured), and falls to the words
-- for a chain longer than SIZE.chainPips. -> "3/4" | nil, its width, the look drawn ("part" | "link" | "steps")
local function chainLabel(M, e)
  local at, of = chainOf(e)
  if not at or not sw("chain") then return nil, 0 end   -- (M1-237) "Chain mark" off: no mark, no room for one
  local s = at .. "/" .. of
  local Z = HubCards.SIZE
  local words = M.width("compact", HubCards.WORDS.chainPart:format(s))
  local style = HubCards.CHAIN_STYLE
  if style == "steps" and of >= 1 and of <= Z.chainPips and at >= 0 and at <= of then
    return s, of * Z.chainPip + (of - 1) * Z.chainPipGap, "steps"
  end
  if style == "link" then return s, ceil(max(M.width("chain", s) + Z.chainIcon + Z.chainGap, words)), "link" end
  return s, ceil(words), "part"
end

local function bracketedLevel(card)
  return ink("[" .. card.lvText .. "]", Skin().questLevelColour(HubCards.levelKey(card.levelColour or card.colour)))
end

local function cardHeading(p, M, card, x)
  local Z = HubCards.SIZE
  p.chain, p.chainW, p.chainStyle = chainLabel(M, card)
  if sw("level") and card.lvText and card.lvText ~= "" then       -- (M1-237) "Level"
    p.lv = bracketedLevel(card)
    p.lvX = x
    x = x + ceil(M.width("cardLv", p.lv)) + Z.lvGap
  end
  p.nameX = afterTimer(M, card, x)
end

-- Folded cards keep one line with the same leading level and chain as an open card.
-- Goal names can wrap. The DONE chip and tracking target stay at the right on both.
function V:planLine(e, w, fold)
  local Z, M = HubCards.SIZE, self.m
  local p = { w = w, line = true, fold = fold == true }
  p.done = e.done == true
  p.info = HubCards.lineInfo(e)
  p.infoW = M.width("rowInfo", p.info)
  p.mark = HubCards.marked(e)                       -- (M1-231) a quest still to do has none: the name takes its room
  p.track = self:canTrack(e)
  -- the room at the right end: the track box's (kept on every quest's line, so the words of the lines stand in one
  -- column whether or not a quest can be tracked), then the DONE chip's (its words the client's own measure)
  p.boxRoom = (trackBoxOn() and type(e.quest) == "number") and (Z.trackBox + Z.infoGap) or 0
  -- (M1-237) "DONE" and "Green ground when ready": the plan says whether each is drawn (the paints read the plan)
  p.doneChip, p.band = p.done and sw("done"), p.done and sw("band")
  p.chipW = p.doneChip and (M.width("done", HubCards.WORDS.done) + 2 * Z.badgePadX) or 0
  local right = Z.lineRight + p.boxRoom + (p.chipW > 0 and (p.chipW + Z.lineChipGap) or 0)
  p.right = right
  local x = Z.edge + Z.cardPadX + Z.indent
  p.markX = x
  if p.mark then x = x + Z.rowMark + Z.lineMarkGap end
  -- a dungeon quest: its kind symbol (a picture of a known size) before the name
  p.kind = sw("kind") and HubCards.kindKey(e) or nil
  if p.kind then p.kindX = x x = x + Z.kindIcon + Z.kindGap end
  local name = tostring(e.name or "")
  if fold then
    cardHeading(p, M, e, x)
    local room = w - p.nameX - right - (p.chain and p.chainW + Z.titleGap or 0)
    p.nameNat = M.width("row", name)
    if p.infoW > 0 and p.nameNat + p.infoW + Z.infoGap > room then
      p.short, p.info = true, HubCards.lineInfo(e, true)
      p.infoW = M.width("rowInfo", p.info)
    end
    local keep = e.tag and e.base and M.width("row", "(" .. e.tag .. ") ") + Z.baseMin or 48
    p.infoW = min(p.infoW, max(0, room - min(p.nameNat, keep) - Z.infoGap))
    p.nameW = max(1, min(ceil(p.nameNat) + 1, room - (p.infoW > 0 and p.infoW + Z.infoGap or 0)))
    if p.nameNat > p.nameW and e.tag and e.base then p.name = "(" .. e.tag .. ") " .. e.base end
    p.h = Z.rowH
    return p
  end
  x = afterTimer(M, e, x)
  p.nameX = x
  local NAME_MIN = 40
  local function realRoom(infoW) return w - x - right - (infoW > 0 and (infoW + 8) or 0) end
  local function roomBeside(infoW) return max(NAME_MIN, realRoom(infoW)) end
  p.nameW = roomBeside(p.infoW)
  p.nameNat = M.width("row", name)
  p.nameH = M.height("row", name, p.nameW)
  local h = p.nameH
  -- A name that does not fit its line beside all the words (a long name, a wide face, a narrow column). The owner
  -- asked to see a lot more at a time, so the line takes the SHORTEST of three ways, each height the client's measure:
  --   beside   the name wrapped in the room the words leave (the words stay in one column with the other lines');
  --   under    the name on the line's whole width, the words on a line of their own under it (they must fit that
  --            line whole): taken when it saves a line of text against `beside`;
  --   short    the words without the reward (HubCards.lineInfo's short form; the reward is in the name's tooltip):
  --            taken when it is shorter still (most often: the quest stays ONE line).
  -- A way that would leave the name less than NAME_MIN wide is not taken while another is open.
  if p.infoW > 0 and (p.nameH > M.height("row", "X", 1000) + 0.5 or realRoom(p.infoW) < NAME_MIN) then
    local fullW = max(NAME_MIN, w - x - right)
    local fullH = M.height("row", name, fullW)
    local infoH = M.height("rowInfo", p.info, 4000)
    local besideH = realRoom(p.infoW) >= NAME_MIN and h or nil
    local underH = p.infoW <= w - p.markX - right + (p.chipW > 0 and (p.chipW + Z.lineChipGap) or 0) and (fullH + infoH) or nil
    local short = HubCards.lineInfo(e, true)
    local sw = short ~= p.info and M.width("rowInfo", short) or nil
    local shortH = sw and M.height("row", name, roomBeside(sw)) or nil
    local best, way = besideH, "beside"
    if underH and (not best or underH < best - 2) then best, way = underH, "under" end
    if shortH and (not best or shortH < best - 0.5) then best, way = shortH, "short" end
    if way == "short" then
      p.info, p.infoW, p.short, p.nameW, p.nameH = short, sw, true, roomBeside(sw), shortH
      h = shortH
    elseif way == "under" then
      p.under, p.nameW, p.nameH, p.infoY = true, fullW, fullH, Z.rowPad + fullH
      h = underH
    end
  end
  p.h = floor(max(Z.rowH, h + 2 * Z.rowPad) + 0.5)
  return p
end
V.planRow = V.planLine                              -- the name it had until 2026-12-14

-- (M1-095, the owner in game 2026-12-14: "ready to hand in elsewhere should show the zone next to the place in the
-- zone. Would like rep here too. Can move the ? and quest text more towards the margins to ensure this fits. Im ok
-- with ... quest name after a certian spot for this to fit.") A row of "Ready to hand in, elsewhere" and of "Still
-- to do, elsewhere" is ONE line, always rowH high: the mark out at the left margin, the name, the place (HubCards.
-- rowPlace: the place in its zone where a ready quest is handed in, or a quest's dungeon; the zone is the heading
-- above the row), then the rest ("2/5", reputation, experience, money), the DONE chip and the track box at the
-- right margin. Nothing wraps: the name keeps HubCards.NAME_SHARE of the room at least and is cut by the game's own
-- "..." where the words need the rest; the words are never cut: one that does not fit leaves the line whole (the
-- order is below) and is in the tooltip.
-- (M1-228, the owner in game 2026-12-15: "For ready to hand in elsewhere I want it to show as much info as the
-- quests still to do. Its misisng gold here.") A ready row gives what a row still to do gives: its place in the
-- zone is the FIRST to leave, then the same things in the same order as a row still to do (HubCards.DROP_ORDER).
-- Every width is the client's own measure; every text stands against its neighbour's edge (anchors). The whole of
-- it is in the name's tooltip (HubCards.lineTip). -> plan (plan.cut = true)
HubCards.NAME_SHARE = 0.28
-- The order a one-line row short of room gives up what the quest gives, ONE word to change (review S1 of M1-228):
--   "money"    the owner's recorded order (review M1, 2026-12-15: "the money leaves first"): the name is cut to its
--              share (NAME_SHARE) as soon as the words need the room; then the money leaves, then the faction's name
--              ("250 rep"), the experience, the reputation, the level. The order built.
--   "faction"  the faction's name leaves FIRST and the quest's name is whole until it has; then the name is cut to
--              its share; then the money, the experience, the reputation, the level. (Built for M1-228 on the
--              builder's own reading of "Its misisng gold here"; not the owner's choice: kept for him to compare.)
-- In BOTH, a ready row under its zone's heading gives up its place in the zone before any of this (so the place can
-- never cost a hand-in row its gold: it shows what a row still to do shows), and a row still to do keeps its
-- dungeon's name to the last. Each way: { drop (HubCards.givesFor), level kept, name whole }.
HubCards.DROP_ORDER = "money"
HubCards.DROP_ORDERS = {
  money = { { nil, true }, { "money", true }, { "short", true }, { "noxp", true }, { "gives", true }, { "gives" } },
  faction = { { nil, true, true }, { "rep", true, true }, { "rep", true }, { "short", true }, { "noxp", true },
    { "gives", true }, { "gives" } },
}
function V:planCut(e, w, keepIn)
  local Z, M = HubCards.SIZE, self.m
  local C = Skin().C
  -- (M1-237) A switch never costs a name its letters. A row short of room cuts its name to its share before it gives
  -- up a word (the order below), so room freed by a switch (the DONE chip, the track box) could bring a word back
  -- and cut a name that stood whole. With anything switched off the name keeps at least the width it had in a plan
  -- of the row as if nothing were off (`asOn`): what a switch frees goes to the name first.
  -- (M1-240, the second plan) Out of the box something IS off, so this is every player's path. The row is planned
  -- FOR REAL first, promising the name nothing (keepIn = 0). That plan says itself whether a promise could change
  -- it (p.nameSure, at the foot): when none could, it is the answer and the plan "as if nothing were off" is never
  -- made. Else that plan is made, and the row is planned once more with the promise only when the promise is more
  -- than the floor the name already had. keepIn: the width promised (a call from here); nil: find it.
  local keep = keepIn or 0
  if keepIn == nil and anyOff() then
    local first = self:planCut(e, w, 0)
    if first.nameSure then return first end
    asOn = true
    local okG, g = pcall(self.planCut, self, e, w)
    asOn = false
    if okG and isTable(g) and type(g.nameW) == "number" and type(g.nameNat) == "number" then
      keep = ceil(min(g.nameNat, g.nameW))
    end
    if keep <= first.nameMin then return first end   -- the promise raises no floor: the first plan is the plan
  end
  local p = { w = w, line = true, cut = true, fold = false }
  p.done = e.done == true
  p.mark = HubCards.marked(e)                       -- (M1-231) a quest still to do has none: the name takes its room
  p.track = self:canTrack(e)
  p.boxRoom = (trackBoxOn() and type(e.quest) == "number") and (Z.trackBox + Z.infoGap) or 0
  p.doneChip, p.band = p.done and sw("done"), p.done and sw("band")       -- (M1-237) as V:planLine
  p.chipW = p.doneChip and (M.width("done", HubCards.WORDS.done) + 2 * Z.badgePadX) or 0
  local right = Z.lineRight + p.boxRoom + (p.chipW > 0 and (p.chipW + Z.lineChipGap) or 0)
  p.right = right
  local x = Z.edge + Z.cutMarkX
  p.markX = x
  -- (M1-231) no mark: the row starts under its zone heading's first letter (V:new_zone), clear of the strip; a
  -- ready row's "?" keeps its slot out at the margin
  if p.mark then x = x + Z.rowMark + Z.lineMarkGap else x = Z.edge + Z.cardPadX end
  p.kind = sw("kind") and HubCards.kindKey(e) or nil
  if p.kind then p.kindX = x x = x + Z.kindIcon + Z.kindGap end
  x = afterTimer(M, e, x)
  p.nameX = x
  local room = max(0, w - x - right)
  -- the name's share; a name shorter than that keeps only its own width (the place gets the rest)
  local nameMin = min(floor(room * HubCards.NAME_SHARE), ceil(M.width("row", tostring(e.name or ""))))
  -- a same-named quest (the model's base and tag, HubShelfData.listNames): the name is cut, the tag never (it tells
  -- the two apart): the name's share is at least the whole tag and a few letters before it
  if type(e.tag) == "string" and e.tag ~= "" and type(e.base) == "string" and e.base ~= "" then
    p.base, p.tag = e.base, "(" .. e.tag .. ")"
    p.tagW = M.width("row", p.tag)
    nameMin = min(max(nameMin, p.tagW + Z.tailGap + Z.baseMin), room)
  end
  if keep > nameMin then nameMin = min(keep, room) end       -- (M1-237) at least the width it had with all on
  p.nameMin = nameMin
  local sep = ink(HubCards.SEP, C.hubFaint)
  local place, full, head0, gives0 = HubCards.lineParts(e)
  -- p.info: the line's words whole, in the order drawn (what the tests read, as a wrap line's): the quest's state
  -- ("Failed", how far it is), its place, what it gives (M1-239: the state before the place)
  do
    local all = {}
    for _, t in ipairs({ head0, place, gives0 }) do if t ~= "" then all[#all + 1] = t end end
    p.info = table.concat(all, sep)
  end
  -- What the line holds, the first way that fits, each way { drop, place, level kept, name whole }: the ways of
  -- HubCards.DROP_ORDER, in order (nothing returns as a column narrows); a row still to do keeps its place through
  -- all of them and loses it at the very last; a ready row under its zone's heading gives up its place FIRST (after
  -- the one way that holds everything), then the same things in the same order: it shows what a row still to do
  -- shows. The place is whole or not on the line: it is never cut.
  -- Widths are the client's own measure (review M5): a text drawn whole is given no width at all (one anchor, the game
  -- sizes it to its text), so no rounding of ours can cut it; only a text the plan cuts gets the width it is left.
  local function mw(t) return (t ~= "" and t ~= nil) and M.width("rowInfo", t) or 0 end
  local avail = room - nameMin - Z.cutGap
  local pw = mw(place)
  local sepW = mw(sep)
  local function restOf(drop)
    local _, r, head, gives = HubCards.lineParts(e, drop)
    return r, mw(r), head, gives
  end
  -- (M1-102) the level after the name, in a slot as wide as the client measures "60" (or the level's own words, when
  -- wider): it goes first after the money (third field of a way: the level kept)
  local lvText = sw("level") and HubCards.levelText(e, true) or ""     -- (M1-237) "Level" off: no slot kept
  local lvRoom = 0
  if lvText ~= "" then
    p.lvSlot = ceil(max(M.width("lv", "60"), M.width("lv", lvText)))
    lvRoom = p.lvSlot + Z.lvGap
  end
  -- (M1-102 fix round, the coordinator for the owner: the level was asked for by name, so it outlives what the quest
  -- gives; the place is last) money, the faction's name, the experience, the reputation, the LEVEL, then the place
  local order = HubCards.DROP_ORDERS[HubCards.DROP_ORDER] or HubCards.DROP_ORDERS.money
  local placeFirst = p.done and type(e.under) == "string" and e.under ~= ""
  -- (M1-237) "Zone names" off: no heading says the zone, the ready row's place begins with it ("Tirisfal Glades,
  -- Bandarion Keep", HubCards.rowPlace). The place IN the zone still leaves first; the zone itself stays as a row
  -- still to do keeps its place: through every way, the last thing to leave. (Every switch on: no such way.)
  local zone, zoneW = nil, 0
  if placeFirst and not sw("zname") then
    zone = ink(e.under, C.hubDim)
    zoneW = mw(zone)
  end
  local ways = {}
  if placeFirst then ways[1] = { order[1][1], nil, order[1][2], order[1][3] } end
  for _, o in ipairs(order) do ways[#ways + 1] = { o[1], placeFirst and (zone and "zone" or "none") or nil, o[2], o[3] } end
  if not placeFirst or zone then ways[#ways + 1] = { "gives", "none" } end
  -- the whole name's width (a same-named quest: its base, the gap and its tag), never under the name's share
  local nameFull = ceil(M.width("row", tostring(e.name or "")))
  if p.tag then nameFull = ceil(M.width("row", p.base) + Z.tailGap + p.tagW) end
  local nameWhole = nameFull
  nameFull = max(nameMin, nameFull)
  local chosen = nil
  local avail0 = avail
  for _, wy in ipairs(ways) do
    local r, rw, head, gives = restOf(wy[1])
    local lvOn = wy[3] and lvRoom > 0 or false
    avail = (wy[4] and (room - nameFull - Z.cutGap) or avail0) - (lvOn and lvRoom or 0)
    local pl, plw = place, pw                                  -- the place this way holds: whole, the zone alone, none
    if wy[2] == "zone" then pl, plw = zone, zoneW end
    if pl == "" or wy[2] == "none" then
      if rw <= avail then chosen = { r = r, rw = rw, drop = wy[1], lv = lvOn, way = wy } break end
    else
      local s = r ~= "" and sepW or 0
      if avail - rw - s >= plw then
        chosen = { r = r, rw = rw, drop = wy[1], place = pl, pw = plw, s = s, lv = lvOn, head = head, gives = gives, way = wy }
        break
      end
    end
  end
  avail = avail0
  if not chosen then
    local r, rw = restOf("gives")
    chosen = { r = r, rw = min(rw, max(0, avail)), drop = "gives", restCut = rw > avail }
  end
  p.dropped = chosen.drop
  if chosen.lv then p.lv, p.lvW = lvText, M.width("lv", lvText) end   -- drawn (ln.lv) when kept
  p.lvLeft = (lvText ~= "" and not chosen.lv) or nil
  p.infoCut = chosen.restCut
  local info, iw = chosen.r, chosen.rw
  if chosen.pw then
    p.place, p.placeW = chosen.place, chosen.pw
    -- (M1-239) The quest's state ("Failed", how far it is) stands BEFORE its place, what it gives after: "0/4 ·
    -- Scholomance · 250 rep". p.head is the state with its dot, drawn in front of the place in the place's own
    -- text (one string, whole); the rest is then what the quest gives alone. The same letters as before the ticket
    -- in another order, so the way chosen above is the one it always was.
    if (chosen.head or "") ~= "" then
      p.head, p.headW = chosen.head .. sep, mw(chosen.head) + sepW
      info, iw = chosen.gives or "", mw(chosen.gives)
    end
    if info ~= "" then info = sep .. info iw = iw + sepW end
  else
    p.place, p.placeW = nil, 0
    p.placeLeft = place ~= "" or nil
  end
  p.rest, p.restW = info, iw                         -- drawn (ln.rest)
  -- the name: what the place and the rest leave (never less than its share); in the game its right edge is anchored
  -- to the place's left (review L1), this number is the plan's reading of the same edge
  local used = (p.headW or 0) + p.placeW + p.restW
  local left = room - used - ((used > 0) and Z.cutGap or 0) - (p.lv and lvRoom or 0)
  p.nameW = max(nameMin, left)
  p.nameNat = M.width("row", tostring(e.name or ""))
  -- (M1-240) p.nameSure: no width promised to the name could change this plan. A promise is never more than the
  -- name's whole width (V:planCut's head: the least of its natural width and the width it had), and it only raises
  -- the name's floor, `nameMin`. Raised to the most it could be (`most`), would this plan be the same? Yes when the
  -- way chosen still fits (the ways before it did not fit with the lower floor: they do not with a higher one) and
  -- the name already has that much (its width is then what the words leave, at any floor up to `most`). Sums of
  -- numbers the plan already has: no text is measured for it. The two are asked apart because the fit is tested on
  -- the words joined and the name's width is what their parts leave; a client's measure of a joined text need not
  -- be the sum of its parts'. The fallback below every way (`chosen.way` nil) is never sure.
  do
    local most = max(nameMin, min(ceil(p.nameNat), room))
    local sure = most == nameMin
    if not sure and chosen.way then
      local room2 = chosen.way[4] and (room - max(most, nameWhole) - Z.cutGap) or (room - most - Z.cutGap)
      room2 = room2 - (chosen.lv and lvRoom or 0)
      local fits
      if chosen.pw then fits = room2 - chosen.rw - chosen.s >= chosen.pw else fits = chosen.rw <= room2 end
      sure = fits and left >= most
    end
    p.nameSure = sure
  end
  p.nameCut = p.nameNat > p.nameW + 0.5
  if p.tag then
    -- the base name as wide as it is, up to what the tag leaves; the tag against its right edge, whole
    local bw = M.width("row", p.base)
    p.baseW = max(1, min(bw, p.nameW - p.tagW - Z.tailGap))
    p.nameCut = bw > p.baseW + 0.5
  end
  -- An elsewhere destination has priority. Only use spare room after a whole name and level.
  if p.lv and not p.nameCut and e.chain then
    local chain, width, style = chainLabel(M, e)
    local nameW = p.tag and p.baseW + Z.tailGap + p.tagW or p.nameNat
    local level = bracketedLevel(e)
    local levelW = M.width("lv", level)
    if chain and nameW + Z.titleGap + width + levelW <= p.nameW + p.lvSlot then
      p.chain, p.chainW, p.chainStyle, p.lv, p.lvW = chain, width, style, level, levelW
    end
  elseif lvText == "" and not p.nameCut and e.chain then
    -- (M1-237) "Level" switched off (or a quest with no level): the mark follows the whole name itself, in the room
    -- the name leaves
    local chain, width, style = chainLabel(M, e)
    local nameW = p.tag and p.baseW + Z.tailGap + p.tagW or p.nameNat
    if chain and nameW + Z.titleGap + width <= p.nameW then p.chain, p.chainW, p.chainStyle = chain, width, style end
  end
  p.nameH = M.height("row", "X", 1000)
  p.h = Z.rowH
  return p
end

-- (M1-239, the owner 2026-12-18, on a picture of the column: "I think we need to swap the location and the qty on
-- the quest side bar. feels off to read.") An objective's line, left to right: the box, the seller's coin, the
-- words, their count, its bar, and at the row's right end the place. The count is the fact about the words, so it
-- stands against them; the place is where to go, so it has the end of the line.
-- HubCards.BAR_SIDE, ONE word: where the bar stands beside its count.
--   "after"   words, count, bar ("Split Bone Necklace  3 / 25  [==   ]"). The order built: the number reads as the
--             end of the words, and the bar then parts it from the place.
--   "before"  words, bar, count (the order the two had at the row's end before the ticket).
-- What gives way when room is short, in this order: the place is cut by the game's "..." down to its share
-- (SIZE.placeMin, a third of the words' room at most); then the words are cut beside the same count, bar and share
-- as before the ticket. The count and the bar are never cut.
--   q.after     the room the count and the bar take after the words, their gaps with them (0: neither)
--   q.textW     the words' box when anything stands after them: their text's width rounded up plus one (M1-226:
--               what follows is anchored to the text's end); nil: nothing follows, the words have the row (q.wordsW)
--   q.placeW    the room the place has; q.placeCut: its words do not fit it (drawn between two anchors, so the game
--               cuts it); whole, the place is as wide as its text and stands against the row's right edge alone
-- rowW: the row's width; groupW: how far the words, the count and the bar may run (the row, unless said)
HubCards.BAR_SIDE = "after"
local function fitObjective(q, rowW, groupW)
  local Z = HubCards.SIZE
  q.wordsW = max(40, (groupW or rowW) - q.wordsX - q.after)
  q.textW, q.placeW, q.placeCut = nil, nil, nil
  if q.place and groupW then
    -- the place stands beyond what ends the group's room (the faction names, planRewards), whole: the caller's check
    q.textW = max(1, min(ceil(q.wordsNat) + 1, q.wordsW))
    q.placeW, q.placeCut = q.placeNat, false
  elseif q.place then
    -- Preserve the map link even on a long objective. The full place is on its hover.
    local share = min(q.placeNat, Z.placeMin, floor(q.wordsW / 3))
    q.textW = max(1, min(ceil(q.wordsNat) + 1, q.wordsW - Z.placeGap - share))
    q.placeW = max(1, rowW - q.wordsX - q.textW - q.after - Z.placeGap)
    q.placeCut = q.placeNat > q.placeW
  elseif q.after > 0 then
    q.textW = max(1, min(ceil(q.wordsNat) + 1, q.wordsW))
  end
end

-- M1-120. Rewards share the title. Named amounts use the second line for faction names
-- only when that leaves the objective, its bar and the hand-in link clear. Otherwise
-- the condensed amount includes the loss and extra-faction count. All details stay on hover.
local function planRewards(p, card, M)
  local Z = HubCards.SIZE
  card = HubCards.given(card)                        -- (M1-237) what Settings left of what the quest gives
  local right = p.cw - (p.track and (Z.trackBox + Z.clusterGap) or 0)
  local room = p.titleW - Z.titleGap
  local nameMin = min(p.nameNat, max(48, floor(room / 4)))
  if card.tag and card.base then
    nameMin = min(room, max(nameMin, M.width("name", "(" .. card.tag .. ") ") + Z.baseMin))
  end
  if (p.nameKeep or 0) > nameMin then nameMin = min(p.nameKeep, room) end    -- (M1-237) at least what it had with all on
  p.nameMin = nameMin
  if card.reps and #card.reps > 0 then
    local slots, h = HubCards.rewardPlan(card, p.cw, M.width)
    local last = slots[#slots]
    local width = last and last.x + last.w or 0
    if last and last.y == 0 and width + p.nameNat <= room then
      local left = right - width - Z.indent - Z.infoGap
      local q = p.objs and p.objs[1]
      local labelEnd = 0
      for _, s in ipairs(slots) do if s.name then labelEnd = s.x + s.w end end
      -- (M1-239) The first objective shares its line with the faction names: its words, count and bar stop before
      -- them. Its place keeps the card's right end, under the experience and the money, when it fits there whole
      -- (where the count stood before the ticket); else the row ends before the names and the place stands there.
      local free = p.bodyW - (left + Z.infoGap + labelEnd)
      local words = q and q.wordsX + ceil(q.wordsNat) + 1 + q.after or 0
      local place = q and q.place and Z.placeGap + ceil(q.placeNat) or 0
      local under = place > 0 and place <= free
      local hand = p.handY and p.prefixW + Z.handGap + M.width("hand", p.handText) or 0
      if hand <= left and words + (under and 0 or place) <= left then
        p.slots, p.rewardW, p.rewardH = slots, width, h
        if p.handY then p.handRoom = left - p.prefixW - Z.handGap end
        if q then
          if place > 0 and not under then
            q.rowW = left
            fitObjective(q, left)
          else
            fitObjective(q, p.bodyW, left)
          end
        end
      end
    end
  end
  if not p.slots and p.reward ~= "" then
    local failed = card.failed and ink(HubCards.WORDS.failed, Skin().colour("red"))
    local function attempt(text, keep, font)
      if text == "" then return false end
      font = font or "rowInfo"
      local width = ceil(M.width(font, text)) + 2
      if width + keep > room then return false end
      p.reward, p.rewardW, p.rewardFont = text, width, font
      return true
    end
    -- Shorten the label before cutting the title. "+250" is the tightest form
    -- of a single gain. Multiple changes retain their loss and extra-faction count.
    local rep = HubCards.repShort(card)
    local function condensed(value, xp, money, gap)
      local parts = HubCards.gives({ repText = value, reputation = card.reputation,
        xp = xp and card.xp, xpText = xp and card.xpText, money = money and card.money })
      if failed then table.insert(parts, 1, failed) end
      return table.concat(parts, gap)
    end
    -- (M1-236) "100 rep" keeps its word while the same parts one space apart still fit beside the whole title:
    -- the small face's space is wide, and the two-space gaps alone cost it the word at the owner's smallest size
    local full = attempt(p.reward, p.nameNat, "reward") or attempt(p.reward, p.nameNat)
    if not full and not attempt(condensed(rep, true, true, "  "), p.nameNat)
        and not attempt(condensed(rep, true, true, " "), p.nameNat) then
      local value = rep and rep:match("^(%-?[%d.,]+) rep$")
      if value then rep = (value:sub(1, 1) == "-" and "" or "+") .. value end
      local spaced, tight = condensed(rep, true, true, "  "), condensed(rep, true, true, " ")
      if not attempt(spaced, p.nameNat) and not attempt(tight, p.nameNat, "compact") then
        -- (M1-240) From here the name is cut to its floor, and only here does the plan read what the name was
        -- promised (`nameMin`, p.nameKeep): V:planCard asks for the plan "as if nothing were off" only then.
        p.nameSure = false
        if not attempt(spaced, nameMin) and not attempt(tight, nameMin, "compact")
            and not attempt(condensed(rep, true, false, "  "), nameMin) then
          attempt(condensed(rep, false, false, " "), nameMin)
        end
      end
    end
  end
  if p.rewardW then
    p.rewardX, p.rewardY = right - p.rewardW, Z.cardPadY
    p.titleW = room - p.rewardW
  end
  p.nameW = max(1, min(ceil(p.nameNat) + 1, p.titleW))
  -- A same-named quest must remain distinguishable even if the end of the title is cut.
  if p.nameNat > p.nameW and card.tag and card.base then p.name = "(" .. card.tag .. ") " .. card.base end
end

-- A card's plan: every width and height its parts need at this width. -> plan (plan.h the card's height). A folded
-- card is a condensed line (plan.folded, plan.line).
function V:planCard(card, w, keepIn)
  local Z, M = HubCards.SIZE, self.m
  if card.folded == true then
    local p = self:planLine(card, w, true)
    p.folded = true
    return p
  end
  -- (M1-237) A switch never costs a name its letters (as V:planCut): with anything switched off, what the card gives
  -- is fitted beside a name at least as wide as the name was in a plan of the card as if nothing were off.
  -- (M1-240, the second plan; as V:planCut) The card is planned FOR REAL first, promising the name nothing. Only a
  -- plan that had to cut the name to its floor read the promise (planRewards: p.nameSure = false); any other is
  -- the answer as it is. Else the plan "as if nothing were off" is made, and the card planned once more with the
  -- promise only when it is more than the floor the name already had. keepIn: the width promised; nil: find it.
  local keep = keepIn or 0
  if keepIn == nil and anyOff() then
    local first = self:planCard(card, w, 0)
    if first.nameSure then return first end
    asOn = true
    local okG, g = pcall(self.planCard, self, card, w)
    asOn = false
    if okG and isTable(g) and type(g.nameW) == "number" and type(g.nameNat) == "number" then
      keep = ceil(min(g.nameNat, g.nameW))
    end
    if keep <= (first.nameMin or 0) then
      first.nameKeep = keep
      return first
    end
  end
  local p = { w = w, folded = false, nameKeep = keep, nameSure = true }
  local cw = w - Z.edge - 1 - 2 * Z.cardPadX                -- the content's width
  p.cw = cw
  -- (M1-231) the "?" of a ready card, then the name; a card still to do has no mark and its name starts there
  p.mark = HubCards.marked(card)
  local nameX = Z.indent + (p.mark and (Z.mark + Z.markGap) or 0)
  p.kind = sw("kind") and HubCards.kindKey(card) or nil
  if p.kind then p.kindX = nameX nameX = nameX + Z.kindIcon + Z.kindGap end
  cardHeading(p, M, card, nameX)
  p.done = card.done == true
  -- (M1-237) the switches of a card's look, said once in the plan: DONE, the green ground, the box (M1-243: the name's
  -- colour is no switch now: the setting "Name colour", HubCards.nameKey)
  p.doneChip, p.band, p.flat = p.done and sw("done"), p.done and sw("band"), not sw("box")
  local cluster = p.chainW
  if p.doneChip then cluster = cluster + (cluster > 0 and Z.clusterGap or 0) + M.width("done", HubCards.WORDS.done) + 2 * Z.badgePadX end
  p.reward = HubCards.rewardText(card)
  p.track = self:canTrack(card)
  -- Always leave the top right for the track button. Folding keeps it under the pointer.
  if p.track then cluster = cluster + (cluster > 0 and Z.clusterGap or 0) + Z.trackBox end
  p.cluster = cluster
  p.titleW = max(1, cw - p.nameX - (cluster > 0 and (cluster + Z.titleGap) or 0))
  p.nameNat = M.width("name", tostring(card.name or ""))
  p.nameH = M.height("name", "X", 1000)
  p.first = max(Z.titleLine, p.nameH)
  local y = Z.cardPadY + p.first
  local bodyW = cw - Z.indent
  p.bodyW = bodyW
  if p.done then
    local h = sw("handin") and card.handIn or nil    -- (M1-237) "Hand-in line" off: no line (the hover says it)
    if isTable(h) and type(h.who) == "string" and h.who ~= "" then
      local where = (type(h.place) == "string" and h.place ~= "") and h.place or ((type(h.where) == "string" and h.where ~= "") and h.where or nil)
      local who = h.who .. (where and (", " .. where) or "")
      p.handText = who
      p.prefixW = M.width("hand", HubCards.WORDS.handIn)
      local room = max(40, bodyW - p.prefixW - Z.handGap)
      p.handRoom = room
      p.handH = max(Z.reward, M.height("hand", who, room))
      y = y + Z.lineGap
      p.handY = y
      y = y + p.handH
    end
  else
    p.objs = {}
    -- (M1-239) Each line's count stands after its own words (no count column); the place at the row's right end.
    -- On a busy first line planRewards can end the row before the faction names.
    local lineH = M.height("words", "X", 1000)
    p.lineH = lineH
    -- (M1-237) the switches of an objective's line: its count, its bar, its place, its box or tick, the seller's
    -- coin, and whether a finished objective is listed at all
    local countOn, barOn, placeOn, tickOn, coinOn, doneOn = sw("ocount"), sw("bar"), sw("oplace"), sw("tick"), sw("coin"), sw("objdone")
    for _, o in ipairs(objectivesOf(card)) do
      if isTable(o) and (doneOn or o.done ~= true) then
        local q = { objective = o.objective, item = o.item, done = o.done == true, text = tostring(o.text or "") }
        local after = 0
        if not q.done then
          q.count = countOn and countOf(o) or ""
          q.countW = q.count ~= "" and M.width("num", q.count) or 0
          q.bar = barOn and needsBar(o)
          -- the count follows the words, the bar its count (HubCards.BAR_SIDE); with no count the bar follows the words
          if q.count ~= "" or q.bar then after = q.countW + (q.bar and (Z.bar + (q.countW > 0 and Z.barGap or 0)) or 0) end
          if isTable(o.place) and type(o.place.text) == "string" and o.place.text ~= "" then
            -- "Places on objectives" off: the place is not written; a press on the objective's own words shows it
            if placeOn then q.place = o.place else q.press = o.place end
          end
          if not q.press and o.creature and NS.CompendiumMap and NS.CompendiumMap.enabled() then
            q.press = {creature = o.creature, text = "Open creature beside map"}
          end
        end
        q.after = after > 0 and (after + Z.countGap) or 0     -- the count and the bar's room, straight after the words
        q.tick = tickOn
        q.wordsX = tickOn and (Z.box + Z.boxGap) or 0
        local sheet = NS.QuestSheet
        if o.buy and coinOn and isTable(sheet) and isFn(sheet.buyButton) then
          q.buy, q.coin, q.coinX = o.buy, sheet.COIN, q.wordsX   -- where the box's room ends (0 with no tick boxes)
          q.wordsX = q.wordsX + q.coin + sheet.COIN_GAP
        end
        q.wordsNat = M.width("words", q.text)
        q.h = max(Z.box, q.coin or 0, lineH)
        if q.place then
          q.placeNat = M.width("place", q.place.text)
          q.h = max(q.h, M.height("place", "X", 1000))
        end
        fitObjective(q, bodyW)
        if q.placeCut and NS.CompendiumMap and NS.CompendiumMap.enabled() then
          q.placeY = q.h + Z.lineGap
          q.h = q.placeY + M.height("place", "X", 1000)
          q.placeCut = false
          q.textW = max(1, min(ceil(q.wordsNat) + 1, q.wordsW))
        end
        q.have, q.need = tonumber(o.have) or 0, tonumber(o.need) or 0
        y = y + Z.objGap
        q.y = y
        y = y + q.h
        p.objs[#p.objs + 1] = q
      end
    end
  end
  local originalTitleW = p.titleW
  planRewards(p, card, M)
  -- In the redesigned log keep the title readable. When the amounts leave too
  -- little room, give them a line below the objectives, keeping the track box fixed.
  if (p.rewardW or p.doneChip) and not p.slots and p.nameNat > p.nameW and NS.CompendiumMap and NS.CompendiumMap.enabled() then
    p.rewardBelow = p.rewardW ~= nil
    p.rewardY = y + Z.lineGap
    y = p.rewardY + max(Z.reward, M.height(p.rewardFont or "done", "X", 1000))
    p.titleW = originalTitleW
    if p.doneChip and p.nameNat > p.titleW then
      p.doneBelow = true
      local remaining = p.chainW
      if p.track then remaining = remaining + (remaining > 0 and Z.clusterGap or 0) + Z.trackBox end
      p.titleW = max(1, cw - p.nameX - (remaining > 0 and remaining + Z.titleGap or 0))
    end
    p.nameW = min(ceil(p.nameNat) + 1, p.titleW)
    if p.nameNat <= p.nameW then p.name = card.name end
  end
  if p.rewardH then y = max(y, Z.cardPadY + p.rewardH) end
  p.h = ceil(y + Z.cardPadY + 1)                    -- +1: the texts sit one unit below their line's top
  return p
end

function V:build()
  local Z = HubCards.SIZE
  local m = self.model or {}
  local items = {}
  self.gen = self.gen + 1
  local innerW = self:innerW() - Z.scrollW - 4
  local cols, colW = HubCards.columns(innerW)
  self.cols, self.colW = cols, colW
  local y = Z.listTop
  local function note(text)
    local h = floor(self.m.height("note", text, innerW) + 2 * Z.noteGap + 0.5)
    items[#items + 1] = { kind = "note", text = text, x = Z.padX, y = y, w = innerW, h = h }
    y = y + h
  end
  local groups = HubCards.shownGroups(m)
  -- every item's key is unique: the model's own key ("card:<id>", "row:<id>", "goal:<id>") as it is, else the kind,
  -- the group and the quest; a key met twice all the same gets its place in the list after it
  local seen = {}
  local function keyOf(prefix, e, g)
    local k = (type(e.key) == "string" or type(e.key) == "number") and tostring(e.key)
      or (prefix .. tostring(g.key) .. ":" .. tostring(e.quest))
    if seen[k] then seen[k] = seen[k] + 1 k = k .. "#" .. seen[k] else seen[k] = 1 end
    return k
  end
  local here, others, open = 0, 0, 0
  for _, g in ipairs(groups) do
    local n = #(isTable(g.cards) and g.cards or (isTable(g.rows) and g.rows or {}))
    if g.key == "else" or g.key == "elseReady" then others = others + n else here = here + n end
    if not g.folded then open = open + 1 end
  end
  local hereGroups = 0
  for _, g in ipairs(groups) do if g.key == "ready" or g.key == "todo" or g.key == "dungeon" then hereGroups = hereGroups + 1 end end
  if #groups == 0 or (here == 0 and others == 0) then
    note(type(m.empty) == "string" and m.empty ~= "" and m.empty or HubCards.WORDS.empty)
    if (tonumber(m.held) or 0) == 0 and m.known ~= false then note(HubCards.WORDS.emptyMore) end
  else
    -- under All with nothing of this zone (under Done and To do the model hands its own `empty` with no group)
    if not m.finding and hereGroups == 0 and (m.chip or "all") == "all" then note(HubCards.WORDS.noneHere) end
    -- (M1-239: no count column is worked out any more; each count stands after its own words, V:planCard)
    for _, g in ipairs(groups) do
      local list = isTable(g.cards) and g.cards or (isTable(g.rows) and g.rows or {})
      items[#items + 1] = { kind = "head", group = g, key = "group:" .. tostring(g.key), x = Z.padX, y = y, w = innerW, h = Z.groupH }
      y = y + Z.groupH
      if not g.folded and #list > 0 then
        local colY = {}
        for c = 1, cols do colY[c] = y end
        local function least()
          local c = 1
          for k = 2, cols do if colY[k] < colY[c] then c = k end end
          return c, Z.padX + (c - 1) * (colW + Z.colGap)
        end
        local function row(e, c, x)
          -- (M1-095) the rows elsewhere are ONE line each, cut by the game's "..." (V:planCut); goals as before
          local away = g.key == "else" or g.key == "elseReady"
          local plan = away and self:planCut(e, colW) or self:planLine(e, colW, false)
          items[#items + 1] = { kind = "row", row = e, plan = plan, key = keyOf("row:", e, g), group = g.key, x = x, y = colY[c], w = colW, h = plan.h }
          colY[c] = colY[c] + plan.h + Z.rowGap
        end
        if isTable(g.cards) then
          local wasFolded = {}
          -- (M1-237) "Box around a card" off: the cards are told apart by a thin line and stand against each other
          local gap = sw("box") and Z.gap or 0
          for _, e in ipairs(list) do
            if isTable(e) then
              local c, x = least()
              local plan = self:planCard(e, colW)
              if wasFolded[c] and not plan.folded then colY[c] = colY[c] + gap end        -- a box keeps its gap above
              wasFolded[c] = plan.folded == true
              items[#items + 1] = { kind = "card", card = e, plan = plan, key = keyOf("card:", e, g), x = x, y = colY[c], w = colW, h = plan.h }
              -- folded cards stand as close as the rows elsewhere do: one tidy list after "Minimize all"
              colY[c] = colY[c] + plan.h + (plan.folded and Z.rowGap or gap)
            end
          end
        elseif isTable(g.zones) and #g.zones > 0 then
          -- rows cut by zone (the model's `zones`, in its order): a zone's small heading and its rows stay together,
          -- in the column with the least in it; a block with no name (a made-up model's) has no heading
          for _, z in ipairs(g.zones) do
            if isTable(z) and isTable(z.rows) and #z.rows > 0 then
              local c, x = least()
              -- (M1-237) "Zone names" off: no heading; each row says its zone itself (HubCards.rowPlace)
              if sw("zname") and type(z.name) == "string" and z.name ~= "" then
                local zk = "zone:" .. tostring(g.key) .. ":" .. tostring(z.key)
                if seen[zk] then seen[zk] = seen[zk] + 1 zk = zk .. "#" .. seen[zk] else seen[zk] = 1 end
                items[#items + 1] = { kind = "zone", zone = z, key = zk, group = g.key, x = x, y = colY[c], w = colW, h = Z.zoneH }
                colY[c] = colY[c] + Z.zoneH
              end
              for _, e in ipairs(z.rows) do if isTable(e) then row(e, c, x) end end
            end
          end
        else
          for _, e in ipairs(list) do
            if isTable(e) then
              local c, x = least()
              row(e, c, x)
            end
          end
        end
        local bottom = y
        for c = 1, cols do bottom = max(bottom, colY[c]) end
        y = bottom
      end
    end
    if open == 0 and #groups > 0 then note(HubCards.WORDS.allFolded) end
  end
  self.items = items
  self.total = y + Z.listBottom
end

---------------------------------------------------------------------------------------------------------------
-- Placing: the items in view get a widget from their pool; the rest of each pool hides
---------------------------------------------------------------------------------------------------------------

function V:clampOff(off)
  return max(0, min(tonumber(off) or 0, max(0, self.total - self:viewH())))
end

function V:ScrollTo(off)
  local o = self:clampOff(floor((tonumber(off) or 0) + 0.5))
  if o == self.off and self.placedGen == self.gen then return false end
  self.off = o
  self:place()
  return true
end
function V:Scroll(px) return self:ScrollTo(self.off + (tonumber(px) or 0)) end

-- The item whose key is k -> item
function V:itemOf(k)
  for _, it in ipairs(self.items) do if it.key == k then return it end end
  return nil
end

-- Keep an item where it is on screen across a change (a fold): its distance from the list's top is remembered
-- before, and the offset set so it is the same after.
function V:keepPlace(key, change)
  releaseSearch()
  local it = key and self:itemOf(key)
  local screenY = it and (it.y - self.off) or nil
  change()
  self:Paint()
  local now = key and self:itemOf(key)
  if now and screenY then
    self.off = self:clampOff(now.y - screenY)
    self:place()
  end
end

function V:place()
  self:closeMenu()  -- before any button can move, fold or take a different quest
  local Z = HubCards.SIZE
  local viewH = self:viewH()
  self.off = self:clampOff(self.off)
  local off = self.off
  local shown = 0
  -- the pools are keyed by the items' keys: an item still in view keeps its widget (and is not painted again while
  -- the list is the same); the widgets left free take the items that came into view
  local inView, claimed = {}, {}
  for _, it in ipairs(self.items) do
    if it.y + it.h > off and it.y < off + viewH then inView[#inView + 1] = it end
  end
  local byKey = {}
  for kind, pool in pairs(self.pools) do
    for _, wdg in ipairs(pool) do if wdg.key then byKey[kind .. "\1" .. wdg.key] = wdg end end
  end
  local wdgOf = {}
  for i, it in ipairs(inView) do
    local wdg = byKey[it.kind .. "\1" .. tostring(it.key)]
    if wdg and not claimed[wdg] then claimed[wdg] = true wdgOf[i] = wdg end
  end
  local learned = false
  for i, it in ipairs(inView) do
    local wdg = wdgOf[i]
    if not wdg then
      local pool = self.pools[it.kind]
      if it.kind == "card" then
        -- the free card frame that has the objective rows this card needs and the fewest past them (else the one
        -- with the most): scrolling back over cards seen before makes no new row
        local need = #(it.plan.objs or {})
        for _, w in ipairs(pool) do
          if not claimed[w] then
            local has, best = #w.objs, wdg and #wdg.objs or nil
            if not wdg or (has >= need and (best < need or has < best)) or (has < need and best < need and has > best) then wdg = w end
          end
        end
      else
        for _, w in ipairs(pool) do if not claimed[w] then wdg = w break end end
      end
      if not wdg then
        wdg = self["new_" .. it.kind](self)
        pool[#pool + 1] = wdg
      end
      claimed[wdg] = true
    end
    call(wdg.f, "ClearAllPoints")
    call(wdg.f, "SetPoint", "TOPLEFT", self.body, "TOPLEFT", it.x, -(it.y - off))
    call(wdg.f, "SetSize", it.w, it.h)
    if wdg.item ~= it or wdg.gen ~= self.gen then
      wdg.item, wdg.gen, wdg.key = it, self.gen, it.key
      local okP, more = pcall(self["paint_" .. it.kind], self, wdg, it)
      if not okP then caught("Your quests: a " .. it.kind, more) elseif more == true then learned = true end
    end
    self:mouseFor(wdg, it)
    call(wdg.f, "Show")
    shown = shown + 1
  end
  for _, pool in pairs(self.pools) do
    for _, w in ipairs(pool) do
      if not claimed[w] then call(w.f, "Hide") w.item, w.key = nil, nil end
    end
  end
  -- a shown text taller than its plan (the hidden measurer was wrong): its height is learned, the list planned again
  -- once with it (review S06 SF2)
  if learned and not self.relaying then
    self.relaying = true
    guard("Your quests: planned again", function() self:build() self:place() end)
    self.relaying = false
    return
  end
  -- the scroll bar: shown only when the list is longer than the column
  local over = self.total > viewH
  call(self.track, over and "Show" or "Hide")
  if over then
    local trackH = viewH - 4
    local th = max(Z.thumbMin, floor(trackH * viewH / self.total))
    local y = floor((trackH - th) * off / max(1, self.total - viewH) + 0.5)
    self.thumbH = th
    call(self.thumb, "ClearAllPoints")
    call(self.thumb, "SetPoint", "TOPRIGHT", self.body, "TOPRIGHT", -2, -(2 + y))
    call(self.thumb, "SetHeight", th)
    call(self.thumb, "Show")
  else
    call(self.thumb, "Hide")
  end
  if self.titleHover then
    local it = self.titleHover.item
    if not it or (it.card or it.row).quest ~= self.titleQuest then self:leaveTitle(self.titleHover) end
  end
  self:highlight(self.matches)
  self.placedGen = self.gen
  local frames = 0
  for _, pool in pairs(self.pools) do frames = frames + #pool end
  self.view = { items = #self.items, shown = shown, total = self.total, off = off, viewH = viewH, cols = self.cols,
    colW = self.colW, pools = { card = #self.pools.card, head = #self.pools.head, zone = #self.pools.zone, row = #self.pools.row, note = #self.pools.note },
    frames = frames, made = HubCards.made, estimated = self.m.estimated, clips = self.clips, over = over }
end

-- A control of the list takes the mouse only while it lies wholly in the list's view (review S06 MF2): one half
-- under the header (or past the column's foot) is a picture until it is scrolled in, whether or not a client lets a
-- clipped frame take the mouse. top, bottom: the control's band in its item, from the item's top.
function V:whole(it, top, bottom)
  return it.y + top - self.off >= -0.01 and it.y + bottom - self.off <= self:viewH() + 0.01
end
local function mouse(f, on) if f then call(f, "EnableMouse", on == true) end end
function V:mouseFor(wdg, it)
  local Z, p = HubCards.SIZE, it.plan
  if it.kind == "head" then
    mouse(wdg.f, self:whole(it, 0, it.h))
  elseif it.kind == "zone" then
    mouse(wdg.f, wdg.link ~= nil and self:whole(it, 0, it.h))
  elseif it.kind == "row" then
    local on = self:whole(it, 0, it.h)
    mouse(wdg.nameB, on)
    mouse(wdg.chainB, on and p.chain ~= nil)
    mouse(wdg.trackB, on and p.track == true)
  elseif it.kind == "card" and p.folded then
    local on = self:whole(it, 0, it.h)
    mouse(wdg.line.foldB, on)
    mouse(wdg.line.nameB, on)
    mouse(wdg.line.chainB, on and p.chain ~= nil)
    mouse(wdg.line.trackB, on and p.track == true)
  elseif it.kind == "card" then
    local title = self:whole(it, Z.cardPadY, Z.cardPadY + p.first)
    mouse(wdg.foldB, title)
    mouse(wdg.nameB, title)
    mouse(wdg.chainB, title and p.chain ~= nil)
    mouse(wdg.trackB, p.track and self:whole(it, 0, Z.trackH))
    mouse(wdg.handB, p.handY ~= nil and self:whole(it, p.handY, p.handY + p.handH))
    for i, q in ipairs(p.objs or {}) do
      local o = wdg.objs[i]
      if o then mouse(o.placeB, q.place ~= nil and self:whole(it, q.y, q.y + q.h)) end
      if o and o.pressB then mouse(o.pressB, q.press ~= nil and self:whole(it, q.y, q.y + q.h)) end
      if o and o.target then mouse(o.target.b, q.item ~= nil and self:whole(it, q.y, q.y + q.h)) end
      if o and o.buy then mouse(o.buy, q.buy ~= nil and self:whole(it, q.y, q.y + q.coin)) end
    end
  end
end

---------------------------------------------------------------------------------------------------------------
-- Presses (each called from a click only; none acts on a quest)
---------------------------------------------------------------------------------------------------------------

local function ask(src, fn, ...)
  if isTable(src) and isFn(src[fn]) then
    local ok, r = pcall(src[fn], ...)
    if not ok then caught("Your quests: " .. fn, r) end
    return ok and r
  end
  return false
end

function V:pressFold(card, key)
  if not isTable(card) then return end
  local src = self:source()
  self:keepPlace(key, function() ask(src, "fold", card.quest, not card.folded) end)
end

function V:pressGroup(g)
  if not isTable(g) then return end
  local src = self:source()
  self:keepPlace("group:" .. tostring(g.key), function()
    if self.model.finding then self.searchFolds[g.key] = not g.folded
    else ask(src, "foldGroup", g.key, not g.folded) end
  end)
end

-- the item at the list's top keeps its place
function V:topKey()
  for _, it in ipairs(self.items) do if it.y + it.h > self.off then return it.key end end
  return nil
end

function V:pressFoldAll()
  local src = self:source()
  local m = self.model or {}
  -- the first group heading in view keeps its place on screen (the cards fold into the groups around it); with no
  -- heading in view, the item at the list's top
  local key
  for _, it in ipairs(self.items) do
    if it.kind == "head" and it.y >= self.off and it.y < self.off + self:viewH() then key = it.key break end
  end
  self:keepPlace(key or self:topKey(), function() ask(src, "foldAll", not m.allFolded) end)
end

function V:pressChip(key)
  releaseSearch()
  local src = self:source()
  ask(src, "setChip", key)
  self.off = 0
  self:Paint()
end

-- zone: an elsewhere row's zone (its zoneKey), as Panel.rowClick opens an elsewhere row there; nil for this zone's
function V:openQuest(id, zone)
  releaseSearch()
  local st = self:state()
  if type(id) == "number" and isTable(st) and isFn(st.openQuest) then st:openQuest(id, zone) end
end

-- a place on our map (NS.Hub.showOnMap); what it refuses is said in chat, as the contract asks of its caller
function V:showPlace(at, label)
  releaseSearch()
  local Hub = NS.Hub
  if not (isTable(at) and isTable(Hub) and isFn(Hub.showOnMap)) then return false end
  local ok, why = Hub.showOnMap({ zone = at.zone, map = at.map, x = at.x, y = at.y, label = label })
  if not ok then say(why) end
  return ok
end

function V:pressHandIn(card)
  releaseSearch()
  local h = isTable(card) and card.handIn
  if not isTable(h) then return end
  if h.link and NS.CompendiumMap and not (h.at and isFn(IsShiftKeyDown) and IsShiftKeyDown()) then
    if NS.CompendiumMap.beside(h.link.id, h.who) then return true end
  end
  if isTable(h.at) then return self:showPlace(h.at, h.place or h.where or h.who) end
  local Hub = NS.Hub
  if isTable(h.link) and isTable(Hub) and isFn(Hub.go) then Hub.go(h.link.kind, h.link.id) end
end

-- The track box (M1-078-D1 line 21, recommended: kept). ONE control, on every open card and (the owner, 2026-12-14:
-- "There needs to be a track/untrack button for the in your log elsewhere for each quest can be small on the right
-- hand side") on every condensed line: a row elsewhere, a folded card. Its press is in the box's OnClick
-- (NS.Panel.rowClick with shift = true: the same call as a shift-click on the old list's row), written once, in
-- V:newTrackBox; these only read. e: a card or a row (both carry `quest` and `name`).
function V:trackRow(e) return { id = e.quest, name = e.name } end
function V:canTrack(e)
  local P = NS.Panel
  if not trackBoxOn() then return false end           -- (M1-237) "Track box" off: Track stays in the name's menu
  if not (isTable(e) and type(e.quest) == "number" and isTable(P) and isFn(P.canTrack) and isFn(P.rowClick)) then return false end
  local ok, yes = pcall(P.canTrack, self:trackRow(e), self:env())
  return ok and yes == true
end
-- the model's own `tracked` (true | false; nil = the game's tracking is not known: the box shows no state)
function V:tracked(e)
  if isTable(e) and e.tracked ~= nil then return e.tracked == true end
  local P = NS.Panel
  if not (isTable(P) and isFn(P.tracked)) then return false end
  local ok, yes = pcall(P.tracked, self:trackRow(e), self:env())
  return ok and yes == true
end
-- the quest a widget draws now: its item's card or row
local function questOf(host)
  local it = isTable(host) and host.item or nil
  return it and (it.card or it.row) or nil
end

-- The catcher owns Escape, outside clicks and window close. A log event can precede the next paint.
local menuOwner
function V:closeMenu()
  if menuOwner == self then return NS.Window.popupClose(self.menu.frame) end
end
local function logChanged()
  if menuOwner then menuOwner:closeMenu() end
end
if isFn(NS.on) then
  for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
    NS.on(event, logChanged)
  end
end
if isTable(NS.Game) and isFn(NS.Game.onTrack) then NS.Game.onTrack(logChanged) end

local function held(id, env)
  return type(id) == "number" and isTable(env) and env.mine ~= false and isTable(env.log) and env.log[id] ~= nil
    and isTable(NS.Game) and isFn(NS.Game.logIndexOf) and NS.Game.logIndexOf(id) ~= nil
end

function V:newMenu()
  local K = Skin()
  local f = frame("Frame", self.frame)
  call(f, "Hide")
  call(f, "SetClampedToScreen", true)
  call(f, "EnableMouse", true)
  call(rect(f, K.C.hubPanel, "BACKGROUND"), "SetAllPoints", f)
  K.edge(f, K.C.hubLine)
  local m = { frame = f, head = K.text(f, "line", K.C.hubGold) }
  call(m.head, "SetPoint", "TOPLEFT", f, "TOPLEFT", 10, -9)
  call(m.head, "SetWidth", 220)
  call(m.head, "SetWordWrap", true)
  m.bar = NS.QuestSheet.actions(f, {
    menu = true,
    dismiss = function(id)
      local current = m.owner and questOf(m.owner)
      local valid = current and current.quest == id and held(id, self:env())
      return self:closeMenu() and valid
    end,
    changed = function()
      local st = self:state()
      if st and isFn(st.emit) then st:emit(NS.State.scopes("list", "marks", "box")) end
    end,
  })
  call(m.bar.frame, "SetWidth", 224)
  call(m.bar.frame, "SetPoint", "TOPLEFT", m.head, "BOTTOMLEFT", -2, -8)
  if NS.CompendiumMap then
    local label
    m.full, label = newHug(f, "Full quest page", HubCards.FONT.chip, function()
      local current = m.owner and questOf(m.owner)
      if current and NS.CompendiumMap.enabled() and self:closeMenu() then
        NS.Hub.go("quest", current.quest)
      end
    end)
    call(label, "SetPoint", "TOPLEFT", m.bar.frame, "BOTTOMLEFT", 8, -7)
  end
  function m.closed()
    menuOwner, m.owner = nil, nil
    m.bar:paint(nil, {})
    untip()
  end
  return m
end

function V:openMenu(owner, anchor, e, env)
  local win = NS.Window
  if not (isTable(win) and isFn(win.popup) and held(e.quest, env)) then return end
  releaseSearch()
  untip()
  self:closeMenu()
  self.menu = self.menu or self:newMenu()
  local m = self.menu
  call(m.head, "SetText", tostring(e.name) .. "  #" .. e.quest) -- already tagged by the list model
  local height = m.bar:paint(e.quest, env, 224)
  local h = Skin().textHeight(m.head, "line") + 25 + height
  if m.full then
    local enabled = NS.CompendiumMap.enabled()
    call(m.full, enabled and "Show" or "Hide")
    if enabled then h = h + 28 end
  end
  call(m.frame, "SetSize", 240, h)
  call(m.frame, "ClearAllPoints")
  if owner.item.y - self.off + h + 30 > self:viewH() then
    call(m.frame, "SetPoint", "BOTTOMLEFT", anchor, "TOPLEFT", 0, 3)
  else
    call(m.frame, "SetPoint", "TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
  end
  if not win.popup(m.frame, m.closed, "quest actions") then m.closed() return end
  menuOwner, m.owner = self, owner
  local ok, level = call(m.frame, "GetFrameLevel")
  if ok and type(level) == "number" then
    call(m.bar.frame, "SetFrameLevel", level + 1)
    if m.full then call(m.full, "SetFrameLevel", level + 1) end
    for _, b in pairs(m.bar.btn) do call(b, "SetFrameLevel", level + 2) end
  end
end

function V:pressTitle(owner, anchor, button)
  local e = questOf(owner)
  if not e then return end
  local env = self:env()
  if button == "RightButton" then return self:openMenu(owner, anchor, e, env) end
  if button and button ~= "LeftButton" then return end
  if isFn(IsShiftKeyDown) then
    local ok, shift = pcall(IsShiftKeyDown)
    if ok and (shift == true or shift == 1) then
      if held(e.quest, env) and isFn(NS.Game.questChatLink) then NS.Game.questChatLink(e.quest) end
      return
    end
  end
  self:pressLine(owner.item)
end

function V:titleClicks(b, owner)
  call(b, "RegisterForClicks", "LeftButtonUp", "RightButtonUp")
  call(b, "SetScript", "OnClick", function(me, button) guard("Your quests: title", self.pressTitle, self, owner, me, button) end)
end

local function trackEdge()
  return (NS.Panel and NS.Panel.TRACK_EDGE) or Skin().C.hubLine
end

-- M1-135: a faint rule in the empty box's tone, independent of tracking and quest state.
local function cardStrip(f)
  local t = rect(f, trackEdge(), "BORDER", 2, 0.25)
  call(t, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(t, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(t, "SetWidth", HubCards.SIZE.edge)
  return t
end

-- Both card and shelf buttons read the current pooled row and the current log at the instant of a press.
function V:newTrackBox(parent, host, w)
  HubCards.newTrackBox(parent, w, function()
    local e = questOf(host)
    if e and self:canTrack(e) then return self:state(), self:trackRow(e), self:env() end
  end, function() self:Paint() end)
end

function HubCards.newTrackBox(parent, w, read, repaint)
  local Z, C = HubCards.SIZE, Skin().C
  local tb = frame("Button", parent)
  w.trackB = tb
  call(tb, "SetSize", Z.trackW, Z.trackH)
  call(tb, "SetPoint", "TOPRIGHT", parent, "TOPRIGHT", 0, 0)
  local face = frame("Frame", tb)
  w.trackFace = face
  call(face, "SetSize", Z.trackBox, Z.trackBox)
  call(face, "SetPoint", "RIGHT", tb, "RIGHT", -Z.lineRight, 0)
  call(face, "EnableMouse", false)
  call(rect(face, C.hubWell, "BACKGROUND"), "SetAllPoints", face)
  local edge = Skin().edge(face, trackEdge())
  w.trackEdge = edge
  -- (M1-231) Tracked: the square FILLED with the quest's colour, no check mark. One plain texture inside the
  -- outline; the outline takes the same colour (boxColour), so the 12 px square reads as one block of colour, and
  -- the outline is what changes under the pointer (HubCards.hoverRim). `on` is shown only while the quest is tracked.
  local on = frame("Frame", face)
  w.trackOn = on
  call(on, "SetAllPoints", face)
  call(on, "EnableMouse", false)
  w.trackFill = rect(on, C.gold, "ARTWORK")
  call(w.trackFill, "SetPoint", "TOPLEFT", on, "TOPLEFT", 1, -1)
  call(w.trackFill, "SetPoint", "BOTTOMRIGHT", on, "BOTTOMRIGHT", -1, 1)
  call(tb, "EnableMouse", true)
  if isFn(tb.SetScript) then
    -- the press, guarded as every other (a raise goes to NS.caught, not to the game's error frame); written on the
    -- OnClick line itself so tests/lua/noauto_test.lua rule 6 reads the call inside the OnClick closure
    tb:SetScript("OnClick", function() releaseSearch() guard("Your quests: the track box", function() local st, row, env = read() if row then NS.Panel.rowClick(st, row, env, true) end end) guard("Your quests: the track box", repaint) end)
    tb:SetScript("OnEnter", function(me)
      w.trackHover = true
      Skin().edgeColour(edge, HubCards.hoverRim(w.trackRim ~= nil))
      local _, row, env = read()
      local P = NS.Panel
      if row and isTable(P) and isFn(P.trackTip) then
        local ok, rows = pcall(P.trackTip, row, env)
        if ok then tip(me, rows) end
      end
    end)
    tb:SetScript("OnLeave", function()
      w.trackHover = nil
      Skin().edgeColour(edge, w.trackRim or trackEdge())     -- back to what the box shows: its fill, or the empty outline
      untip()
    end)
  end
end

-- (M1-231) The owner's other look, for ONE comparison picture (hub-cards-box-letter): true writes the quest's letter
-- (the one its flags carry on the map, Marks.initials) dark on the filled square. Not built further than the
-- picture needs: the square stays 12 px, so two letters ("MM", a log past 26 quests) are drawn smaller. Only a box
-- filled with the map's colour carries a letter (a quest with no mark on the map has no flag to match).
HubCards.TRACK_LETTER = false
HubCards.LETTER_INK = { 0.04, 0.07, 0.10 }

-- A tracked quest with NO mark on the map shown: its box is filled with the box's own outline tone (Panel.TRACK_EDGE,
-- a quiet bronze the kit already has), so the bright squares are exactly the quests with marks on this map. ONE word
-- to change: HubCards.NO_MARK = NS.Skin.C.gold gives back the gold the check had (M1-135). Gold was not kept: filled,
-- it cannot be told from the map's seventh colour (amber, Marks.SPOT_COLOURS[7]), so a quest with nothing on the map
-- looked like the seventh quest's flags (picture M1-231-no-mark-looks).
HubCards.NO_MARK = nil
function HubCards.noMark() return HubCards.NO_MARK or trackEdge() end

-- (M1-231, review L3) The outline while the pointer is on the box. No one colour shows on a white fill and on the
-- empty dark box, so there are two: a FILLED box gets a dark outline (3:1 or more against each of the map's eight
-- colours and the bronze: the square draws in by a pixel all round), the EMPTY box the gold it always had (against
-- the dark well and the bronze outline at rest). Gold on a filled box was dropped: on the map's amber it is at most
-- 0.11 from the fill in any channel. Pinned in tests/lua/hubcards_mock.lua.
HubCards.HOVER_INK = { 0.04, 0.07, 0.10 }
function HubCards.hoverRim(filled)
  return filled and HubCards.HOVER_INK or Skin().C.hubGold
end

-- is the pointer still on this box? The flag is the OnEnter/OnLeave pair's; the client is asked too where it can
-- say, so a pooled line hidden under the pointer never keeps a hover outline
local function hovered(w)
  if w.trackHover ~= true then return false end
  local b = w.trackB
  if isTable(b) and isFn(b.IsMouseOver) then
    local ok, over = pcall(b.IsMouseOver, b)
    if ok and over == false then w.trackHover = nil return false end
  end
  return true
end

-- The fill and, while the quest is tracked, the outline in the same colour. c: the colour; on: tracked. (Review L4)
-- a paint while the pointer is on the box keeps the hover outline, in the colour for what the box now shows.
local function boxColour(w, c, on)
  local old = w.trackColour
  if not (old and old[1] == c[1] and old[2] == c[2] and old[3] == c[3]) then
    w.trackColour = c
    Skin().fill(w.trackFill, c)
  end
  w.trackRim = on and c or nil
  Skin().edgeColour(w.trackEdge, hovered(w) and HubCards.hoverRim(on) or w.trackRim or trackEdge())
end

local function boxLetter(w, letter)
  if not (HubCards.TRACK_LETTER == true and type(letter) == "string" and letter ~= "") then
    if w.trackLetter then call(w.trackLetter, "Hide") end
    return
  end
  if not w.trackLetter then
    w.trackLetter = Skin().text(w.trackOn, "chain", HubCards.LETTER_INK)
    call(w.trackLetter, "SetPoint", "CENTER", w.trackOn, "CENTER", 0, 0)
    call(w.trackLetter, "SetWordWrap", false)
  end
  Skin().font(w.trackLetter, HubCards.FONT.done[1], #letter > 1 and 8 or 10)
  call(w.trackLetter, "SetText", letter)
  call(w.trackLetter, "Show")
end

-- the quest's letter on the map (the letter variant only: the whole log's letters, worked out once a paint)
function V:letterOf(e)
  if HubCards.TRACK_LETTER ~= true then return nil end
  if not self.letters then
    local Mk = NS.Marks
    local ok, t = pcall(function() return Mk.initials(self:env()) end)
    self.letters = ok and isTable(t) and t or {}
  end
  return self.letters[e.quest]
end

-- The map places its marks after the cards, and can add colours later for neighbouring zones.
-- Update just the boxes already in view, without rebuilding the list or reading quest data.
-- (M1-231, review S1) What the window hands in is KEPT (v.mapCols: the colours of the map as shown; false: the map
-- shown has no quest marks, as the continent's), and the column's own paints fill from it (V:paintTrackBox). ONE
-- source for both paints: before, a map with no marks painted every box in the no-mark tone and the column's next
-- repaint asked Panel.trackColour for the ZONE and brought the zone's colours back.
function HubCards.mapColours(f, colours)
  local v = views[f]
  if not v then return end
  v.mapCols = isTable(colours) and colours or false
  for _, pool in ipairs({ v.pools.card, v.pools.row }) do
    for _, w in ipairs(pool) do
      local it = w.item
      if it and it.plan.track then
        local e = it.card or it.row
        if v:tracked(e) then
          local box = it.plan.folded and w.line or w
          local c = colours and colours[e.quest]
          boxColour(box, c or HubCards.noMark(), true)
          boxLetter(box, c and v:letterOf(e) or nil)
        end
      end
    end
  end
end

-- This quest's colour on the map shown, on each paint, including after a card or line is reused: from what the
-- window last handed in (v.mapCols). Until the window has handed anything in (the first paint of a session, a
-- column drawn with no window) Panel.trackColour is asked, the same hand-out for the zone shown.
function V:paintTrackBox(w, e, show)
  local checked = show and self:tracked(e)
  local told = self.mapCols
  if told ~= nil then
    HubCards.paintTrackBox(w, show, checked, nil, nil, nil, checked and self:letterOf(e) or nil,
      checked and told and told[e.quest] or false)
    return
  end
  HubCards.paintTrackBox(w, show, checked, checked and self:trackRow(e), checked and self:env(), self:state(),
    checked and self:letterOf(e) or nil)
end

-- (M1-231) The colour a tracked quest's box is filled with has ONE source: the map's own hand-out (Marks.lua's
-- `colours`, read through Panel.trackColour -> Marks.colourOf for the zone SHOWN): the colour that quest's flags,
-- small dots and dotted lines have on the map beside the cards. The palette is the map's (Marks.SPOT_COLOURS); none
-- is added here. A tracked quest with NO mark on the map shown (it is elsewhere, it is ready to hand in, or the data
-- has no place for it) has no colour there (Panel.trackColour says so: its second answer is false), and its box is
-- HubCards.noMark(), the quiet bronze of the box's own outline. Why not a colour "of its own": a quest has none.
-- The colours are handed out per MAP, in the log's order, to the quests with places on that map (a log of 40 shares
-- eight). The colour a quest elsewhere has on its OWN zone's map (most rows elsewhere do carry their zone) comes
-- from that other map's hand-out: on the map shown it would be some other quest's flags' colour. So no colour is
-- borrowed or made up. notes/hub-cards.md, "The track box".
-- letter: the quest's letter (the letter variant, HubCards.TRACK_LETTER), drawn only on the map's colour.
-- told: the column's own boxes pass what the window handed in for this quest: its colour on the map shown, or false
-- for none, and so do the shelf's rows (M1-234); nil (nothing told yet) asks Panel.trackColour for the zone shown.
function HubCards.paintTrackBox(w, show, checked, row, env, st, letter, told)
  local c, fromMap = HubCards.noMark(), false
  if told ~= nil then
    if checked and isTable(told) then c, fromMap = told, true end
  elseif checked and isTable(NS.Panel) and isFn(NS.Panel.trackColour) then
    local ok, tc, from = pcall(NS.Panel.trackColour, row, env, isTable(st) and st.zone or nil)
    if ok and isTable(tc) and from == true then c, fromMap = tc, true end
  end
  boxColour(w, c, checked)
  boxLetter(w, checked and fromMap and letter or nil)
  call(w.trackOn, checked and "Show" or "Hide")
  call(w.trackB, show and "Show" or "Hide")
end

---------------------------------------------------------------------------------------------------------------
-- The widgets
---------------------------------------------------------------------------------------------------------------

function V:new_head()
  local C = Skin().C
  local w = {}
  local b = frame("Button", self.body)
  w.f = b
  w.arrow = newArrow(b)
  call(w.arrow.f, "SetPoint", "LEFT", b, "LEFT", 1, 0)
  w.fs = Skin().text(b, "small", C.hubDim)
  Skin().font(w.fs, HubCards.FONT.group[1], HubCards.FONT.group[2])
  call(w.fs, "SetPoint", "LEFT", w.arrow.f, "RIGHT", 6, 0)
  call(b, "EnableMouse", true)
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() if w.item then guard("Your quests: a heading", function() self:pressGroup(w.item.group) end) end end)
  end
  return w
end

-- (M1-243) a group heading's words: its title as the model writes it (sentence case: "Still to do here"), its count
-- after it unless "Counts on headings" is off -> text
function HubCards.headingText(g, n)
  if not isTable(g) then return "" end
  n = tonumber(n) or tonumber(g.n) or #(isTable(g.cards) and g.cards or (isTable(g.rows) and g.rows or {}))
  return tostring(g.title or g.key or "") .. (sw("hcount") and (" " .. tostring(n)) or "")
end

function V:paint_head(w, it)
  local C = Skin().C
  local g = it.group
  local c = g.tone == "good" and C.hubGreen or C.hubDim
  local n = tonumber(g.n) or #(isTable(g.cards) and g.cards or (isTable(g.rows) and g.rows or {}))
  -- (M1-237) "Counts on headings" off: the words alone. (M1-243, the owner's mix) in sentence case as the model
  -- writes them ("Ready to hand in here 2"), no longer in capitals
  call(w.fs, "SetText", HubCards.headingText(g, n))
  Skin().ink(w.fs, c)
  w.arrow.Set(not g.folded, c)
end

-- a zone's small heading in the two groups elsewhere (M1-228: "Ready to hand in, elsewhere" too): the zone's name,
-- its count against the name's right edge, a hairline from the count to the column's edge (each against the one
-- before: no width is guessed). Only resolved redesign zones are interactive.
function V:new_zone()
  local Z, C = HubCards.SIZE, Skin().C
  local w = { f = frame("Button", self.body) }
  call(w.f,"SetScript","OnClick",function()
    if w.item and w.link and NS.CompendiumMap.enabled() then
      releaseSearch()
      NS.Redesign.activate(w.link)
    end
  end)
  call(w.f,"SetScript","OnEnter",function() if w.link then Skin().ink(w.fs,C.hubBlue) end end)
  call(w.f,"SetScript","OnLeave",function() Skin().ink(w.fs,C.hubTitle) end)
  w.fs = Skin().text(w.f, "line", C.hubTitle)                -- (M1-243, the mix) the title colour, no longer gold
  Skin().font(w.fs, HubCards.FONT.zone[1], HubCards.FONT.zone[2])
  call(w.fs, "SetWordWrap", false)
  call(w.fs, "SetPoint", "BOTTOMLEFT", w.f, "BOTTOMLEFT", Z.edge + Z.cardPadX, 2)
  w.n = Skin().text(w.f, "line", C.hubDim)
  Skin().font(w.n, HubCards.FONT.zone[1], HubCards.FONT.zone[2])
  call(w.n, "SetPoint", "BOTTOMLEFT", w.fs, "BOTTOMRIGHT", 6, 0)
  w.rule = rect(w.f, C.hubLine2, "BORDER")
  call(w.rule, "SetHeight", 1)
  -- (review note 10) the hairline starts after the count and stands a whole number of pixels above the heading's
  -- foot (the texts' own foot is 2 up): hung from the count's CENTRE it stood on a half pixel and was drawn or not
  -- by the heading's place
  call(w.rule, "SetPoint", "BOTTOMLEFT", w.n, "BOTTOMRIGHT", 8, Z.zoneRule)
  call(w.rule, "SetPoint", "BOTTOMRIGHT", w.f, "BOTTOMRIGHT", -Z.lineRight, 2 + Z.zoneRule)
  return w
end

function V:paint_zone(w, it)
  local z = it.zone
  w.link = NS.CompendiumMap and NS.CompendiumMap.zoneLink(z.zone)
  Skin().ink(w.fs,Skin().C.hubTitle)
  call(w.fs, "SetText", tostring(z.name or ""))
  call(w.n, "SetText", tostring(tonumber(z.n) or #(isTable(z.rows) and z.rows or {})))
  -- (M1-237) "Zone counts and rules" off: the zone's name alone
  local counts = sw("zcount")
  call(w.n, counts and "Show" or "Hide")
  call(w.rule, counts and "Show" or "Hide")
end

function V:new_note()
  local C = Skin().C
  local w = { f = frame("Frame", self.body) }
  w.fs = Skin().text(w.f, "pgBody", C.hubDim)
  Skin().font(w.fs, HubCards.FONT.note[1], HubCards.FONT.note[2])
  call(w.fs, "SetWordWrap", true)
  call(w.fs, "SetJustifyV", "TOP")
  call(w.fs, "SetPoint", "TOPLEFT", w.f, "TOPLEFT", 0, -HubCards.SIZE.noteGap)
  call(w.fs, "SetPoint", "TOPRIGHT", w.f, "TOPRIGHT", 0, -HubCards.SIZE.noteGap)
  return w
end

function V:paint_note(w, it)
  call(w.fs, "SetWidth", it.w)
  call(w.fs, "SetText", it.text)
end

-- A press on a condensed line's name: the quest opens at the side (an elsewhere row's at its own zone, as
-- Panel.rowClick opens it there)
function V:pressLine(it)
  if not isTable(it) then return end
  if it.kind == "card" then return self:openQuest(it.card.quest) end
  local row = it.row
  local away = it.group == "else" or it.group == "elseReady"
  self:openQuest(row.quest, (away and type(row.zoneKey) == "string") and row.zoneKey or nil)
end

-- The chain mark has its own hover. Always read the quest this pooled row is drawing now. The look is the plan's
-- (chainLabel: HubCards.CHAIN_STYLE, or the words where that look cannot be drawn); a pooled widget is dressed anew
-- on every paint, so one row can be squares and the next words.
local function paintChain(w, p, anchor)
  if not p.chain then
    if w.chainB then call(w.chainB, "Hide") end
    return
  end
  local Z, C = HubCards.SIZE, Skin().C
  if not w.chainB then
    local b = frame("Frame", w.open or w.f)
    w.chainB = b
    w.chainFs = Skin().text(b, "chain", C.hubGold)
    w.chainPips = {}
    call(b, "SetScript", "OnEnter", function(me)
      local row = chainTip(questOf(w.host or w))
      if row then tip(me, { row }) end
    end)
    call(b, "SetScript", "OnLeave", untip)
  end
  local style = p.chainStyle or "part"
  if style == "link" then
    -- the link picture, made the first time it is wanted; "Part 10/12" if the client refuses it
    if not w.chainTried then
      w.chainTried = true
      w.chainArt = Skin().chainLinks(w.chainB)
      if w.chainArt then
        call(w.chainArt, "SetSize", Z.chainIcon, Z.chainIcon)
        call(w.chainArt, "SetPoint", "LEFT", w.chainB, "LEFT", 0, 0)
      end
    end
    if not w.chainArt then style = "part" end
  end
  if w.chainArt then call(w.chainArt, style == "link" and "Show" or "Hide") end
  -- the squares: one a quest of the chain, gold up to this one, each a picture of a known size against the one before
  local at, of = 0, 0
  if style == "steps" then
    at, of = tostring(p.chain):match("^(%d+)/(%d+)$")
    at, of = tonumber(at) or 0, tonumber(of) or 0
  end
  for i = 1, max(of, #w.chainPips) do
    local t = w.chainPips[i]
    if i <= of and not t then
      t = rect(w.chainB, C.hubGold, "ARTWORK")
      call(t, "SetSize", Z.chainPip, Z.chainPip)
      if i == 1 then call(t, "SetPoint", "LEFT", w.chainB, "LEFT", 0, 0)
      else call(t, "SetPoint", "LEFT", w.chainPips[i - 1], "RIGHT", Z.chainPipGap, 0) end
      w.chainPips[i] = t
    end
    if t then
      if i <= of then Skin().fill(t, C.hubGold, i <= at and 1 or HubCards.CHAIN_DIM) end
      call(t, i <= of and "Show" or "Hide")
    end
  end
  if style == "steps" then
    call(w.chainFs, "Hide")
  else
    local font = style == "link" and HubCards.FONT.chain or HubCards.FONT.compact
    Skin().font(w.chainFs, font[1], font[2])
    call(w.chainFs, "ClearAllPoints")
    if style == "link" then call(w.chainFs, "SetPoint", "LEFT", w.chainArt, "RIGHT", Z.chainGap, 0)
    else call(w.chainFs, "SetPoint", "LEFT", w.chainB, "LEFT", 0, 0) end
    call(w.chainFs, "SetText", style == "link" and p.chain or HubCards.WORDS.chainPart:format(p.chain))
    call(w.chainFs, "Show")
  end
  call(w.chainB, "SetSize", p.chainW, Z.chainIcon)
  call(w.chainB, "ClearAllPoints")
  call(w.chainB, "SetPoint", "LEFT", anchor, "RIGHT", Z.titleGap, 0)
  call(w.chainB, "Show")
end

local function paintCardLevel(w, p, x, y)
  if p.lv then
    call(w.lv, "ClearAllPoints")
    call(w.lv, "SetPoint", "TOPLEFT", w.f, "TOPLEFT", x + p.lvX, -y)
    call(w.lv, "SetText", p.lv)
  end
  call(w.lv, p.lv and "Show" or "Hide")
end

-- A condensed line's parts, made on `f` into the table `ln`: a faint green band (a ready quest), the strip at the
-- left edge, the fold arrow (fold = true: a folded card),
-- the mark, the name (a link), and from the right edge: the track box, the DONE chip, the words. host: the widget
-- whose `item` is drawn.
function V:newLine(f, host, ln, fold)
  local Z, C = HubCards.SIZE, Skin().C
  ln.f = f
  if fold then ln.host = host end
  ln.band = rect(f, HubCards.ONE.readyFill, "BACKGROUND")
  call(ln.band, "SetAllPoints", f)
  ln.strip = cardStrip(f)
  if fold then
    local fb = frame("Button", f)
    ln.foldB = fb
    call(fb, "SetSize", Z.fold, Z.rowH)
    call(fb, "SetPoint", "TOPLEFT", f, "TOPLEFT", Z.edge + Z.cardPadX - 2, 0)
    ln.arrow = newArrow(fb)
    call(ln.arrow.f, "SetPoint", "CENTER", fb, "CENTER", 0, 0)
    call(fb, "EnableMouse", true)
    if isFn(fb.SetScript) then
      fb:SetScript("OnClick", function() if host.item then guard("Your quests: fold", function() self:pressFold(host.item.card, host.item.key) end) end end)
      fb:SetScript("OnEnter", function(me) tip(me, { { text = HubCards.WORDS.openTip, colour = Skin().C.hubGold } }) end)
      fb:SetScript("OnLeave", untip)
    end
  end
  ln.mark = Skin().mark(f)
  call(ln.mark.frame, "SetPoint", "TOPLEFT", f, "TOPLEFT", Z.edge + Z.cardPadX + Z.indent, -(Z.rowH - Z.rowMark) / 2)
  ln.kind = Skin().kind(f)
  call(ln.kind.frame, "EnableMouse", false)
  call(ln.kind.frame, "Hide")
  ln.nameB, ln.name = Skin().link(f, "pgBody", C.hubText)
  self:titleClicks(ln.nameB, host)
  Skin().font(ln.name, HubCards.FONT.row[1], HubCards.FONT.row[2])
  call(ln.name, "SetWordWrap", true)
  call(ln.name, "SetJustifyV", "TOP")
  if isFn(ln.nameB.SetScript) then
    ln.nameB:SetScript("OnEnter", function(me)
      self:enterTitle(host)
      tip(me, HubCards.lineTip(questOf(host)))
    end)
    ln.nameB:SetScript("OnLeave", function() self:leaveTitle(host) end)
  end
  -- the track box at the right edge, in the line's first row
  self:newTrackBox(f, host, ln)
  -- DONE: dark words on green, the green drawn around the words; placed in paintLine (beside the box's room)
  ln.doneFs = Skin().text(f, "chain", HubCards.ONE.doneText)
  Skin().font(ln.doneFs, HubCards.FONT.done[1], HubCards.FONT.done[2])
  call(ln.doneFs, "SetText", HubCards.WORDS.done)
  ln.doneBg = rect(f, C.hubGreen, "ARTWORK")
  call(ln.doneBg, "SetPoint", "TOPLEFT", ln.doneFs, "TOPLEFT", -Z.badgePadX, 1)
  call(ln.doneBg, "SetPoint", "BOTTOMRIGHT", ln.doneFs, "BOTTOMRIGHT", Z.badgePadX, -1)
  -- the words at the right: ONE string, as wide as its text (no width is set), against the chip or the box's room
  ln.info = Skin().text(f, "line", C.hubDim)
  Skin().font(ln.info, HubCards.FONT.rowInfo[1], HubCards.FONT.rowInfo[2])
  call(ln.info, "SetJustifyH", "RIGHT")
  call(ln.info, "SetWordWrap", false)
  -- (M1-095) a one-line row's place and rest: each its own string, each cut by the game's "..." at its planned width
  ln.place = Skin().text(f, "line", C.hubDim)
  Skin().font(ln.place, HubCards.FONT.rowInfo[1], HubCards.FONT.rowInfo[2])
  call(ln.place, "SetJustifyH", "LEFT")
  call(ln.place, "SetWordWrap", false)
  call(ln.place, "Hide")
  ln.rest = Skin().text(f, "line", C.hubDim)
  Skin().font(ln.rest, HubCards.FONT.rowInfo[1], HubCards.FONT.rowInfo[2])
  call(ln.rest, "SetJustifyH", "RIGHT")
  call(ln.rest, "SetWordWrap", false)
  call(ln.rest, "Hide")
  ln.tail = Skin().text(f, "pgBody", C.hubText)
  Skin().font(ln.tail, HubCards.FONT.row[1], HubCards.FONT.row[2])
  call(ln.tail, "SetWordWrap", false)
  call(ln.tail, "Hide")
  -- (M1-102) a one-line row's level, after the name
  ln.lv = Skin().text(f, "line", C.hubDim)
  local font = fold and HubCards.FONT.cardLv or HubCards.FONT.lv
  Skin().font(ln.lv, font[1], font[2])
  call(ln.lv, "SetWordWrap", false)
  call(ln.lv, "Hide")
  return ln
end

-- (M1-095) a one-line row (V:planCut): from the right margin the track box, the DONE chip, the rest, the place; the
-- name from the mark to the place's left edge (or the rest's, or the chip's room), cut by the game's own "..."
function V:paintCut(ln, e, p)
  local Z = HubCards.SIZE
  local x = Z.lineRight + p.boxRoom
  call(ln.info, "Hide")
  -- every text stands against the one at its right, top to top (DONE's green top is the rest's top line)
  local function hang(fs, gap, dy)
    -- fs's TOPRIGHT against the next text to its right (tops level: the words sit a pixel under the name's top,
    -- dy = 1 lifts the name back); with none, the first words against DONE's left, middle to middle; else the
    -- line's right room (the track box, DONE's width as planned when nothing stands between)
    if ln.nextLeft then call(fs, "SetPoint", "TOPRIGHT", ln.nextLeft, "TOPLEFT", -gap, dy)
    elseif p.doneChip and dy == 0 then call(fs, "SetPoint", "RIGHT", ln.doneBg, "LEFT", -Z.lineChipGap, 0)
    else
      local r = x + (p.doneChip and (p.chipW + Z.lineChipGap) or 0)
      call(fs, "SetPoint", "TOPRIGHT", ln.f, "TOPRIGHT", -(r + gap), -(Z.rowPad + 1) + dy)
    end
  end
  ln.nextLeft = nil
  -- the rest: as wide as its text (no width: the game never cuts it by a rounding), unless the plan cuts it
  call(ln.rest, "ClearAllPoints")
  if (p.rest or "") ~= "" then
    hang(ln.rest, 0, 0)
    call(ln.rest, "SetWidth", p.infoCut and max(1, p.restW) or 0)
    call(ln.rest, "SetText", p.rest)
    call(ln.rest, "Show")
    ln.nextLeft = ln.rest
  else
    call(ln.rest, "Hide")
  end
  -- the place, against the rest's left edge (the " · " is the rest's own first letters); whole: no width of ours
  call(ln.place, "ClearAllPoints")
  if p.place then
    hang(ln.place, 0, 0)
    call(ln.place, "SetWidth", 0)
    call(ln.place, "SetText", (p.head or "") .. p.place)        -- (M1-239) the state, then the place
    call(ln.place, "Show")
    ln.nextLeft = ln.place
  else
    call(ln.place, "Hide")
  end
  -- (M1-102) the level: cut name, it stands against the place (or the rest) and the name ends against it; whole
  -- name, it follows the name's (or the tag's) own right edge (below)
  call(ln.lv, "ClearAllPoints")
  local nameGap = Z.cutGap
  if p.lv then
    call(ln.lv, "SetText", p.lv)
    call(ln.lv, "SetWidth", 0)
    call(ln.lv, "Show")
    if p.nameCut then
      hang(ln.lv, ln.nextLeft and Z.cutGap or 0, 0)
      ln.nextLeft = ln.lv
      nameGap = Z.lvGap
    end
  else
    call(ln.lv, "Hide")
  end
  -- the name: from its x to the next text's left edge less the gap (review L1: anchored, no width of ours); one line,
  -- the game cuts it with its "..."
  call(ln.name, "ClearAllPoints")
  call(ln.name, "SetWordWrap", false)
  call(ln.name, "SetWidth", 0)
  call(ln.name, "SetPoint", "TOPLEFT", ln.f, "TOPLEFT", p.nameX, -Z.rowPad)
  call(ln.tail, "ClearAllPoints")
  if p.tag then
    -- a same-named quest: the base name, its tag after it (whole). Whole, the tag stands against the name's end; cut,
    -- the tag stands against the next text and the name ends against the tag
    call(ln.name, "SetText", p.base)
    call(ln.tail, "SetText", p.tag)
    Skin().ink(ln.tail, p.done and Skin().C.hubGreen or Skin().C.hubText)
    if p.nameCut then
      hang(ln.tail, ln.nextLeft and nameGap or 0, 1)
      call(ln.name, "SetPoint", "TOPRIGHT", ln.tail, "TOPLEFT", -Z.tailGap, 0)
    else
      call(ln.tail, "SetPoint", "TOPLEFT", ln.name, "TOPRIGHT", Z.tailGap, 0)
    end
    call(ln.tail, "Show")
  else
    call(ln.tail, "Hide")
    -- with a whole name and its level, the name is as wide as its text (the level follows it); else it reaches the
    -- next text (the gap only before a text: the box's room has its own). (M1-237) So with a whole name and its
    -- chain mark when the level is switched off: the mark follows the name.
    if not ((p.lv or p.chain) and not p.nameCut) then hang(ln.name, ln.nextLeft and nameGap or 0, 1) end
  end
  if p.lv and not p.nameCut then
    call(ln.lv, "SetPoint", "TOPLEFT", p.tag and ln.tail or ln.name, "TOPRIGHT", Z.lvGap, -1)
  end
end

function V:paintLine(ln, e, p)
  local Z, C = HubCards.SIZE, Skin().C
  local ready = p.done
  call(ln.band, p.band and "Show" or "Hide")
  if ln.arrow then ln.arrow.Set(false, C.hubDim) end
  if p.mark then
    self:questMark(ln, e, Z.rowMark, ready)
    -- where the plan puts it: an open card's place on a line in the wrap way, the left margin on a one-line row
    call(ln.mark.frame, "ClearAllPoints")
    call(ln.mark.frame, "SetPoint", "TOPLEFT", ln.f, "TOPLEFT", p.markX or (Z.edge + Z.cardPadX + Z.indent), -(Z.rowH - Z.rowMark) / 2)
  else
    call(ln.mark.frame, "Hide")
  end
  if p.kind and ln.kind then
    call(ln.kind.frame, "ClearAllPoints")
    call(ln.kind.frame, "SetPoint", "TOPLEFT", ln.f, "TOPLEFT", p.kindX, -(Z.rowH - Z.kindIcon) / 2)
    ln.kind:Set(p.kind, Z.kindIcon)
    call(ln.kind.frame, "Show")
  elseif ln.kind then
    call(ln.kind.frame, "Hide")
  end
  call(ln.name, "SetText", tostring(p.name or e.name or ""))
  Skin().ink(ln.name, ready and C.hubGreen or C.hubText)
  -- from the right edge: the box (its room is kept on every quest's line), the chip, the words
  self:paintTrackBox(ln, e, p.track)
  local x = Z.lineRight + p.boxRoom
  call(ln.doneFs, "ClearAllPoints")
  call(ln.doneFs, "SetPoint", "TOPRIGHT", ln.f, "TOPRIGHT", -(x + Z.badgePadX), -(Z.rowPad + 2))
  call(ln.doneFs, p.doneChip and "Show" or "Hide")
  call(ln.doneBg, p.doneChip and "Show" or "Hide")
  -- a one-line row's mark follows its level, or (the level switched off) its tag or its name
  paintChain(ln, p, p.cut and (p.lv and ln.lv or (p.tag and ln.tail or ln.name)) or ln.name)
  if p.cut then
    self:paintCut(ln, e, p)
    return false
  end
  call(ln.place, "Hide")
  call(ln.rest, "Hide")
  call(ln.tail, "Hide")
  paintCardLevel(ln, p, 0, Z.rowPad)
  if p.fold then call(ln.info, "SetWidth", p.infoW) end
  call(ln.info, p.infoW > 0 and "Show" or "Hide")
  call(ln.name, "ClearAllPoints")
  call(ln.name, "SetWordWrap", not p.fold)
  call(ln.name, "SetPoint", "TOPLEFT", ln.f, "TOPLEFT", p.nameX, -Z.rowPad)
  call(ln.name, "SetWidth", p.nameW)
  call(ln.info, "ClearAllPoints")
  if p.under then call(ln.info, "SetPoint", "TOPRIGHT", ln.f, "TOPRIGHT", -x, -p.infoY)       -- a line of its own
  elseif p.doneChip then call(ln.info, "SetPoint", "RIGHT", ln.doneBg, "LEFT", -Z.lineChipGap, 0)
  else call(ln.info, "SetPoint", "TOPRIGHT", ln.f, "TOPRIGHT", -x, -(Z.rowPad + 1)) end
  call(ln.info, "SetText", p.info)
  if p.fold then return false end
  -- the name read back: taller than its plan is learned (V:place plans the list again once)
  local ok, h = call(ln.name, "GetStringHeight")
  return ok and self.m.learn("row", tostring(e.name or ""), p.nameW, h) or false
end

function V:new_row()
  local w = {}
  self:newLine(frame("Frame", self.body), w, w, false)
  return w
end

local function paintTimer(v, w, title, e)
  if w.timer then call(w.timer, "Hide") end
  if not e.timer then
    if w.timer then
      NS.QuestSheet.stopTimer(w.f)
      w.timer = nil
    end
    return
  end
  if not title.clock then
    local fs = Skin().text(title.open or title.f, "line", Skin().C.hubGold)
    Skin().font(fs, HubCards.FONT.lv[1], HubCards.FONT.lv[2])
    call(fs, "SetWordWrap", false)
    call(fs, "SetPoint", "TOPRIGHT", title.name, "TOPLEFT", -HubCards.SIZE.lvGap, -1)
    title.clock = fs
  end
  w.timer = title.clock
  call(w.timer, "Show")
  NS.QuestSheet.watchTimer(w.f, w.timer, e.quest, v:env(), true)
end

function V:paint_row(w, it)
  paintTimer(self, w, w, it.row)
  return self:paintLine(w, it.row, it.plan)
end

-- a card: its box, left edge, fold arrow, mark, name, chain mark, DONE, reward line, track box, hand-in line,
-- objectives (a pool of rows of its own), all on `w.open`; and `w.line`, the condensed line it is when folded
function V:new_card()
  local Z, C = HubCards.SIZE, Skin().C
  local w = { objs = {}, line = {} }
  local outer = frame("Frame", self.body)
  w.f = outer
  -- The open space in the card participates in the same hover as its title.
  -- No click handler or focus change. Existing child links still own their mouse.
  call(outer, "SetMouseMotionEnabled", true)
  call(outer, "SetScript", "OnEnter", function() self:enterTitle(w) end)
  call(outer, "SetScript", "OnLeave", function() self:leaveTitle(w) end)
  local f = frame("Frame", outer)
  w.open = f
  call(f, "SetAllPoints", outer)
  local lf = frame("Frame", outer)
  call(lf, "SetAllPoints", outer)
  self:newLine(lf, w, w.line, true)
  w.bg = rect(f, HubCards.LOOK.card, "BACKGROUND")
  call(w.bg, "SetAllPoints", f)
  -- (M1-243, the owner's mix) a card on the lit panel: its own lit top, its edge, a soft shadow; no gold bar at its
  -- left (the strip is made, never shown: M1-135's faint rule, kept so the plan's room for it is unchanged)
  w.lit = HubCards.litTop(f, HubCards.LOOK.cardLit)
  w.shadow = HubCards.shadowOf(f)
  w.edge = Skin().edge(f, HubCards.LOOK.cardEdge)
  w.strip = cardStrip(f)
  call(w.strip, "Hide")
  local x0 = Z.edge + Z.cardPadX
  w.x0 = x0
  -- the fold arrow
  local fb = frame("Button", f)
  w.foldB = fb
  call(fb, "SetSize", Z.fold, Z.titleLine)
  call(fb, "SetPoint", "TOPLEFT", f, "TOPLEFT", x0 - 2, -Z.cardPadY)
  w.arrow = newArrow(fb)
  call(w.arrow.f, "SetPoint", "CENTER", fb, "CENTER", 0, 0)
  call(fb, "EnableMouse", true)
  if isFn(fb.SetScript) then
    fb:SetScript("OnClick", function() if w.item then guard("Your quests: fold", function() self:pressFold(w.item.card, w.item.key) end) end end)
    fb:SetScript("OnEnter", function(me)
      if w.item then tip(me, { { text = w.item.card.folded and HubCards.WORDS.openTip or HubCards.WORDS.foldTip, colour = Skin().C.hubGold } }) end
    end)
    fb:SetScript("OnLeave", untip)
  end
  -- the mark and the name (a link: opens the quest at the side)
  w.mark = Skin().mark(f)
  call(w.mark.frame, "SetPoint", "TOPLEFT", f, "TOPLEFT", x0 + Z.indent, -(Z.cardPadY + (Z.titleLine - Z.mark) / 2))
  w.kind = Skin().kind(f)
  call(w.kind.frame, "EnableMouse", false)
  call(w.kind.frame, "Hide")
  w.nameB, w.name = Skin().link(f, "title", C.hubText)
  self:titleClicks(w.nameB, w)
  Skin().font(w.name, HubCards.FONT.name[1], HubCards.FONT.name[2])
  call(w.name, "SetWordWrap", false)
  call(w.name, "SetJustifyV", "TOP")
  call(w.name, "SetPoint", "TOPLEFT", f, "TOPLEFT", x0 + Z.indent + Z.mark + Z.markGap, -(Z.cardPadY + 1))
  if isFn(w.nameB.SetScript) then
    w.nameB:SetScript("OnEnter", function(me)
      self:enterTitle(w)
      if w.item then tip(me, HubCards.cardTip(w.item.card)) end
    end)
    w.nameB:SetScript("OnLeave", function() self:leaveTitle(w) end)
  end
  -- DONE: dark words on green, the green drawn around the words
  w.doneFs = Skin().text(f, "chain", HubCards.ONE.doneText)
  Skin().font(w.doneFs, HubCards.FONT.done[1], HubCards.FONT.done[2])
  call(w.doneFs, "SetText", HubCards.WORDS.done)
  call(w.doneFs, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -(1 + Z.cardPadX + Z.badgePadX), -(Z.cardPadY + 3))
  w.doneBg = rect(f, C.hubGreen, "ARTWORK")
  call(w.doneBg, "SetPoint", "TOPLEFT", w.doneFs, "TOPLEFT", -Z.badgePadX, 2)
  call(w.doneBg, "SetPoint", "BOTTOMRIGHT", w.doneFs, "BOTTOMRIGHT", Z.badgePadX, -2)
  -- The quest level precedes the title. The lowest level is in the hover.
  w.lv = Skin().text(f, "line", C.hubDim)
  Skin().font(w.lv, HubCards.FONT.cardLv[1], HubCards.FONT.cardLv[2])
  call(w.lv, "SetWordWrap", false)
  call(w.lv, "Hide")
  -- The compact fallback when a faction label cannot fit beside the objective.
  w.reward = Skin().text(f, "line", C.hubText)
  Skin().font(w.reward, HubCards.FONT.reward[1], HubCards.FONT.reward[2])
  -- the track box: the same control as a condensed line's (V:newTrackBox)
  self:newTrackBox(f, w, w)
  -- the hand-in line: "Hand in to" and, against its right edge, the person and the place as one link
  w.handFs = Skin().text(f, "line", C.hubDim)
  Skin().font(w.handFs, HubCards.FONT.hand[1], HubCards.FONT.hand[2])
  call(w.handFs, "SetText", HubCards.WORDS.handIn)
  w.handB, w.handLink = Skin().link(f, "line", C.hubBlue, function() if w.item then self:pressHandIn(w.item.card) end end)
  Skin().font(w.handLink, HubCards.FONT.hand[1], HubCards.FONT.hand[2])
  call(w.handLink, "SetWordWrap", true)
  call(w.handLink, "SetJustifyV", "TOP")
  call(w.handLink, "SetPoint", "TOPLEFT", w.handFs, "TOPRIGHT", Z.handGap, 0)
  if isFn(w.handB.SetScript) then
    w.handB:SetScript("OnEnter", function(me)
      local h = w.item and w.item.card.handIn
      if h and h.link and NS.CompendiumMap and NS.CompendiumMap.enabled() then
        return tip(me, { {text = "Open beside map" .. (h.at and " · Shift-click to show location" or ""), colour = Skin().C.hubGold} })
      end
      tip(me, { { text = (isTable(h) and isTable(h.at)) and HubCards.WORDS.placeTip or HubCards.WORDS.pageTip, colour = Skin().C.hubGold } })
    end)
    w.handB:SetScript("OnLeave", untip)
  end
  return w
end

-- one objective row of a card: a box or a tick (pictures, no mouse), the words, their count and its bar after them
-- (M1-239), the place (a link) at the row's right end
function V:newObjective(w)
  local Z, C = HubCards.SIZE, Skin().C
  local o = {}
  local r = frame("Frame", w.open)
  o.f = r
  local box = frame("Frame", r)
  o.box = box
  call(box, "SetSize", Z.box, Z.box)
  call(box, "SetPoint", "LEFT", r, "LEFT", 0, 0)
  call(box, "EnableMouse", false)
  Skin().edge(box, C.hubDim)
  o.tick = Skin().tick(r, Z.tick)
  call(o.tick.frame, "SetPoint", "LEFT", r, "LEFT", -1, 0)
  call(o.tick.frame, "EnableMouse", false)
  if o.tick.tex then call(o.tick.tex, "SetVertexColor", C.hubGreen[1], C.hubGreen[2], C.hubGreen[3], 1) end
  o.words = Skin().text(r, "pgBody", C.hubText)
  Skin().font(o.words, HubCards.FONT.words[1], HubCards.FONT.words[2])
  call(o.words, "SetWordWrap", false)
  call(o.words, "SetJustifyV", "TOP")
  o.strike = rect(r, C.hubFaint, "OVERLAY")
  call(o.strike, "SetHeight", 1)
  o.placeB, o.place = Skin().link(r, "line", C.hubBlue, function()
    local q = o.q
    if q and q.place then self:showPlace(q.place.at, q.place.text) end
  end)
  Skin().font(o.place, HubCards.FONT.place[1], HubCards.FONT.place[2])
  call(o.place, "SetJustifyH", "RIGHT")             -- (M1-239) it stands against the row's right end
  call(o.place, "SetJustifyV", "TOP")
  if isFn(o.placeB.SetScript) then
    -- the place's own words first: on the objective's line the game may have cut them with "..."
    o.placeB:SetScript("OnEnter", function(me)
      local q = o.q
      local rows = {}
      if q and q.place then rows[#rows + 1] = { text = tostring(q.place.text), colour = Skin().C.hubBlue } end
      rows[#rows + 1] = { text = HubCards.WORDS.placeTip, colour = Skin().C.hubGold }
      tip(me, rows)
    end)
    o.placeB:SetScript("OnLeave", untip)
  end
  o.count = Skin().text(r, "pgBody", C.hubText)
  Skin().font(o.count, HubCards.FONT.num[1], HubCards.FONT.num[2])
  call(o.count, "SetJustifyH", "LEFT")              -- (M1-239) after the words: placed on every paint (V:paint_card)
  call(o.count, "SetWordWrap", false)
  local bar = frame("Frame", r)
  o.bar = bar
  call(bar, "SetSize", Z.bar, Z.barH)
  call(bar, "EnableMouse", false)
  call(rect(bar, C.hubWell, "BACKGROUND"), "SetAllPoints", bar)
  Skin().edge(bar, C.hubLine2)
  o.fill = rect(bar, C.hubGold, "ARTWORK")
  call(o.fill, "SetPoint", "TOPLEFT", bar, "TOPLEFT", 1, -1)
  call(o.fill, "SetPoint", "BOTTOMLEFT", bar, "BOTTOMLEFT", 1, 1)
  return o
end

-- (M1-237) "Places on objectives" switched off: the place is not written after the objective, and a press on the
-- objective's own words shows it on our map (NS.Hub.showOnMap, the call the place's own link makes). One button over
-- the words, above the item's own target: its hover is the item's tooltip (when the objective is an item) with the
-- place under it. What it costs: while the switch is off, a shift-click on an item objective's words no longer links
-- the item from the card (tests/lua/noauto_test.lua keeps the item click to its own few callers; the link is on the
-- quest's page). Made only when wanted.
function V:newWordsPress(o, w)
  local b = frame("Button", o.f)
  o.pressB = b
  local okL, lv = call(o.f, "GetFrameLevel")
  call(b, "SetFrameLevel", ((okL and type(lv) == "number") and lv or 0) + 3)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      guard("Your quests: an objective's place", function()
        local q = o.q
        if not (q and q.press) then return end
        if button ~= nil and button ~= "LeftButton" then return end
        -- a shift-click is the game's "link this": it never moves the map (the item's link is on the quest's page
        -- while this button lies over the item's own target)
        if isFn(IsShiftKeyDown) then
          local ok, shift = pcall(IsShiftKeyDown)
          if ok and (shift == true or shift == 1) then return end
        end
        if q.press.creature then return NS.CompendiumMap.beside(q.press.creature, q.text) end
        self:showPlace(q.press.at, q.press.text)
      end)
    end)
    b:SetScript("OnEnter", function(me)
      local q = o.q
      if not (q and q.press) then return end
      Skin().ink(o.words, Skin().C.hubBlue)
      local rows = { { text = tostring(q.text), colour = Skin().C.hubText },
        { text = tostring(q.press.text), colour = Skin().C.hubBlue } }
      if isTable(q.press.at) then rows[#rows + 1] = { text = HubCards.WORDS.placeTip, colour = Skin().C.hubGold } end
      local sheet = NS.QuestSheet
      if q.item and isTable(sheet) and isFn(sheet.itemTip) then
        local ok, drew = pcall(sheet.itemTip, me, q.item, rows)
        if ok and drew == true then return end
      end
      tip(me, rows)
    end)
    b:SetScript("OnLeave", function()
      local q = o.q
      -- back to the colour the words stand in NOW: the gold of a hover on the map stays (as V:highlight inks them)
      if q then Skin().ink(o.words, wordsInk(w, q)) end
      untip()
    end)
  end
  return b
end

function V:paint_card(w, it)
  local Z, C = HubCards.SIZE, Skin().C
  local card, p = it.card, it.plan
  -- folded: the condensed line alone
  call(w.open, p.folded and "Hide" or "Show")
  call(w.line.f, p.folded and "Show" or "Hide")
  paintTimer(self, w, p.folded and w.line or w, card)
  if p.folded then
    -- its objective rows are hidden with the open card: they draw no objective now (a place's press reads `q`)
    for i = 1, #w.objs do call(w.objs[i].f, "Hide") w.objs[i].q = nil end
    return self:paintLine(w.line, card, p)
  end
  local ready = p.done
  -- The card keeps its green ready state independently of tracking.
  -- (M1-237) "Green ground when ready" off: a ready card is boxed as any other (its name stays green). "Box around a
  -- card" off: no ground, no outline and no strip; a hairline under the card tells it from the next (a ready card
  -- keeps its green ground while that switch is on).
  -- (M1-243, the owner's mix) a card that is not green has the card's ground with its lit top and the card's edge; every
  -- boxed card has its soft shadow; the strip at its left is never shown
  local L = HubCards.LOOK
  Skin().fill(w.bg, p.band and HubCards.ONE.readyFill or L.card)
  Skin().edgeColour(w.edge, p.band and HubCards.ONE.readyEdge or L.cardEdge)
  if w.lit then
    HubCards.litFit(w.lit, it.h)
    call(w.lit, (p.band or p.flat) and "Hide" or "Show")
  end
  for _, ring in ipairs(w.shadow or {}) do
    for _, t in pairs(ring) do call(t, p.flat and "Hide" or "Show") end
  end
  if p.flat or w.flatRule then
    if not w.flatRule then
      w.flatRule = rect(w.open, C.hubLine2, "BORDER")
      call(w.flatRule, "SetHeight", 1)
      call(w.flatRule, "SetPoint", "BOTTOMLEFT", w.open, "BOTTOMLEFT", 0, 0)
      call(w.flatRule, "SetPoint", "BOTTOMRIGHT", w.open, "BOTTOMRIGHT", 0, 0)
    end
    call(w.flatRule, p.flat and "Show" or "Hide")
    call(w.bg, (p.flat and not p.band) and "Hide" or "Show")
    for _, t in pairs(w.edge) do call(t, p.flat and "Hide" or "Show") end
  end
  self:paintTrackBox(w, card, p.track)
  w.arrow.Set(true, C.hubDim)
  -- mark and name
  self:questMark(w, card, Z.mark, ready)
  -- the name after the mark, or after a dungeon quest's kind symbol (planCard's nameX)
  call(w.name, "ClearAllPoints")
  call(w.name, "SetPoint", "TOPLEFT", w.f, "TOPLEFT", w.x0 + (p.nameX or (Z.indent + Z.mark + Z.markGap)), -(Z.cardPadY + 1))
  if p.kind then
    call(w.kind.frame, "ClearAllPoints")
    call(w.kind.frame, "SetPoint", "TOPLEFT", w.f, "TOPLEFT", w.x0 + p.kindX, -(Z.cardPadY + (Z.titleLine - Z.kindIcon) / 2))
    w.kind:Set(p.kind, Z.kindIcon)
    call(w.kind.frame, "Show")
  else
    call(w.kind.frame, "Hide")
  end
  call(w.name, "SetText", tostring(p.name or card.name or ""))
  -- (M1-243) the setting "Name colour": the quest yellow (the start) or the colour by level; a ready one stays green
  Skin().ink(w.name, ready and C.hubGreen or Skin().colour(HubCards.nameKey(card.colour)))
  call(w.name, "SetWidth", p.nameW)
  paintCardLevel(w, p, w.x0, Z.cardPadY + 1)
  paintChain(w, p, w.name)
  local edgeX = 1 + Z.cardPadX + (p.track and (Z.trackBox + Z.clusterGap) or 0)
    + (p.rewardW and (p.doneBelow or not p.rewardBelow) and (p.rewardW + Z.titleGap) or 0)
  call(w.doneFs, "ClearAllPoints")
  call(w.doneFs, "SetPoint", "TOPRIGHT", w.f, "TOPRIGHT", -(edgeX + Z.badgePadX), -((p.doneBelow and p.rewardY or Z.cardPadY) + 3))
  call(w.doneFs, p.doneChip and "Show" or "Hide")
  call(w.doneBg, p.doneChip and "Show" or "Hide")
  -- Rewards sit at the right end of the title, before the tracking check.
  local x0 = w.x0 + Z.indent
  w.rewardPool = w.rewardPool or {}
  for i, s in ipairs(p.slots or {}) do
    local o = w.rewardPool[i]
    if not o then
      o = { amount = Skin().text(w.open, "body", C.hubText), label = Skin().text(w.open, "line", C.hubText) }
      w.rewardPool[i] = o
    end
    if s.name then
      Skin().factionPair(w.open, o.amount, o.label, s.amount, s.name, w.x0 + p.rewardX + s.x, p.rewardY, s.w)
    else
      call(o.label, "Hide")
      Skin().font(o.amount, "body", 12)
      call(o.amount, "ClearAllPoints")
      call(o.amount, "SetPoint", "TOPLEFT", w.open, "TOPLEFT", w.x0 + p.rewardX + s.x, -p.rewardY - 1)
      call(o.amount, "SetWidth", s.w)
      call(o.amount, "SetText", s.amount)
      call(o.amount, "Show")
    end
    call(o.amount, "SetWordWrap", false)
    call(o.label, "SetWordWrap", false)
  end
  for i = (p.slots and #p.slots or 0) + 1, #w.rewardPool do
    call(w.rewardPool[i].amount, "Hide")
    call(w.rewardPool[i].label, "Hide")
  end
  if p.rewardW and p.rewardY and not p.slots then
    local font = HubCards.FONT[p.rewardFont]
    Skin().font(w.reward, font[1], font[2])
    call(w.reward, "ClearAllPoints")
    call(w.reward, "SetPoint", "TOPLEFT", w.f, "TOPLEFT", w.x0 + p.rewardX, -p.rewardY - 1)
    call(w.reward, "SetWidth", p.rewardW)
    call(w.reward, "SetJustifyH", "RIGHT")
    call(w.reward, "SetWordWrap", false)
    call(w.reward, "SetText", p.reward)
    call(w.reward, "Show")
  else
    call(w.reward, "Hide")
  end
  -- the hand-in line
  if p.handY then
    call(w.handFs, "ClearAllPoints")
    call(w.handFs, "SetPoint", "TOPLEFT", w.f, "TOPLEFT", x0, -p.handY - 1)
    call(w.handLink, "SetWidth", p.handRoom)
    call(w.handLink, "SetText", p.handText)
    call(w.handFs, "Show")
    call(w.handB, "Show")
  else
    call(w.handFs, "Hide")
    call(w.handB, "Hide")
  end
  -- the objectives
  local objs = p.objs or {}
  for i, q in ipairs(objs) do
    local o = w.objs[i] or self:newObjective(w)
    w.objs[i] = o
    o.q = q
    call(o.f, "ClearAllPoints")
    call(o.f, "SetPoint", "TOPLEFT", w.f, "TOPLEFT", x0, -q.y)
    call(o.f, "SetSize", q.rowW or p.bodyW, q.h)
    local lh = p.lineH or 14
    call(o.box, "ClearAllPoints")
    call(o.box, "SetPoint", "TOPLEFT", o.f, "TOPLEFT", 0, -floor((lh - Z.box) / 2 + 0.5))
    call(o.tick.frame, "ClearAllPoints")
    call(o.tick.frame, "SetPoint", "TOPLEFT", o.f, "TOPLEFT", -1, -floor((lh - Z.tick) / 2 + 0.5))
    -- (M1-237) "Tick boxes" off: neither the box nor the tick (the plan starts the words where they stood)
    call(o.box, (q.done or q.tick == false) and "Hide" or "Show")
    call(o.tick.frame, (q.done and q.tick ~= false) and "Show" or "Hide")
    if q.buy then
      o.buy = NS.QuestSheet.buyButton(o.f, o.buy, q.buy, self:env(), q.coinX or (Z.box + Z.boxGap), 0)
    elseif o.buy then call(o.buy, "Hide") end
    call(o.words, "ClearAllPoints")
    call(o.words, "SetPoint", "TOPLEFT", o.f, "TOPLEFT", q.wordsX, 0)
    call(o.words, "SetWidth", q.textW or q.wordsW)
    call(o.words, "SetText", q.text)
    if NS.QuestSheet and NS.QuestSheet.itemTarget then
      o.target = NS.QuestSheet.itemTarget(o.f, o.target, o.words, q.item, q.text)
    end
    Skin().ink(o.words, q.done and C.hubFaint or C.hubText)
    local barTop = floor((lh - Z.barH) / 2 + 0.5)
    call(o.strike, "ClearAllPoints")
    call(o.strike, "SetPoint", "TOPLEFT", o.words, "TOPLEFT", 0, -floor(lh / 2 + 0.5))
    call(o.strike, "SetWidth", max(1, min(q.wordsW, q.wordsNat)))
    call(o.strike, q.done and "Show" or "Hide")
    -- (M1-239) after the words their count, then its bar (HubCards.BAR_SIDE; "before": the bar, then the count).
    -- Each stands against the one before it: `last` is what the next part is anchored to, `lastDy` how far its top
    -- is under the row's (the bar is a thin picture in the middle of the line, the texts start at its top).
    local hasCount = (q.count or "") ~= ""
    local barFirst = q.bar and hasCount and HubCards.BAR_SIDE == "before"
    local last, lastDy, gap = o.words, 0, Z.countGap
    local function stand(region, dy, isShown)
      call(region, "ClearAllPoints")
      call(region, "SetPoint", "TOPLEFT", last, "TOPRIGHT", gap, lastDy - dy)
      if isShown then last, lastDy, gap = region, dy, Z.barGap end
    end
    if barFirst then stand(o.bar, barTop, true) end
    -- the count: as wide as its text (no width of ours), whole on every line
    call(o.count, "SetWidth", 0)
    call(o.count, "SetText", q.count or "")
    stand(o.count, 0, hasCount)
    call(o.count, hasCount and "Show" or "Hide")
    if not barFirst then stand(o.bar, barTop, q.bar) end
    if q.bar then
      local share = q.need > 0 and max(0, min(1, q.have / q.need)) or 0
      call(o.fill, "SetWidth", max(0.01, (Z.bar - 2) * share))
      call(o.fill, share > 0 and "Show" or "Hide")
      call(o.bar, "Show")
    else
      call(o.bar, "Hide")
    end
    -- the place at the row's right end. Whole: one anchor, as wide as its text. Short of room: its left edge against
    -- the last thing after the words as well, so the game cuts it with its "..." and nothing can lie over the count
    if q.place then
      call(o.place, "ClearAllPoints")
      call(o.place, "SetWordWrap", false)
      call(o.place, "SetPoint", "TOPRIGHT", o.f, "TOPRIGHT", 0, -(q.placeY or 0))
      if q.placeCut then call(o.place, "SetPoint", "TOPLEFT", last, "TOPRIGHT", Z.placeGap, lastDy) end
      call(o.place, "SetText", q.place.text)
      call(o.placeB, "Show")
    else
      call(o.placeB, "Hide")
    end
    -- (M1-237) "Places on objectives" off: the objective's own words are the press (as wide as the words drawn)
    if q.press then
      local b = o.pressB or self:newWordsPress(o, w)
      call(b, "ClearAllPoints")
      call(b, "SetPoint", "TOPLEFT", o.words, "TOPLEFT", 0, 0)
      call(b, "SetSize", max(1, min(q.wordsW, ceil(q.wordsNat))), q.h)
      call(b, "Show")
    elseif o.pressB then
      call(o.pressB, "Hide")
    end
    call(o.f, "Show")
  end
  for i = #objs + 1, #w.objs do call(w.objs[i].f, "Hide") w.objs[i].q = nil end
  -- the shown texts read back: one taller than its plan is learned (V:place plans the list again once)
  local M, learned = self.m, false
  local function back(key, fs, text, width)
    local ok, h = call(fs, "GetStringHeight")
    if ok and M.learn(key, text, width, h) then learned = true end
  end
  back("name", w.name, "X", 1000)
  if p.handY then back("hand", w.handLink, p.handText, p.handRoom) end
  return learned
end

---------------------------------------------------------------------------------------------------------------
-- The slot (notes/hub.md 3.3.2): registered at load; the window builds it when the hub is on
---------------------------------------------------------------------------------------------------------------

function HubCards.viewOf(f) return views[f] end

-- (M1-237) A switch flipped in Settings (or /candle reset): every column that has been painted is painted again at
-- once, from the model as it is now. What stood at the list's top stays where it was on screen (the cards' heights
-- change with a switch); the folds are the model's own and are not touched. No edit box gains or loses the keyboard:
-- nothing here asks for it, and the search box is touched only when it is "Search log" itself that was switched
-- (V:paintHead).
function V:Reshow()
  local key = self:topKey()
  local it = key and self:itemOf(key)
  local screenY = it and (it.y - self.off) or nil
  self:Paint()
  local now = key and self:itemOf(key)
  if now and screenY then
    local off = self:clampOff(now.y - screenY)
    if off ~= self.off then
      self.off = off
      self:place()
    end
  end
end
function HubCards.reshow()
  for _, v in ipairs(made) do
    if v.model then guard("Your quests: a switch", v.Reshow, v) end
  end
end
if isTable(NS.HubCardsData) and isFn(NS.HubCardsData.onShow) then NS.HubCardsData.onShow(HubCards.reshow) end
if isFn(NS.onReset) then pcall(NS.onReset, HubCards.reshow) end

if isTable(NS.Hub) and isFn(NS.Hub.slot) then
  NS.Hub.slot({
    key = "side",
    build = function(parent, host) return HubCards.create(parent, host).frame end,
    layout = function(f, w, h) local v = views[f] if v then v:Layout(w, h) end end,
    paint = function(f, scopes, env) local v = views[f] if v then v:Paint(env) end end,
    hover = function(f, matches) local v = views[f] if v then v:highlight(matches) end end,
    hide = function(f) local v = views[f] if v then v:Hidden() end end,
  })
end
