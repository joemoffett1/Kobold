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
-- Rules it keeps (kobolds-candle/CLAUDE.md): no control here acts on a quest. A press on a card's name is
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

-- The track box on each card: the recommended answer of the owner's open decision M1-078-D1 (line 21). The ticket's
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
HubCards.SIZE = {
  head = 58, countLine = 15, padX = 10, headTop = 7, chipsTop = 31, chipGap = 6, chipPadX = 8, chipPadY = 3,
  listTop = 4, listBottom = 8,
  groupH = 21, zoneH = 18, cardPadX = 6, cardPadY = 4, gap = 4, edge = 3,
  fold = 14, mark = 15, indent = 16, markGap = 5, titleGap = 8, titleLine = 17,
  reward = 14, lineGap = 0, objGap = 1, box = 10, tick = 12, boxGap = 6, bar = 40, barH = 5, barGap = 6, countGap = 8,
  zoneRule = 5,                                    -- a zone heading's hairline: this far above its texts' foot (whole pixels)
  placeGap = 10, handGap = 5,                      -- after an objective's words before its place on the same line; after "Hand in to"
  chainPadX = 4, badgePadX = 5, clusterGap = 5, trackBox = 12,
  lvGap = 5,                                       -- (M1-102) between a name (or its tag) and its levels
  kindIcon = 14, kindGap = 4,                      -- a dungeon quest's kind symbol before its name (2026-12-14)
  -- a condensed line: its height, its text's top, its mark; the gaps before the DONE chip and the track box, the
  -- room at its right end. Its mark stands where an open card's does (edge + cardPadX + indent), the fold arrow of a
  -- folded card where an open card's is: an arrow pressed stays under the pointer.
  rowH = 19, rowPad = 1.5, rowMark = 14, rowGap = 0, lineMarkGap = 5, lineChipGap = 6, infoGap = 7, lineRight = 3,
  noteGap = 4,
  -- (M1-095) a ONE-LINE row elsewhere: its mark this far right of the strip (out at the left margin), the gap
  -- between the name, the place and the rest, the least room a place is drawn in (less: it is in the tooltip only)
  cutMarkX = 3, cutGap = 8, placeMin = 60,
  tailGap = 4, baseMin = 24,                       -- a same-named quest's tag after its cut name; the least name before it
  colMin = 360, colGap = 10, scrollW = 3, wheel = 48, thumbMin = 24,
}
-- The faces: the kit's roles at our sizes (no role is added). Serif = Friz Quadrata, sans = Arial Narrow.
HubCards.FONT = {
  title = { "title", 18 }, count = { "line", 12 }, chip = { "chip", 12 }, group = { "small", 11 }, zone = { "line", 12 },
  name = { "title", 14 }, reward = { "line", 12 }, words = { "pgBody", 12 }, place = { "line", 12 },
  num = { "pgBody", 12 }, chain = { "chain", 10 }, done = { "chain", 10 }, note = { "pgBody", 13 },
  row = { "pgBody", 13 }, rowInfo = { "line", 12 }, hand = { "line", 12 },
  lv = { "line", 11 },                              -- (M1-102) the levels after a card's title and a row's name
}
-- One-off colours of the mock-up's code (not palette variables there either; hub-a-spec.md part 12): the ready card
HubCards.ONE = { readyFill = { 0.110, 0.165, 0.114 }, readyEdge = { 0.184, 0.420, 0.227 }, doneText = { 0.024, 0.129, 0.043 } }
-- Our words. The owner has not read them (handed back with the slice).
HubCards.WORDS = {
  count = "%s of %s in your log", countNoCap = "%s in your log",
  minimize = "Minimize all", open = "Open all",
  empty = "Your quest log is empty.",
  emptyMore = "Quests you can take are on the map and in \"You can take\".",
  noneHere = "None of your quests is in this zone.",
  allFolded = "Every group is folded: press a heading to open it.",
  handIn = "Hand in to", done = "DONE", failed = "Failed", reputation = "reputation", ready = "Ready to hand in",
  progressTip = "%d of %d objectives finished",
  chainTip = "part %d of a chain of %d",
  nameTip = "Open this quest at the side", placeTip = "Show this place on our map", pageTip = "Open its page",
  foldTip = "Fold this card to its first line", openTip = "Open this card",
}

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
  c = floor(c + 0.5)
  local g, s, cc = floor(c / 10000), floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "g" end
  if s > 0 then out[#out + 1] = s .. "s" end
  if cc > 0 then out[#out + 1] = cc .. "c" end
  return table.concat(out, " ")
end

local function hexOf(c)
  local function h(v) return string.format("%02x", max(0, min(255, floor((tonumber(v) or 0) * 255 + 0.5)))) end
  return "ff" .. h(c[1]) .. h(c[2]) .. h(c[3])
end
local function ink(text, c) return "|c" .. hexOf(c) .. text .. "|r" end

-- The experience words: the model's own ready text (`xpText`, notes/hub-cards-data.md: it carries the "~" when the
-- number is an estimate). A model without it gets the plain number (the "~" is the model's to give). "" for none.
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
  if drop ~= "gives" then HubCards.gives(HubCards.givesFor(e, drop), parts) end
  return table.concat(parts, ink(" \194\183 ", C.hubFaint))
end

-- What a line short of room keeps of what a quest gives (review M1, the owner's order: the money leaves first, then
-- the faction's name, then the experience; the reputation's amount stays to the end). drop: nil (all), "money",
-- "short" (no money, "250 rep"), "noxp" (no money, no experience, "250 rep"), "gives" (nothing). -> a table for gives
function HubCards.givesFor(e, drop)
  if not isTable(e) or drop == nil then return e end
  if drop == "gives" then return {} end
  return { xp = drop ~= "noxp" and e.xp or nil, xpText = drop ~= "noxp" and e.xpText or nil,
    reputation = drop ~= "noxp" and e.reputation or nil,
    repText = (drop == "short" or drop == "noxp") and HubCards.repShort(e) or e.repText }
end

-- The reputation words (M1-089): the model's `repText` ("250 Undercity", "~250 Undercity +2": HubCardsData.repText,
-- the "~" already in it); "" for none
function HubCards.repWords(e)
  if isTable(e) and type(e.repText) == "string" and e.repText ~= "" then return e.repText end
  return ""
end

-- The reputation's short form for a one-line row short of room (M1-095): the amount alone, "250 rep" ("~250 rep +2"),
-- the factions in the name's tooltip; nil for none
HubCards.WORDS.rep = "rep"
function HubCards.repShort(e)
  if isTable(e) and type(e.repShort) == "string" and e.repShort ~= "" then return e.repShort end   -- the model's
  local t = HubCards.repWords(e)
  if t == "" then return nil end
  local n = t:match("^(~?%-?[%d,]+)")
  if not n then return t end
  local more = t:match("( %+%d+)$") or ""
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
  local xpw = HubCards.xpWords(e)
  if xpw ~= "" then parts[#parts + 1] = ink(xpw, C.hubXp)
  elseif rep == "" and e.reputation == true then parts[#parts + 1] = ink(HubCards.WORDS.reputation, C.hubDim) end
  local m = HubCards.money(e.money)
  if m ~= "" then parts[#parts + 1] = ink(m, C.hubGold) end
  if rep ~= "" then parts[#parts + 1] = ink(rep, C.hubText) end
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

-- A condensed line's right-hand words, ONE string (each part in its own colour). e: a row elsewhere, a goal row or a
-- folded card. A goal row: its own line (notInGame's label first: the player chose it by name,
-- notes/hub-cards-data.md). A failed quest says "Failed" (red). A ready quest: where it is handed in. One still to
-- do: its zone when the row does not stand under that zone's heading (`showZone`), then how far it is ("2/5").
-- Then the experience (or "reputation") and the money; not these two when `short` (the plan asks for the short
-- words when a name does not fit its line beside them all: the reward is then in the name's tooltip).
function HubCards.lineInfo(e, short)
  local C = Skin().C
  local parts = {}
  if not isTable(e) then return "" end
  if type(e.notInGame) == "string" and e.notInGame ~= "" then parts[#parts + 1] = ink(e.notInGame, Skin().colour("red")) end
  if type(e.line) == "string" and e.line ~= "" then parts[#parts + 1] = ink(e.line, C.hubDim) end
  -- (M1-102) a folded card says its levels first, as the open card does after its title ("33 · min 28")
  if type(e.key) == "string" and e.key:sub(1, 5) == "card:" then
    local lv = HubCards.levelText(e, short)
    if lv ~= "" then parts[#parts + 1] = lv end
  end
  if e.failed then parts[#parts + 1] = ink(HubCards.WORDS.failed, Skin().colour("red")) end
  if e.done == true then
    local where = HubCards.handWhere(e)
    if where then parts[#parts + 1] = ink(where, C.hubDim) end
  else
    -- a dungeon quest still to do says its dungeon as its place, in place of the zone (the zone headings name where
    -- it is handed in; the owner in game, 2026-12-14: "this also isn't showing as a dungeon quest like it should")
    local dg = isTable(e.dungeon) and e.dungeon or nil
    if dg then
      parts[#parts + 1] = ink(tostring(dg.name), C.hubDim)
    elseif e.showZone == true and type(e.zone) == "string" and e.zone ~= "" then parts[#parts + 1] = ink(e.zone, C.hubDim) end
    local pr = HubCards.progressText(e)
    if pr then parts[#parts + 1] = ink(pr, (tonumber(e.progress.done) or 0) > 0 and C.hubText or C.hubDim) end
  end
  if not short then HubCards.gives(e, parts) end
  return table.concat(parts, ink(" \194\183 ", C.hubFaint))
end
HubCards.rowInfo = HubCards.lineInfo               -- the name it had until 2026-12-14

-- A ONE-LINE row's words in two (M1-095, the rows elsewhere): `place`, where it is (a ready quest: where it is handed
-- in, "Ashenvale, Zoram'gar Outpost"; one still to do: its dungeon, or its zone when the row stands under no heading
-- of that zone), and `info`, the rest (a goal's words, "Failed", how far, then what it gives: experience, money,
-- reputation). `drop`: as HubCards.givesFor ("money", "short", "noxp", "gives"; each left out is in the tooltip).
-- -> place ("" none), info ("" none), each ONE string in its colours
function HubCards.lineParts(e, drop)
  local C = Skin().C
  if not isTable(e) then return "", "" end
  local place = nil
  local parts = {}
  if type(e.notInGame) == "string" and e.notInGame ~= "" then parts[#parts + 1] = ink(e.notInGame, Skin().colour("red")) end
  if type(e.line) == "string" and e.line ~= "" then parts[#parts + 1] = ink(e.line, C.hubDim) end
  if e.failed then parts[#parts + 1] = ink(HubCards.WORDS.failed, Skin().colour("red")) end
  if e.done == true then
    place = HubCards.handWhere(e)
  else
    local dg = isTable(e.dungeon) and e.dungeon or nil
    if dg then place = tostring(dg.name)
    elseif e.showZone == true and type(e.zone) == "string" and e.zone ~= "" then place = e.zone end
    local pr = HubCards.progressText(e)
    if pr then parts[#parts + 1] = ink(pr, (tonumber(e.progress.done) or 0) > 0 and C.hubText or C.hubDim) end
  end
  if drop ~= "gives" then HubCards.gives(HubCards.givesFor(e, drop), parts) end
  return place and ink(place, C.hubDim) or "", table.concat(parts, ink(" \194\183 ", C.hubFaint))
end
HubCards.SEP = " \194\183 "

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
    for _, t in ipairs(e.reps) do rows[#rows + 1] = { text = tostring(t) .. " reputation", colour = C.hubText } end
  elseif HubCards.repWords(e) ~= "" then
    rows[#rows + 1] = { text = HubCards.repWords(e) .. " reputation", colour = C.hubText }
  end
  rows[#rows + 1] = { text = W.nameTip, colour = C.hubText }
  return rows
end

-- (M1-102) the level in words and the kinds, added to a tooltip's rows: "Level 33, lowest level 28" (the shelf's
-- words), then each kind ("PvP quest", "Dungeon quest: Scarlet Monastery") and who says so (dim). -> rows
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
  return rows
end

-- The levels drawn after a card's title (M1-102): the quest's level in its difficulty colour, then " · min 28" dim
-- (HubShelfData.levelWords' own words, carried by the model); `short`: the level alone (a one-line row). "" for none.
HubCards.LV_SEP = " \194\183 "
function HubCards.levelText(e, short)
  if not isTable(e) then return "" end
  local C = Skin().C
  local lv = type(e.lvText) == "string" and e.lvText ~= "" and e.lvText or nil
  local mn = not short and type(e.minText) == "string" and e.minText ~= "" and e.minText or nil
  local out = lv and ink(lv, Skin().colour(e.colour or "yellow")) or ""
  if mn then out = out .. (lv and ink(HubCards.LV_SEP, C.hubFaint) or "") .. ink(mn, C.hubDim) end
  return out
end

-- An open card's name tooltip: the name, every faction's reputation (M1-089: several on the card's line show the
-- biggest and "+N"), how to open it
function HubCards.cardTip(c)
  local C = Skin().C
  local rows = { { text = tostring(isTable(c) and c.name or ""), colour = C.hubGold } }
  HubCards.levelKindTip(c, rows)
  if isTable(c) and isTable(c.reps) then
    for _, t in ipairs(c.reps) do rows[#rows + 1] = { text = tostring(t) .. " reputation", colour = C.hubText } end
  end
  rows[#rows + 1] = { text = HubCards.WORDS.nameTip, colour = C.hubText }
  return rows
end

-- The mark of a held quest in a list, and its colour key. The owner's correction of MARKS2 (PLAN.md 7, l. 2631-2637):
-- the grey "?" is the MAP's; in a list a held quest not finished is a "!" ("take"), a ready one a "?" ("turnin"), as
-- Panel.lua and QuestSheet.lua draw them. Both in the model's markColour (Panel.iconColour: yellow whatever the
-- difficulty, the owner's P2-043; the mock-up draws its "!" yellow on the orange quests too, sampled 255,201,0);
-- the NAME keeps the difficulty colour. Any other mark (a goal's) as it is.
function HubCards.markOf(e, ready)
  local mark = (isTable(e) and type(e.mark) == "string") and e.mark or (ready and "turnin" or "progress")
  local colour = isTable(e) and e.colour or nil
  local held = (isTable(e) and type(e.markColour) == "string") and e.markColour or nil
  if mark == "progress" then return "take", held or Skin().heldColour(mark, colour or "yellow") end
  if mark == "turnin" then return "turnin", held or Skin().heldColour(mark, colour or "yellow") end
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
  local function keep(which, k, val)
    if m.kept >= CACHE_MAX then m.cacheW, m.cacheH, m.kept = {}, {}, 0 end
    m[which][k] = val
    m.kept = m.kept + 1
  end
  -- the natural width of one line
  function m.width(key, text)
    text = tostring(text or "")
    if text == "" then return 0 end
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
  local function paint(on)
    Skin().fill(bg, on and C.hubAccent or C.hubChip)
    Skin().edgeColour(edge, on and C.hubAccent or C.hubLine)
    Skin().ink(fs, on and C.hubOnAccent or C.hubDim)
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

function HubCards.create(parent, host, opts)
  opts = opts or {}
  local Z, C = HubCards.SIZE, Skin().C
  local v = setmetatable({ host = host or {}, data = opts.data, off = 0, w = Z.colMin + 50, h = 686, headH = Z.head, items = {},
    total = 0, gen = 0, pools = { card = {}, head = {}, zone = {}, row = {}, note = {} }, view = {} }, V)
  local f = frame("Frame", parent)
  v.frame = f
  call(f, "SetAllPoints", parent)
  rect(f, C.hubWin, "BACKGROUND"):SetAllPoints(f)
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
  v.titleFs = Skin().text(head, "title", C.hubGold)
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

  views[f] = v
  made[#made + 1] = v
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
  if env ~= nil then self.lastEnv = env end
  local src = self:source()
  local m
  if isTable(src) and isFn(src.model) then
    local ok, r = pcall(src.model, self:state(), env or self:env())
    if ok then m = r else caught("Your quests: the model", r) end
  end
  self.model = isTable(m) and m or { groups = {}, chips = {}, held = 0, cap = 0, chip = "all" }
  self:paintHead()
  self:build()
  self:place()
end

function V:Hidden()
  self.drag = nil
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
  call(self.countFs, "SetText", count)
  local foldWords = m.allFolded and HubCards.WORDS.open or HubCards.WORDS.minimize
  call(self.foldAllFs, "SetText", foldWords)
  -- "Minimize all" only when there is a card to fold (review S06 note 6)
  local anyCard = false
  for _, g in ipairs(HubCards.shownGroups(m)) do if isTable(g.cards) and #g.cards > 0 then anyCard = true end end
  call(self.foldAllB, anyCard and "Show" or "Hide")
  -- the count line beside the title when title + 8 + count + 8 + the button fit the width (each the client's measure),
  -- else under the title, the chips and the list moving down a line (review S06 SF5): never over the button
  local Z, M = HubCards.SIZE, self.m
  local need = Z.padX + M.width("title", tostring(m.title or "Your quests")) + 8 + M.width("count", count) + 8
    + (anyCard and (M.width("chip", foldWords) + 2 * Z.chipPadX + Z.padX) or Z.padX)
  local under = count ~= "" and need > self.w
  local headH = Z.head + (under and Z.countLine or 0)
  call(self.countFs, "ClearAllPoints")
  if under then call(self.countFs, "SetPoint", "TOPLEFT", self.titleFs, "BOTTOMLEFT", 0, -2)
  else call(self.countFs, "SetPoint", "BOTTOMLEFT", self.titleFs, "BOTTOMRIGHT", 8, 2) end
  call(self.chips[1].fs, "ClearAllPoints")
  call(self.chips[1].fs, "SetPoint", "TOPLEFT", self.head, "TOPLEFT", Z.padX + Z.chipPadX, -(Z.chipsTop + (headH - Z.head) + Z.chipPadY))
  self.countUnder = under
  if headH ~= self.headH then
    self.headH = headH
    call(self.head, "SetHeight", headH)
  end
  local byKey = {}
  for _, c in ipairs(isTable(m.chips) and m.chips or {}) do if isTable(c) then byKey[c.key] = c end end
  local labels = { all = "All", done = "Done", todo = "To do" }
  for _, c in ipairs(self.chips) do
    local mc = byKey[c.key] or {}
    call(c.fs, "SetText", tostring(mc.label or labels[c.key]) .. " " .. tostring(tonumber(mc.n) or 0))
    c.paint((m.chip or "all") == c.key)
  end
end

---------------------------------------------------------------------------------------------------------------
-- The items: every group heading, card, plain row and note, with its place in the list (x, y from the list's top
-- left) and its measured height. Kinds: "head" (a group's heading), "zone" (a zone's small heading in "Still to do,
-- elsewhere"), "card" (open, or folded: a condensed line), "row" (a condensed line), "note". Cards flow into the
-- column with the least in it (one column at 410).
---------------------------------------------------------------------------------------------------------------

local function objectivesOf(card) return isTable(card.objectives) and card.objectives or {} end
local function chainOf(card)
  local ch = card.chain
  if isTable(ch) and tonumber(ch.at) and tonumber(ch.of) then return tonumber(ch.at), tonumber(ch.of) end
  return nil
end
local function needsBar(o) return (tonumber(o.need) or 0) > 1 end
local function countOf(o)
  if type(o.count) == "string" and o.count ~= "" then return o.count end      -- the model's ("14 / 15", "2 in bags")
  local need = tonumber(o.need)
  if not need or need <= 0 then return "" end
  return tostring(tonumber(o.have) or 0) .. " / " .. tostring(need)
end

-- A condensed line's plan: a row elsewhere, a goal row or a FOLDED card (fold = true: it has the fold arrow). One
-- look for all three (the owner, 2026-12-14: "I actually really like the condensed view of the quests"): the mark,
-- the name (it wraps: nothing is cut, so the tag of a same-named quest is always read), at the right the words
-- (HubCards.lineInfo), the DONE chip of a ready quest and the track box. -> plan (plan.h the line's height)
function V:planLine(e, w, fold)
  local Z, M = HubCards.SIZE, self.m
  local p = { w = w, line = true, fold = fold == true }
  p.done = e.done == true
  p.info = HubCards.lineInfo(e)
  p.infoW = M.width("rowInfo", p.info)
  p.mark = p.fold or type(e.mark) == "string"
  p.track = self:canTrack(e)
  -- the room at the right end: the track box's (kept on every quest's line, so the words of the lines stand in one
  -- column whether or not a quest can be tracked), then the DONE chip's (its words the client's own measure)
  p.boxRoom = (HubCards.TRACK_BOX == true and type(e.quest) == "number") and (Z.trackBox + Z.infoGap) or 0
  p.chipW = p.done and (M.width("done", HubCards.WORDS.done) + 2 * Z.badgePadX) or 0
  local right = Z.lineRight + p.boxRoom + (p.chipW > 0 and (p.chipW + Z.lineChipGap) or 0)
  p.right = right
  local x = Z.edge + Z.cardPadX + Z.indent
  p.markX = x
  if p.mark then x = x + Z.rowMark + Z.lineMarkGap end
  -- a dungeon quest: its kind symbol (a picture of a known size) before the name
  p.kind = HubCards.kindKey(e)
  if p.kind then p.kindX = x x = x + Z.kindIcon + Z.kindGap end
  p.nameX = x
  local name = tostring(e.name or "")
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
-- to do, elsewhere" is ONE line, always rowH high: the mark out at the left margin, the name, the place (where it is
-- handed in: "Ashenvale, Zoram'gar Outpost"; or its dungeon, or its zone under "Other zones"), then the rest ("2/5",
-- experience, money, reputation), the DONE chip and the track box at the right margin. Nothing wraps: the name keeps
-- HubCards.NAME_SHARE of the room at least and is cut by the game's own "..." where the words need the rest; the
-- money, then the faction's name, then the experience leave the line before the place is cut (never under placeMin:
-- then it is left out); the order is below.
-- Every width is the client's own measure; every text stands against its neighbour's edge (anchors). The whole of
-- it is in the name's tooltip (HubCards.lineTip). -> plan (plan.cut = true)
HubCards.NAME_SHARE = 0.28
function V:planCut(e, w)
  local Z, M = HubCards.SIZE, self.m
  local C = Skin().C
  local p = { w = w, line = true, cut = true, fold = false }
  p.done = e.done == true
  p.mark = type(e.mark) == "string"
  p.track = self:canTrack(e)
  p.boxRoom = (HubCards.TRACK_BOX == true and type(e.quest) == "number") and (Z.trackBox + Z.infoGap) or 0
  p.chipW = p.done and (M.width("done", HubCards.WORDS.done) + 2 * Z.badgePadX) or 0
  local right = Z.lineRight + p.boxRoom + (p.chipW > 0 and (p.chipW + Z.lineChipGap) or 0)
  p.right = right
  local x = Z.edge + Z.cutMarkX
  p.markX = x
  if p.mark then x = x + Z.rowMark + Z.lineMarkGap end
  p.kind = HubCards.kindKey(e)
  if p.kind then p.kindX = x x = x + Z.kindIcon + Z.kindGap end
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
  p.nameMin = nameMin
  local sep = ink(HubCards.SEP, C.hubFaint)
  local place, full = HubCards.lineParts(e)
  -- p.info: the line's words whole, place first (what the tests read, as a wrap line's)
  p.info = (place ~= "" and full ~= "") and (place .. sep .. full) or (place .. full)
  -- What the room after the name's share holds, the first way that fits: everything; then without the money; the
  -- reputation short ("250 rep"); without the experience; without the reputation (nothing it gives); without the
  -- level (M1-102); then the place cut (its zone's name whole, then placeMin at least); at last no place, the rest cut.
  -- Widths are the client's own measure (review M5): a text drawn whole is given no width at all (one anchor, the game
  -- sizes it to its text), so no rounding of ours can cut it; only a text the plan cuts gets the width it is left.
  local function mw(t) return (t ~= "" and t ~= nil) and M.width("rowInfo", t) or 0 end
  local avail = room - nameMin - Z.cutGap
  local pw = mw(place)
  local sepW = mw(sep)
  -- a place is cut no shorter than its zone's name and a comma (a ready row's hand-in, "Stranglethorn Vale, ...")
  -- or placeMin, whichever is more: what is left says at least the zone
  local zn = isTable(e.handIn) and type(e.handIn.zone) == "string" and e.handIn.zone or ""
  local cutMin = max(Z.placeMin, zn ~= "" and mw(ink(zn .. ",", C.hubDim)) or 0)
  local function restOf(drop)
    local _, r = HubCards.lineParts(e, drop)
    return r, mw(r)
  end
  -- (M1-102) the level after the name, in a slot as wide as the client measures "60" (or the level's own words, when
  -- wider): it goes first after the money (third field of a way: the level kept)
  local lvText = HubCards.levelText(e, true)
  local lvRoom = 0
  if lvText ~= "" then
    p.lvSlot = ceil(max(M.width("lv", "60"), M.width("lv", lvText)))
    lvRoom = p.lvSlot + Z.lvGap
  end
  -- (M1-102 fix round, the coordinator for the owner: the level was asked for by name, so it outlives what the quest
  -- gives; the place is last) money, the faction's name, the experience, the reputation, the LEVEL, then the place
  local ways = { { nil, nil, true }, { "money", nil, true }, { "short", nil, true }, { "noxp", nil, true },
    { "gives", nil, true }, { "gives" }, { "gives", "cut" }, { "gives", "any" }, { "gives", "none" } }
  local chosen = nil
  local avail0 = avail
  for _, wy in ipairs(ways) do
    local r, rw = restOf(wy[1])
    local lvOn = wy[3] and lvRoom > 0 or false
    avail = avail0 - (lvOn and lvRoom or 0)
    if place == "" or wy[2] == "none" then
      if rw <= avail then chosen = { r = r, rw = rw, drop = wy[1], lv = lvOn } break end
    else
      local s = r ~= "" and sepW or 0
      local pr = avail - rw - s
      if pr >= pw or (wy[2] == "cut" and pr >= min(pw, cutMin)) or (wy[2] == "any" and pr >= min(pw, Z.placeMin)) then
        chosen = { r = r, rw = rw, drop = wy[1], pw = min(pw, pr), cut = pw > pr, s = s, lv = lvOn }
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
    p.place, p.placeW, p.placeCut = place, chosen.pw, chosen.cut
    if info ~= "" then info = sep .. info iw = iw + chosen.s end
  else
    p.place, p.placeW = nil, 0
    p.placeLeft = place ~= "" or nil
  end
  p.rest, p.restW = info, iw                         -- drawn (ln.rest)
  -- the name: what the place and the rest leave (never less than its share); in the game its right edge is anchored
  -- to the place's left (review L1), this number is the plan's reading of the same edge
  local used = p.placeW + p.restW
  p.nameW = max(nameMin, room - used - ((used > 0) and Z.cutGap or 0) - (p.lv and lvRoom or 0))
  p.nameNat = M.width("row", tostring(e.name or ""))
  p.nameCut = p.nameNat > p.nameW + 0.5
  if p.tag then
    -- the base name as wide as it is, up to what the tag leaves; the tag against its right edge, whole
    local bw = M.width("row", p.base)
    p.baseW = max(1, min(bw, p.nameW - p.tagW - Z.tailGap))
    p.nameCut = bw > p.baseW + 0.5
  end
  p.nameH = M.height("row", "X", 1000)
  p.h = Z.rowH
  return p
end

-- A card's plan: every width and height its parts need at this width. -> plan (plan.h the card's height). A folded
-- card is a condensed line (plan.folded, plan.line).
function V:planCard(card, w)
  local Z, M = HubCards.SIZE, self.m
  if card.folded == true then
    local p = self:planLine(card, w, true)
    p.folded = true
    return p
  end
  local p = { w = w, folded = false }
  local cw = w - Z.edge - 1 - 2 * Z.cardPadX                -- the content's width
  p.cw = cw
  local at, of = chainOf(card)
  p.chain = at and (at .. "/" .. of) or nil
  p.done = card.done == true
  local cluster = 0
  if p.chain then cluster = M.width("chain", p.chain) + 2 * Z.chainPadX end
  if p.done then cluster = cluster + (cluster > 0 and Z.clusterGap or 0) + M.width("done", HubCards.WORDS.done) + 2 * Z.badgePadX end
  p.reward = HubCards.rewardText(card)
  p.track = self:canTrack(card)
  -- (review L6) a reward line wider than the card (a reputation on a wide face) gives way as the rows do: the money,
  -- then the faction's name, then the experience; the last way left is cut by the game. All in the name's tooltip.
  if p.reward ~= "" then
    local room = cw - Z.indent - (p.track and (Z.trackBox + Z.infoGap) or 0)
    for _, drop in ipairs({ false, "money", "short", "noxp" }) do
      local r = drop and HubCards.rewardText(card, drop) or p.reward
      if r == "" then break end                    -- never a way that leaves the line empty
      p.reward, p.rewardDrop = r, drop or nil
      if ceil(M.width("reward", r)) + 1 <= room then break end
    end
  end
  -- with no reward line (no experience, no money: the mock-up draws no empty line) the track box joins the cluster
  -- at the title line's right end
  p.trackTitle = p.track and p.reward == ""
  if p.trackTitle then cluster = cluster + (cluster > 0 and Z.clusterGap or 0) + Z.trackBox end
  p.cluster = cluster
  local nameX = Z.indent + Z.mark + Z.markGap
  -- a dungeon quest: its kind symbol before the name (the name moves right by the symbol, a picture of known size)
  p.kind = HubCards.kindKey(card)
  if p.kind then p.kindX = nameX nameX = nameX + Z.kindIcon + Z.kindGap end
  p.nameX = nameX
  p.titleW = max(40, cw - nameX - (cluster > 0 and (cluster + Z.titleGap) or 0))
  local name = tostring(card.name or "")
  p.nameNat = M.width("name", name)
  -- (M1-102, fix round) the levels right after the title ("Foul Magics  33 · min 28"), each width the client's measure.
  -- Short of room, " · min 28" goes first (in the tooltip), then the title wraps as it always did (never cut), the
  -- level at its first line's right end
  local full, short = HubCards.levelText(card), HubCards.levelText(card, true)
  if short == "" then short = full end
  p.lv = full
  if p.lv ~= "" then
    local fw, sw = ceil(M.width("lv", full)), ceil(M.width("lv", short))
    if p.nameNat + Z.lvGap + fw <= p.titleW then
      p.lv, p.lvW = full, fw
    else
      p.lv, p.lvW, p.lvShort = short, sw, true
    end
    if p.nameNat + Z.lvGap + p.lvW <= p.titleW then
      p.nameW = p.nameNat
      p.nameH = M.height("name", "X", 1000)
    else
      p.lvWrap = true
      p.nameW = max(40, p.titleW - p.lvW - Z.lvGap)
      p.nameH = M.height("name", name, p.nameW)
    end
  else
    p.lv = nil
    p.nameW = p.titleW
    p.nameH = M.height("name", name, p.titleW)
  end
  p.first = max(Z.titleLine, p.nameH)
  local y = Z.cardPadY + p.first
  if p.trackTitle then p.trackY = Z.cardPadY + (Z.titleLine - Z.trackBox) / 2 end
  if p.reward ~= "" then
    y = y + Z.lineGap
    p.rewardY = y
    if p.track then p.trackY = y + (Z.reward - Z.trackBox) / 2 end
    y = y + Z.reward
  end
  local bodyW = cw - Z.indent
  p.bodyW = bodyW
  if p.done then
    local h = card.handIn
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
    -- the counts stand in ONE right-aligned column as wide as the widest count of the list (self.countCol, every
    -- count measured), so the bars line up from card to card (review S06 SF4, spec part 12)
    local col = self.countCol or 0
    local lineH = M.height("words", "X", 1000)
    p.lineH = lineH
    for _, o in ipairs(objectivesOf(card)) do
      if isTable(o) then
        local q = { done = o.done == true, text = tostring(o.text or "") }
        local right = 0
        if not q.done then
          q.count = countOf(o)
          q.countW = q.count ~= "" and M.width("num", q.count) or 0
          q.bar = needsBar(o)
          if q.count ~= "" or q.bar then right = max(col, q.countW) + (q.bar and (Z.bar + Z.barGap) or 0) end
          q.col = max(col, q.countW)
          if isTable(o.place) and type(o.place.text) == "string" and o.place.text ~= "" then q.place = o.place end
        end
        q.right = right > 0 and (right + Z.countGap) or 0     -- the count and the bar's room at the row's right end
        q.wordsW = max(40, bodyW - Z.box - Z.boxGap - q.right)
        q.wordsH = max(Z.box, M.height("words", q.text, q.wordsW))
        q.wordsNat = M.width("words", q.text)
        -- a finished objective is struck through only when its words are one line (a wrapped one is faint alone)
        q.oneLine = M.height("words", q.text, q.wordsW) <= lineH + 0.5
        q.h = q.wordsH
        if q.place then
          -- The place stands on the objective's OWN line when the words and the place both fit it whole (each the
          -- client's measure): the owner asked to see a lot more at a time, and a line under every objective was a
          -- third of a card. It is drawn against the words' right edge (an anchor), up to the count's column, and
          -- cut there by the game's own "..." should a face be wider than its measure. Else under the words, whole.
          q.placeNat = M.width("place", q.place.text)
          q.same = q.oneLine and (q.wordsNat + Z.placeGap + q.placeNat <= q.wordsW)
          if not q.same then
            q.placeW = min(q.wordsW, q.placeNat)
            q.placeH = M.height("place", q.place.text, q.wordsW)
            q.h = q.h + 1 + q.placeH
          end
        end
        q.have, q.need = tonumber(o.have) or 0, tonumber(o.need) or 0
        y = y + Z.objGap
        q.y = y
        y = y + q.h
        p.objs[#p.objs + 1] = q
      end
    end
  end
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
    if hereGroups == 0 and (m.chip or "all") == "all" then note(HubCards.WORDS.noneHere) end
    -- the counts' one column: the widest count of every card (each the client's measure)
    local col = 0
    for _, g in ipairs(groups) do
      if isTable(g.cards) and not g.folded then
        for _, c in ipairs(g.cards) do
          if isTable(c) and not c.folded and not c.done then
            for _, o in ipairs(objectivesOf(c)) do
              if isTable(o) and o.done ~= true then
                local s = countOf(o)
                if s ~= "" then col = max(col, self.m.width("num", s)) end
              end
            end
          end
        end
      end
    end
    self.countCol = col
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
          for _, e in ipairs(list) do
            if isTable(e) then
              local c, x = least()
              local plan = self:planCard(e, colW)
              if wasFolded[c] and not plan.folded then colY[c] = colY[c] + Z.gap end      -- a box keeps its gap above
              wasFolded[c] = plan.folded == true
              items[#items + 1] = { kind = "card", card = e, plan = plan, key = keyOf("card:", e, g), x = x, y = colY[c], w = colW, h = plan.h }
              -- folded cards stand as close as the rows elsewhere do: one tidy list after "Minimize all"
              colY[c] = colY[c] + plan.h + (plan.folded and Z.rowGap or Z.gap)
            end
          end
        elseif isTable(g.zones) and #g.zones > 0 then
          -- rows cut by zone (the model's `zones`, in its order): a zone's small heading and its rows stay together,
          -- in the column with the least in it; a block with no name (the model's `mixed` one, alone) has no heading
          for _, z in ipairs(g.zones) do
            if isTable(z) and isTable(z.rows) and #z.rows > 0 then
              local c, x = least()
              if type(z.name) == "string" and z.name ~= "" then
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
  elseif it.kind == "row" then
    local on = self:whole(it, 0, it.h)
    mouse(wdg.nameB, on)
    mouse(wdg.trackB, on and p.track == true)
  elseif it.kind == "card" and p.folded then
    local on = self:whole(it, 0, it.h)
    mouse(wdg.line.foldB, on)
    mouse(wdg.line.nameB, on)
    mouse(wdg.line.trackB, on and p.track == true)
  elseif it.kind == "card" then
    local title = self:whole(it, Z.cardPadY, Z.cardPadY + p.first)
    mouse(wdg.foldB, title)
    mouse(wdg.nameB, title)
    mouse(wdg.chainB, title)
    mouse(wdg.trackB, p.trackY ~= nil and self:whole(it, p.trackY, p.trackY + Z.trackBox))
    mouse(wdg.handB, p.handY ~= nil and self:whole(it, p.handY, p.handY + p.handH))
    for i, q in ipairs(p.objs or {}) do
      local o = wdg.objs[i]
      -- the place: on the objective's own line (q.same), or under its words
      if o then mouse(o.placeB, q.place ~= nil and self:whole(it, q.same and q.y or (q.y + q.wordsH + 1), q.y + q.h)) end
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
  self:keepPlace("group:" .. tostring(g.key), function() ask(src, "foldGroup", g.key, not g.folded) end)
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
  local src = self:source()
  ask(src, "setChip", key)
  self.off = 0
  self:Paint()
end

-- zone: an elsewhere row's zone (its zoneKey), as Panel.rowClick opens an elsewhere row there; nil for this zone's
function V:openQuest(id, zone)
  local st = self:state()
  if type(id) == "number" and isTable(st) and isFn(st.openQuest) then st:openQuest(id, zone) end
end

-- a place on our map (NS.Hub.showOnMap); what it refuses is said in chat, as the contract asks of its caller
function V:showPlace(at, label)
  local Hub = NS.Hub
  if not (isTable(at) and isTable(Hub) and isFn(Hub.showOnMap)) then return false end
  local ok, why = Hub.showOnMap({ zone = at.zone, map = at.map, x = at.x, y = at.y, label = label })
  if not ok then say(why) end
  return ok
end

function V:pressHandIn(card)
  local h = isTable(card) and card.handIn
  if not isTable(h) then return end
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
  if HubCards.TRACK_BOX ~= true then return false end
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

-- The box itself (the old list's, Panel.lua): filled when the quest is tracked. host: the widget whose item it acts
-- for (read at the press, never kept). -> button, the fill, the outline
function V:newTrackBox(parent, host)
  local Z, C = HubCards.SIZE, Skin().C
  local tb = frame("Button", parent)
  call(tb, "SetSize", Z.trackBox, Z.trackBox)
  local tbg = rect(tb, C.hubWell, "BACKGROUND")
  call(tbg, "SetAllPoints", tb)
  local edge = Skin().edge(tb, (NS.Panel and NS.Panel.TRACK_EDGE) or C.hubLine)
  local on = rect(tb, C.hubGold, "ARTWORK")
  call(on, "SetPoint", "TOPLEFT", tb, "TOPLEFT", 3, -3)
  call(on, "SetPoint", "BOTTOMRIGHT", tb, "BOTTOMRIGHT", -3, 3)
  call(tb, "EnableMouse", true)
  if isFn(tb.SetScript) then
    -- the press, guarded as every other (a raise goes to NS.caught, not to the game's error frame); written on the
    -- OnClick line itself so tests/lua/noauto_test.lua rule 6 reads the call inside the OnClick closure
    tb:SetScript("OnClick", function() guard("Your quests: the track box", function() local e = questOf(host) if e and self:canTrack(e) then NS.Panel.rowClick(self:state(), self:trackRow(e), self:env(), true) end end) guard("Your quests: the track box", function() self:Paint() end) end)
    tb:SetScript("OnEnter", function(me)
      Skin().edgeColour(edge, Skin().C.hubGold)
      local P, e = NS.Panel, questOf(host)
      if e and isTable(P) and isFn(P.trackTip) then
        local ok, rows = pcall(P.trackTip, self:trackRow(e), self:env())
        if ok then tip(me, rows) end
      end
    end)
    tb:SetScript("OnLeave", function()
      Skin().edgeColour(edge, (NS.Panel and NS.Panel.TRACK_EDGE) or Skin().C.hubLine)
      untip()
    end)
  end
  return tb, on, edge
end

-- A tracked quest's strip: the colour its places are drawn in on the map (Panel.trackColour); nil when not tracked
function V:trackStrip(e)
  if not self:tracked(e) then return nil end
  local c = Skin().C.hubGold
  if isTable(NS.Panel) and isFn(NS.Panel.trackColour) then
    local st = self:state()
    local ok, tc = pcall(NS.Panel.trackColour, self:trackRow(e), self:env(), isTable(st) and st.zone or nil)
    if ok and isTable(tc) then c = tc end
  end
  return c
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

function V:paint_head(w, it)
  local C = Skin().C
  local g = it.group
  local c = g.tone == "good" and C.hubGreen or C.hubDim
  local n = tonumber(g.n) or #(isTable(g.cards) and g.cards or (isTable(g.rows) and g.rows or {}))
  call(w.fs, "SetText", tostring(g.title or g.key or ""):upper() .. " " .. tostring(n))
  Skin().ink(w.fs, c)
  w.arrow.Set(not g.folded, c)
end

-- a zone's small heading in "Still to do, elsewhere": the zone's name, its count against the name's right edge, a
-- hairline from the count to the column's edge (each against the one before: no width is guessed). No mouse.
function V:new_zone()
  local Z, C = HubCards.SIZE, Skin().C
  local w = { f = frame("Frame", self.body) }
  w.fs = Skin().text(w.f, "line", C.hubGold)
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
  call(w.fs, "SetText", tostring(z.name or ""))
  call(w.n, "SetText", tostring(tonumber(z.n) or #(isTable(z.rows) and z.rows or {})))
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

-- A condensed line's parts, made on `f` into the table `ln`: a faint green band (a ready quest), the strip at the
-- left edge (green when ready, the quest's map colour when tracked), the fold arrow (fold = true: a folded card),
-- the mark, the name (a link), and from the right edge: the track box, the DONE chip, the words. host: the widget
-- whose `item` is drawn.
function V:newLine(f, host, ln, fold)
  local Z, C = HubCards.SIZE, Skin().C
  ln.f = f
  ln.band = rect(f, HubCards.ONE.readyFill, "BACKGROUND")
  call(ln.band, "SetAllPoints", f)
  ln.strip = rect(f, C.hubGold, "BORDER", 2)
  call(ln.strip, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(ln.strip, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(ln.strip, "SetWidth", Z.edge)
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
  ln.nameB, ln.name = Skin().link(f, "pgBody", C.hubText, function() self:pressLine(host.item) end)
  Skin().font(ln.name, HubCards.FONT.row[1], HubCards.FONT.row[2])
  call(ln.name, "SetWordWrap", true)
  call(ln.name, "SetJustifyV", "TOP")
  if isFn(ln.nameB.SetScript) then
    ln.nameB:SetScript("OnEnter", function(me) tip(me, HubCards.lineTip(questOf(host))) end)
    ln.nameB:SetScript("OnLeave", untip)
  end
  -- the track box at the right edge, in the line's first row
  ln.trackB, ln.trackOn, ln.trackEdge = self:newTrackBox(f, host)
  call(ln.trackB, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -Z.lineRight, -(Z.rowH - Z.trackBox) / 2)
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
  Skin().font(ln.lv, HubCards.FONT.lv[1], HubCards.FONT.lv[2])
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
    elseif p.done and dy == 0 then call(fs, "SetPoint", "RIGHT", ln.doneBg, "LEFT", -Z.lineChipGap, 0)
    else
      local r = x + (p.done and (p.chipW + Z.lineChipGap) or 0)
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
  -- the place, against the rest's left edge (the " · " is the rest's own first letters); a width only when cut
  call(ln.place, "ClearAllPoints")
  if p.place then
    hang(ln.place, 0, 0)
    call(ln.place, "SetWidth", p.placeCut and max(1, p.placeW) or 0)
    call(ln.place, "SetText", p.place)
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
    -- next text (the gap only before a text: the box's room has its own)
    if not (p.lv and not p.nameCut) then hang(ln.name, ln.nextLeft and nameGap or 0, 1) end
  end
  if p.lv and not p.nameCut then
    call(ln.lv, "SetPoint", "TOPLEFT", p.tag and ln.tail or ln.name, "TOPRIGHT", Z.lvGap, -1)
  end
end

function V:paintLine(ln, e, p)
  local Z, C = HubCards.SIZE, Skin().C
  local ready = p.done
  call(ln.band, ready and "Show" or "Hide")
  local strip = self:trackStrip(e) or (ready and C.hubGreen) or nil
  if strip then Skin().fill(ln.strip, strip) end
  call(ln.strip, strip and "Show" or "Hide")
  if ln.arrow then ln.arrow.Set(false, C.hubDim) end
  if p.mark then
    local mark, colour = HubCards.markOf(e, ready)
    ln.mark:Set(mark, colour, Z.rowMark)
    -- where the plan puts it: an open card's place on a line in the wrap way, the left margin on a one-line row
    call(ln.mark.frame, "ClearAllPoints")
    call(ln.mark.frame, "SetPoint", "TOPLEFT", ln.f, "TOPLEFT", p.markX or (Z.edge + Z.cardPadX + Z.indent), -(Z.rowH - Z.rowMark) / 2)
    call(ln.mark.frame, "Show")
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
  call(ln.name, "SetText", tostring(e.name or ""))
  Skin().ink(ln.name, ready and C.hubGreen or C.hubText)
  -- from the right edge: the box (its room is kept on every quest's line), the chip, the words
  call(ln.trackOn, self:tracked(e) and "Show" or "Hide")
  call(ln.trackB, p.track and "Show" or "Hide")
  local x = Z.lineRight + p.boxRoom
  call(ln.doneFs, "ClearAllPoints")
  call(ln.doneFs, "SetPoint", "TOPRIGHT", ln.f, "TOPRIGHT", -(x + Z.badgePadX), -(Z.rowPad + 2))
  call(ln.doneFs, ready and "Show" or "Hide")
  call(ln.doneBg, ready and "Show" or "Hide")
  if p.cut then
    self:paintCut(ln, e, p)
    return false
  end
  call(ln.place, "Hide")
  call(ln.rest, "Hide")
  call(ln.tail, "Hide")
  call(ln.lv, "Hide")
  call(ln.info, "Show")
  call(ln.name, "ClearAllPoints")
  call(ln.name, "SetWordWrap", true)
  call(ln.name, "SetPoint", "TOPLEFT", ln.f, "TOPLEFT", p.nameX, -Z.rowPad)
  call(ln.name, "SetWidth", p.nameW)
  call(ln.info, "ClearAllPoints")
  if p.under then call(ln.info, "SetPoint", "TOPRIGHT", ln.f, "TOPRIGHT", -x, -p.infoY)       -- a line of its own
  elseif ready then call(ln.info, "SetPoint", "RIGHT", ln.doneBg, "LEFT", -Z.lineChipGap, 0)
  else call(ln.info, "SetPoint", "TOPRIGHT", ln.f, "TOPRIGHT", -x, -(Z.rowPad + 1)) end
  call(ln.info, "SetText", p.info)
  -- the name read back: taller than its plan is learned (V:place plans the list again once)
  local ok, h = call(ln.name, "GetStringHeight")
  return ok and self.m.learn("row", tostring(e.name or ""), p.nameW, h) or false
end

function V:new_row()
  local w = {}
  self:newLine(frame("Frame", self.body), w, w, false)
  return w
end

function V:paint_row(w, it)
  return self:paintLine(w, it.row, it.plan)
end

-- a card: its box, left edge, fold arrow, mark, name, chain mark, DONE, reward line, track box, hand-in line,
-- objectives (a pool of rows of its own), all on `w.open`; and `w.line`, the condensed line it is when folded
function V:new_card()
  local Z, C = HubCards.SIZE, Skin().C
  local w = { objs = {}, line = {} }
  local outer = frame("Frame", self.body)
  w.f = outer
  local f = frame("Frame", outer)
  w.open = f
  call(f, "SetAllPoints", outer)
  local lf = frame("Frame", outer)
  call(lf, "SetAllPoints", outer)
  self:newLine(lf, w, w.line, true)
  w.bg = rect(f, C.hubPanel, "BACKGROUND")
  call(w.bg, "SetAllPoints", f)
  w.edge = Skin().edge(f, C.hubLine2)
  w.strip = rect(f, C.hubGold, "BORDER", 2)
  call(w.strip, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(w.strip, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(w.strip, "SetWidth", Z.edge)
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
  w.nameB, w.name = Skin().link(f, "title", C.hubText, function()
    if w.item then self:openQuest(w.item.card.quest) end
  end)
  Skin().font(w.name, HubCards.FONT.name[1], HubCards.FONT.name[2])
  call(w.name, "SetWordWrap", true)
  call(w.name, "SetJustifyV", "TOP")
  call(w.name, "SetPoint", "TOPLEFT", f, "TOPLEFT", x0 + Z.indent + Z.mark + Z.markGap, -(Z.cardPadY + 1))
  if isFn(w.nameB.SetScript) then
    w.nameB:SetScript("OnEnter", function(me)
      if w.item then tip(me, HubCards.cardTip(w.item.card)) end
    end)
    w.nameB:SetScript("OnLeave", untip)
  end
  -- DONE: dark words on green, the green drawn around the words
  w.doneFs = Skin().text(f, "chain", HubCards.ONE.doneText)
  Skin().font(w.doneFs, HubCards.FONT.done[1], HubCards.FONT.done[2])
  call(w.doneFs, "SetText", HubCards.WORDS.done)
  call(w.doneFs, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -(1 + Z.cardPadX + Z.badgePadX), -(Z.cardPadY + 3))
  w.doneBg = rect(f, C.hubGreen, "ARTWORK")
  call(w.doneBg, "SetPoint", "TOPLEFT", w.doneFs, "TOPLEFT", -Z.badgePadX, 2)
  call(w.doneBg, "SetPoint", "BOTTOMRIGHT", w.doneFs, "BOTTOMRIGHT", Z.badgePadX, -2)
  -- the chain mark "3/5": a thin gold box drawn around its words; its tooltip says what it means
  w.chainFs = Skin().text(f, "chain", C.hubGold)
  Skin().font(w.chainFs, HubCards.FONT.chain[1], HubCards.FONT.chain[2])
  local cb = frame("Frame", f)
  w.chainB = cb
  call(cb, "SetPoint", "TOPLEFT", w.chainFs, "TOPLEFT", -Z.chainPadX, 2)
  call(cb, "SetPoint", "BOTTOMRIGHT", w.chainFs, "BOTTOMRIGHT", Z.chainPadX, -2)
  Skin().edge(cb, C.hubGold)
  call(cb, "EnableMouse", true)
  if isFn(cb.SetScript) then
    cb:SetScript("OnEnter", function(me)
      local at, of = w.item and chainOf(w.item.card)
      if at then tip(me, { { text = HubCards.WORDS.chainTip:format(at, of), colour = Skin().C.hubGold } }) end
    end)
    cb:SetScript("OnLeave", untip)
  end
  -- (M1-102) the levels after the title: one string in its colours, never wrapped
  w.lv = Skin().text(f, "line", C.hubDim)
  Skin().font(w.lv, HubCards.FONT.lv[1], HubCards.FONT.lv[2])
  call(w.lv, "SetWordWrap", false)
  call(w.lv, "Hide")
  -- the reward line: ONE string
  w.reward = Skin().text(f, "line", C.hubText)
  Skin().font(w.reward, HubCards.FONT.reward[1], HubCards.FONT.reward[2])
  -- the track box: the same control as a condensed line's (V:newTrackBox)
  w.trackB, w.trackOn, w.trackEdge = self:newTrackBox(f, w)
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
      tip(me, { { text = (isTable(h) and isTable(h.at)) and HubCards.WORDS.placeTip or HubCards.WORDS.pageTip, colour = Skin().C.hubGold } })
    end)
    w.handB:SetScript("OnLeave", untip)
  end
  return w
end

-- one objective row of a card: a box or a tick (pictures, no mouse), the words, the place (a link: after the words
-- on their own line, or under them), the bar and the count at the right, the bar against the count's left edge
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
  call(o.words, "SetWordWrap", true)
  call(o.words, "SetJustifyV", "TOP")
  call(o.words, "SetPoint", "TOPLEFT", r, "TOPLEFT", Z.box + Z.boxGap, 0)
  o.strike = rect(r, C.hubFaint, "OVERLAY")
  call(o.strike, "SetHeight", 1)
  o.placeB, o.place = Skin().link(r, "line", C.hubBlue, function()
    local q = o.q
    if q and q.place then self:showPlace(q.place.at, q.place.text) end
  end)
  Skin().font(o.place, HubCards.FONT.place[1], HubCards.FONT.place[2])
  call(o.place, "SetJustifyH", "LEFT")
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
  call(o.count, "SetJustifyH", "RIGHT")
  call(o.count, "SetWordWrap", false)
  call(o.count, "SetPoint", "TOPRIGHT", r, "TOPRIGHT", 0, 0)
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

function V:paint_card(w, it)
  local Z, C = HubCards.SIZE, Skin().C
  local card, p = it.card, it.plan
  -- folded: the condensed line alone
  call(w.open, p.folded and "Hide" or "Show")
  call(w.line.f, p.folded and "Show" or "Hide")
  if p.folded then
    -- its objective rows are hidden with the open card: they draw no objective now (a place's press reads `q`)
    for i = 1, #w.objs do call(w.objs[i].f, "Hide") w.objs[i].q = nil end
    return self:paintLine(w.line, card, p)
  end
  local ready = p.done
  -- the box: green all over when ready; the left edge gold, green when ready, the quest's map colour when tracked
  Skin().fill(w.bg, ready and HubCards.ONE.readyFill or C.hubPanel)
  Skin().edgeColour(w.edge, ready and HubCards.ONE.readyEdge or C.hubLine2)
  local tracked = self:tracked(card)
  Skin().fill(w.strip, self:trackStrip(card) or (ready and C.hubGreen or C.hubGold))
  w.arrow.Set(true, C.hubDim)
  -- mark and name
  local mark, markColour = HubCards.markOf(card, ready)
  w.mark:Set(mark, markColour, Z.mark)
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
  call(w.name, "SetText", tostring(card.name or ""))
  Skin().ink(w.name, ready and C.hubGreen or Skin().colour(card.colour or "yellow"))
  if p.lv then
    -- (M1-102) one line as wide as its text (no width of ours), the levels against its right edge; a long title wraps
    -- in the room the level leaves, the level at its first line's right end
    call(w.lv, "ClearAllPoints")
    if p.lvWrap then
      call(w.name, "SetWordWrap", true)
      call(w.name, "SetWidth", p.nameW)
      call(w.lv, "SetPoint", "TOPLEFT", w.name, "TOPRIGHT", Z.lvGap, -3)
    else
      call(w.name, "SetWordWrap", false)
      call(w.name, "SetWidth", 0)
      call(w.lv, "SetPoint", "LEFT", w.name, "RIGHT", Z.lvGap, 0)
    end
    call(w.lv, "SetText", p.lv)
    call(w.lv, "Show")
  else
    call(w.name, "SetWordWrap", true)
    call(w.name, "SetWidth", p.titleW)
    call(w.lv, "Hide")
  end
  -- the cluster at the right of the first line: [track box when there is no reward line] at the edge, DONE against
  -- it (or the edge), the chain mark against DONE's left (or the same edge)
  local edgeX = 1 + Z.cardPadX + (p.trackTitle and (Z.trackBox + Z.clusterGap) or 0)
  call(w.doneFs, "ClearAllPoints")
  call(w.doneFs, "SetPoint", "TOPRIGHT", w.f, "TOPRIGHT", -(edgeX + Z.badgePadX), -(Z.cardPadY + 3))
  call(w.doneFs, ready and "Show" or "Hide")
  call(w.doneBg, ready and "Show" or "Hide")
  call(w.chainFs, "ClearAllPoints")
  if ready then
    call(w.chainFs, "SetPoint", "TOPRIGHT", w.doneBg, "TOPLEFT", -(Z.clusterGap + Z.chainPadX), -2)
  else
    call(w.chainFs, "SetPoint", "TOPRIGHT", w.f, "TOPRIGHT", -(edgeX + Z.chainPadX), -(Z.cardPadY + 3))
  end
  call(w.chainFs, "SetText", p.chain or "")
  call(w.chainFs, p.chain and "Show" or "Hide")
  call(w.chainB, p.chain and "Show" or "Hide")
  -- the reward line; the track box at its right end (or at the title line's, with no reward line)
  local x0 = w.x0 + Z.indent
  if p.rewardY then
    call(w.reward, "ClearAllPoints")
    call(w.reward, "SetPoint", "TOPLEFT", w.f, "TOPLEFT", x0, -p.rewardY - 1)
    -- (M1-089) ends before the track box: a line longer than the card (a reputation on a wide face) is cut by the
    -- game's own "...", every faction in the name's tooltip
    call(w.reward, "SetPoint", "TOPRIGHT", w.f, "TOPRIGHT", -(1 + Z.cardPadX + (p.track and (Z.trackBox + Z.infoGap) or 0)), -p.rewardY - 1)
    call(w.reward, "SetJustifyH", "LEFT")
    call(w.reward, "SetWordWrap", false)
    call(w.reward, "SetText", p.reward)
    call(w.reward, "Show")
  else
    call(w.reward, "Hide")
  end
  if p.track and p.trackY then
    call(w.trackB, "ClearAllPoints")
    call(w.trackB, "SetPoint", "TOPRIGHT", w.f, "TOPRIGHT", -(1 + Z.cardPadX), -p.trackY)
    call(w.trackOn, tracked and "Show" or "Hide")
    call(w.trackB, "Show")
  else
    call(w.trackB, "Hide")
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
    call(o.f, "SetSize", p.bodyW, q.h)
    local lh = p.lineH or 14
    call(o.box, "ClearAllPoints")
    call(o.box, "SetPoint", "TOPLEFT", o.f, "TOPLEFT", 0, -floor((lh - Z.box) / 2 + 0.5))
    call(o.tick.frame, "ClearAllPoints")
    call(o.tick.frame, "SetPoint", "TOPLEFT", o.f, "TOPLEFT", -1, -floor((lh - Z.tick) / 2 + 0.5))
    call(o.box, q.done and "Hide" or "Show")
    call(o.tick.frame, q.done and "Show" or "Hide")
    -- the words: as wide as they are (no width) when the place stands after them, else their column's width
    call(o.words, "SetWidth", q.same and 0 or q.wordsW)
    call(o.words, "SetText", q.text)
    Skin().ink(o.words, q.done and C.hubFaint or C.hubText)
    -- the strike through a finished objective of one line: as long as the words measure (the client's measure), at
    -- the line's middle; a finished objective of two lines or more is faint alone
    local barTop = floor((lh - Z.barH) / 2 + 0.5)
    call(o.strike, "ClearAllPoints")
    call(o.strike, "SetPoint", "TOPLEFT", o.words, "TOPLEFT", 0, -floor(lh / 2 + 0.5))
    call(o.strike, "SetWidth", max(1, min(q.wordsW, q.wordsNat)))
    call(o.strike, (q.done and q.oneLine) and "Show" or "Hide")
    if q.place then
      call(o.place, "ClearAllPoints")
      if q.same then
        -- on the objective's own line: from the words' right edge to the count's column, one line, cut by the game
        call(o.place, "SetWordWrap", false)
        call(o.place, "SetWidth", 0)
        call(o.place, "SetPoint", "TOPLEFT", o.words, "TOPRIGHT", Z.placeGap, 0)
        call(o.place, "SetPoint", "TOPRIGHT", o.f, "TOPRIGHT", -q.right, 0)
      else
        call(o.place, "SetWordWrap", true)
        call(o.place, "SetPoint", "TOPLEFT", o.words, "BOTTOMLEFT", 0, -1)
        call(o.place, "SetWidth", q.wordsW)
      end
      call(o.place, "SetText", q.place.text)
      call(o.placeB, "Show")
    else
      call(o.placeB, "Hide")
    end
    -- the count in the list's one count column (right-justified in it, against the card's right edge); the bar
    -- against that column's left edge, so the bars of every card line up
    local col = q.col or 0
    call(o.count, "SetWidth", max(1, col))
    call(o.count, "SetText", q.count or "")
    call(o.count, (q.count and q.count ~= "") and "Show" or "Hide")
    call(o.bar, "ClearAllPoints")
    call(o.bar, "SetPoint", "TOPRIGHT", o.f, "TOPRIGHT", -(col + Z.barGap), -barTop)
    if q.bar then
      local share = q.need > 0 and max(0, min(1, q.have / q.need)) or 0
      call(o.fill, "SetWidth", max(0.01, (Z.bar - 2) * share))
      call(o.fill, share > 0 and "Show" or "Hide")
      call(o.bar, "Show")
    else
      call(o.bar, "Hide")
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
  if not p.lv then back("name", w.name, tostring(card.name or ""), p.titleW)
  elseif p.lvWrap then back("name", w.name, tostring(card.name or ""), p.nameW) end
  if p.handY then back("hand", w.handLink, p.handText, p.handRoom) end
  for i, q in ipairs(objs) do
    local o = w.objs[i]
    if not q.same then back("words", o.words, q.text, q.wordsW) end
    if q.place and not q.same then back("place", o.place, q.place.text, q.wordsW) end
  end
  return learned
end

---------------------------------------------------------------------------------------------------------------
-- The slot (notes/hub.md 3.3.2): registered at load; the window builds it when the hub is on
---------------------------------------------------------------------------------------------------------------

function HubCards.viewOf(f) return views[f] end

if isTable(NS.Hub) and isFn(NS.Hub.slot) then
  NS.Hub.slot({
    key = "side",
    build = function(parent, host) return HubCards.create(parent, host).frame end,
    layout = function(f, w, h) local v = views[f] if v then v:Layout(w, h) end end,
    paint = function(f, scopes, env) local v = views[f] if v then v:Paint(env) end end,
    hide = function(f) local v = views[f] if v then v:Hidden() end end,
  })
end
