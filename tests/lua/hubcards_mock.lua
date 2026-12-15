-- "Your quests", the cards (slice S06 of the one-window plan, ticket M1-065, 2026-12-13; notes/hub-cards.md):
-- KoboldsCandle/HubCards.lua drawn on the stand-in with REAL geometry (tests/lua/picture_client.lua: anchors,
-- sizes, text measured by the stand-in's widths, clipping). Not seen in game.
--
-- Part A, the whole addon in .toc order, the made-up cards of tests/lua/hub_cards_scenes.lua (the mock-up's
--   quests, notes/hub.md 3.3.5's shape): the slot; 40 cards make a bounded number of frames and scroll by pixels; a
--   folded card is one line; a fold keeps its card where it was on screen; a press on a card's name opens the quest
--   through the host; no press reaches NS.Game except the track box's, and that one only through NS.Panel.rowClick
--   (the owner's decision M1-078-D1, line 21, as recommended); the objectives' boxes take no mouse; "14 / 15" and the
--   bar sit against each other's edge, the place after its words on their own line (under them when the two do not
--   fit it); long titles wrap and are not cut; 900 wide makes two columns; the empty states say their words.
--   Since the owner's first look in game (2026-12-14): the sizes (a three-objective card 87 high where it was 157),
--   the condensed line (a row elsewhere and a folded card are one look), the elsewhere quests in two groups with
--   zone headings, the track box on every condensed line.
-- Part B, the REAL model: HubCardsData.lua with the logic files and the made-up quests of tests/lua/hubcards_test.lua's
--   stand-in env (tests/lua/fixtures_logic.lua), drawn by HubCards.lua: the two parts fit.
--   luajit tests/lua/hubcards_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")

local pass, fail = 0, 0
local function ok(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function eq(a, b, name) return ok(a == b, tostring(name) .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end

-- the scene file's made-up model source (Scenes.hubCardsFake), without the picture tool
local Scenes = { add = function() end }
do
  local chunk = assert(loadfile(here .. "hub_cards_scenes.lua"))
  local fn = chunk(Scenes)
  if type(fn) == "function" then fn(Scenes) end
end
ok(type(Scenes.hubCardsFake) == "function", "the scene file hands out its made-up model (Scenes.hubCardsFake)")

local PC = dofile(here .. "picture_client.lua")
local client = PC.client
local SCREEN = { w = 1360, h = 880, scale = 1 }

---------------------------------------------------------------------------------------------------------------
-- Part A
---------------------------------------------------------------------------------------------------------------
local S = client.defaultState()
PC.install(S, SCREEN)
local loaded, err = pcall(PC.load, dir)
ok(loaded, "A: every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local HC = NS.HubCards
local caughtLog = {}
local realCaught = NS.caught
NS.caught = function(where, e) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(e) if realCaught then pcall(realCaught, where, e) end end

ok(type(HC) == "table" and HC.STUB == nil, "A: HubCards is filled: STUB is gone")
local slot = NS.Hub.slots().side
ok(slot and type(slot.build) == "function" and type(slot.layout) == "function" and type(slot.paint) == "function"
  and type(slot.hide) == "function", "A: the slot \"side\" is registered with build, layout, paint and hide")

local function P(o) return PC.P(o) end
local function rectOf(o) return PC.rectOf(o) end
local function scriptOf(o, k) local s = P(o) return s and s.scripts[k] end
local function shown(o) return o and o:IsVisible() == true end

-- a box where the column sits in hub_0.png
local function box(w, h, x, y)
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetSize(w, h)
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x or 869, -(y or 113))
  return f
end
local function view(opts, w, h, x)
  local data, env, host = Scenes.hubCardsFake(opts)
  local v = HC.create(box(w or 410, h or 686, x), host, { data = data })
  v:Layout(w or 410, h or 686)
  v:Paint(env)
  return v, data, env, host
end
local function itemsOf(v, kind) local t = {} for _, it in ipairs(v.items) do if it.kind == kind then t[#t + 1] = it end end return t end
local function widgetOf(v, key)
  for _, pool in pairs(v.pools) do for _, w in ipairs(pool) do if w.item and w.item.key == key and shown(w.f) then return w end end end
  return nil
end

-- a card's item and its widget, by quest id (the items' keys are the view's own)
local function cardItem(v, id) for _, it in ipairs(v.items) do if it.kind == "card" and it.card.quest == id then return it end end return nil end
local function cardW(v, id) local it = cardItem(v, id) return it and widgetOf(v, it.key) end

-- the slot builds the same view through the window's way
do
  local holder = box(410, 686)
  local data, env, host = Scenes.hubCardsFake()
  local f = slot.build(holder, host)
  ok(type(f) == "table" and HC.viewOf(f) ~= nil, "A: the slot's build answers the column's frame")
  local v = HC.viewOf(f)
  v.data = data
  slot.layout(f, 410, 686)
  slot.paint(f, nil, env)
  ok(#v.items > 0 and v.view.cols == 1, "A: the slot's layout and paint draw the cards (" .. #v.items .. " items)")
  ok(pcall(slot.hide, f), "A: the slot's hide runs")
end

-- ---- the mock-up's seven ----------------------------------------------------------------------------------------
do
  local v = view()
  eq(v.titleFs:GetText(), "Your quests", "A: the title")
  eq(v.countFs:GetText(), "7 of 40 in your log", "A: the count line")
  eq(v.foldAllFs:GetText(), "Minimize all", "A: the fold-all button reads Minimize all")
  eq(v.chips[1].fs:GetText() .. "|" .. v.chips[2].fs:GetText() .. "|" .. v.chips[3].fs:GetText(), "All 7|Done 2|To do 5", "A: the chips (Done and To do count every held quest: 2 here, 3 here + 2 elsewhere)")
  local heads = itemsOf(v, "head")
  eq(#heads, 3, "A: three group headings")
  local hw = widgetOf(v, "group:ready")
  eq(hw and hw.fs:GetText(), "READY TO HAND IN HERE 2", "A: the ready heading, in capitals with its count")
  eq(#itemsOf(v, "card"), 5, "A: five cards (two ready, three to do)")
  eq(#itemsOf(v, "row"), 2, "A: two plain rows elsewhere")
  eq(#itemsOf(v, "zone"), 0, "A: two zones of one quest each: no zone heading, the rows say their zone")
  for _, it in ipairs(itemsOf(v, "row")) do
    ok(it.plan.info:find(it.row.zone, 1, true) ~= nil, "A: a row with no zone heading over it says its zone (" .. it.row.zone .. ")")
  end
  -- text beside text: each against the other's edge
  local tf, cf = rectOf(v.titleFs), rectOf(v.countFs)
  ok(tf and cf and math.abs(cf[1] - (tf[3] + 8)) < 0.6, "A: the count line sits against the title's right edge (+8)")
  local prev
  for _, c in ipairs(v.chips) do
    local r = rectOf(c.b)
    if prev then ok(math.abs(r[1] - (prev[3] + HC.SIZE.chipGap)) < 0.6, "A: chip " .. c.key .. " sits against the one before") end
    prev = r
  end
  -- the ready card: DONE at the edge, the chain mark against DONE's left, the name stopping before them
  local w = cardW(v, 9001)
  ok(w ~= nil, "A: the first ready card is drawn")
  if w then
    eq(w.doneFs:GetText(), "DONE", "A: the ready card says DONE")
    eq(w.chainFs:GetText(), "3/5", "A: the chain mark 3/5")
    local d, c, n = rectOf(w.doneBg), rectOf(w.chainB), rectOf(w.name)
    ok(c[3] <= d[1] - HC.SIZE.clusterGap + 0.6, "A: the chain mark ends before DONE begins")
    ok(n[3] <= c[1] - HC.SIZE.titleGap + 0.6, "A: the name ends before the chain mark")
    ok(w.handFs:IsVisible() and w.handLink:GetText() == "High Executor Derrington, The Bulwark", "A: Hand in to the person and the place, as one link")
    local hf, hl = rectOf(w.handFs), rectOf(w.handLink)
    ok(math.abs(hl[1] - (hf[3] + HC.SIZE.handGap)) < 0.6, "A: the link sits against \"Hand in to\"'s right edge")
    ok(not (w.objs[1] and w.objs[1].f:IsVisible()), "A: a ready card lists no objective")
    ok(w.reward:GetText():find("6,200 xp", 1, true) and w.reward:GetText():find("1g 20s", 1, true), "A: the reward line is one string (6,200 xp . 1g 20s)")
  end
  -- the card with a bar: "14 / 15" at the edge, the bar against its left, the words before the bar, the place after
  -- the words on their own line (against their right edge), ending before the bar
  local s = cardW(v, 9005)
  if not s then v:ScrollTo(v.total) s = cardW(v, 9005) end
  ok(s ~= nil, "A: the card with the bar is drawn")
  if s then
    local o = s.objs[1]
    eq(o.count:GetText(), "14 / 15", "A: the count 14 / 15")
    local row, cnt, bar, words, place = rectOf(o.f), rectOf(o.count), rectOf(o.bar), rectOf(o.words), rectOf(o.place)
    ok(math.abs(cnt[3] - row[3]) < 0.6, "A: the count sits at the row's right edge")
    ok(math.abs(bar[3] - (cnt[1] - HC.SIZE.barGap)) < 0.6, "A: the bar sits against the count's left edge")
    ok(words[3] <= bar[1] + 0.6, "A: the words end before the bar")
    local q = s.item.plan.objs[1]
    ok(q.same == true, "A: the words and the place fit one line: the place is planned on the objective's own line")
    ok(math.abs(place[1] - (words[3] + HC.SIZE.placeGap)) < 0.6 and math.abs(place[2] - words[2]) < 0.6,
      "A: the place sits against its words' right edge (+" .. HC.SIZE.placeGap .. "), on their line (" .. place[1] .. " after " .. words[3] .. ")")
    ok(math.abs((words[3] - words[1]) - o.words:GetStringWidth()) < 0.6, "A: the words are as wide as their text (no width set): the place is anchored to the text's end")
    ok(place[3] <= bar[1] + 0.6, "A: the place's box ends before the bar (the game cuts it there)")
    ok(math.abs(rectOf(o.f)[4] - rectOf(o.f)[2] - q.h) < 0.6 and q.h < 2 * s.item.plan.lineH, "A: such an objective is one line high (" .. q.h .. ")")
    ok(o.place:GetStringWidth() <= place[3] - place[1] + 0.6, "A: and the place is drawn whole")
    ok(o.bar:IsVisible() and o.fill:IsVisible(), "A: an objective that needs more than one shows its bar")
    local zero = s.objs[2]
    ok(zero and zero.count:GetText() == "3 / 10", "A: the second objective's count")
  end
  -- the objectives' boxes are pictures: no mouse, no script
  v:ScrollTo(0)
  local wt = cardW(v, 9003)
  if wt then
    local o = wt.objs[3]
    local fl = P(o.box).flags or {}
    ok(fl.EnableMouse and fl.EnableMouse[1] == false and not scriptOf(o.box, "OnClick") and not scriptOf(o.box, "OnMouseDown"),
      "A: an objective's box takes no mouse and has no press")
    ok(wt.objs[1].tick.frame:IsVisible() and not wt.objs[1].box:IsVisible() and wt.objs[1].strike:IsVisible(),
      "A: a finished objective: a tick, no box, struck through")
    ok(not wt.objs[1].placeB:IsVisible() and not wt.objs[1].count:IsVisible(), "A: a finished objective: no place, no count")
  end
  eq(#caughtLog, 0, "A: nothing raised while drawing (" .. table.concat(caughtLog, "; ") .. ")")
end

-- ---- presses: the name opens the quest; no press reaches NS.Game but the track box, through Panel.rowClick -----
do
  local v, data, env, host = view()
  local gameCalls = {}
  local G = NS.Game
  local saved = {}
  for k, fn in pairs(G) do
    if type(fn) == "function" then saved[k] = fn G[k] = function(...) gameCalls[#gameCalls + 1] = k return fn(...) end end
  end
  local rowClicks = {}
  local realRow = NS.Panel.rowClick
  NS.Panel.rowClick = function(st, r, e, shift) rowClicks[#rowClicks + 1] = { r.id, shift } return realRow(st, r, e, shift) end
  local w = cardW(v, 9003)
  scriptOf(w.nameB, "OnClick")(w.nameB, "LeftButton")
  eq(host.state.opened[1], 9003, "A: a press on a card's name opens the quest through the host (state:openQuest)")
  -- every press of every frame of the column but the track boxes: nothing of NS.Game is called
  -- every frame of the column with a press script, listed first (a press repaints), then pressed in turn
  local pressed, list = 0, {}
  local isTrack = {}
  local function boxes()
    for _, pw in ipairs(v.pools.card) do isTrack[pw.trackB] = true isTrack[pw.line.trackB] = true end
    for _, pw in ipairs(v.pools.row) do isTrack[pw.trackB] = true end
  end
  boxes()
  local function walk(o)
    local s = P(o)
    if not s or not s.isFrame then return end
    if not isTrack[o] then
      for _, k in ipairs({ "OnClick", "OnMouseDown", "OnMouseUp" }) do
        if s.scripts[k] and o:IsVisible() then list[#list + 1] = { o, k } end
      end
    end
    for _, kid in ipairs(s.kids) do walk(kid) end
  end
  v:Paint(env)
  boxes()
  walk(v.frame)
  for _, e in ipairs(list) do
    local fn = P(e[1]).scripts[e[2]]
    if fn and not isTrack[e[1]] then pcall(fn, e[1], "LeftButton") pressed = pressed + 1 end
  end
  data.reset()
  v:Paint(env)
  ok(pressed > 20, "A: every press in the column was tried (" .. pressed .. ")")
  eq(#gameCalls, 0, "A: no press but the track box's reaches NS.Game (" .. table.concat(gameCalls, ", ") .. ")")
  eq(#rowClicks, 0, "A: and none of them goes through Panel.rowClick")
  -- the track box: through Panel.rowClick with shift, then Game.track and nothing else
  v:ScrollTo(0)
  local tw = cardW(v, 9003)
  ok(tw and tw.trackB:IsVisible(), "A: an open card in the log has its track box (M1-078-D1 line 21)")
  if tw then
    scriptOf(tw.trackB, "OnClick")(tw.trackB, "LeftButton")
    ok(#rowClicks == 1 and rowClicks[1][1] == 9003 and rowClicks[1][2] == true, "A: the track box goes through NS.Panel.rowClick(shift = true)")
    local onlyTrack = #gameCalls > 0
    for _, k in ipairs(gameCalls) do if k ~= "track" and not k:find("^logCap") and not k:find("[Ss]tatus") then onlyTrack = false end end
    ok(onlyTrack, "A: and that reaches Game.track, no other action (" .. table.concat(gameCalls, ", ") .. ")")
  end
  for k, fn in pairs(saved) do G[k] = fn end
  NS.Panel.rowClick = realRow
  -- the file itself: never names NS.Game; rowClick only inside an OnClick closure (noauto_test rule 6 reads the same)
  local fh = assert(io.open(dir .. "/HubCards.lua", "r"))
  local text = fh:read("*a")
  fh:close()
  ok(not text:find("%f[%w_]Game%f[^%w_]"), "A: HubCards.lua never names Game")
  local n = 0
  for _ in text:gmatch("rowClick%s*%(") do n = n + 1 end
  eq(n, 1, "A: HubCards.lua calls rowClick once")
  ok(text:find("tb:SetScript%(\"OnClick\", function%(%)[^\n]*NS%.Panel%.rowClick%(") ~= nil, "A: that call stands in the track box's OnClick closure")
end

-- ---- 40 cards: a bounded pool, scrolling by pixels -------------------------------------------------------------
do
  local quests = {}
  for i = 1, 40 do
    local q = {}
    for k, x in pairs(Scenes.HUB_CARDS_MOCK[(i - 1) % 5 + 1]) do q[k] = x end
    q.quest, q.name = 9400 + i, q.name .. " " .. i
    quests[i] = q
  end
  local before = HC.made
  local v = view({ quests = quests, elsewhere = {} })
  local firstMade = HC.made - before
  eq(#itemsOf(v, "card"), 40, "A: 40 cards are in the list")
  ok(v.total > 3 * v:viewH(), "A: the list is far longer than the column (" .. v.total .. " in " .. v:viewH() .. ")")
  local maxPool = 0
  local steps = 0
  local wheel = scriptOf(v.body, "OnMouseWheel")
  ok(type(wheel) == "function", "A: the list takes the wheel")
  local lastOff = -1
  while v.off ~= lastOff and steps < 500 do
    lastOff = v.off
    wheel(v.body, -1)
    steps = steps + 1
    maxPool = math.max(maxPool, #v.pools.card)
  end
  eq(v.off, v.total - v:viewH(), "A: the wheel reaches the end of the list")
  ok(steps > 10, "A: it took many notches (" .. steps .. "): the list moves by pixels, " .. HC.SIZE.wheel .. " a notch")
  local minCard = math.huge
  for _, it in ipairs(itemsOf(v, "card")) do minCard = math.min(minCard, it.h) end
  local bound = math.ceil(v:viewH() / (minCard + HC.SIZE.gap)) + 2
  ok(maxPool <= bound, "A: the card frames are a pool: at most " .. bound .. " (" .. maxPool .. ") for 40 cards")
  local afterScroll = HC.made - before
  for _ = 1, steps do wheel(v.body, 1) end
  eq(v.off, 0, "A: and back to the top")
  local afterBack = HC.made - before
  ok(afterBack == afterScroll, "A: scrolling back makes no new frame (" .. afterScroll .. ", " .. afterBack .. ")")
  ok(afterScroll < 40 * 20, "A: frames made for 40 cards, scrolled through: " .. afterScroll .. " (first paint " .. firstMade .. ")")
  -- the header stays: it is not in the list
  local hr = rectOf(v.head)
  ok(hr and v.titleFs:IsVisible() and v.chips[1].b:IsVisible(), "A: the title and the chips stay in view while the list scrolls")
  -- "Minimize all": every card one line, the button reads "Open all"
  v:ScrollTo(900)
  scriptOf(v.foldAllB, "OnClick")(v.foldAllB, "LeftButton")
  eq(v.foldAllFs:GetText(), "Open all", "A: after Minimize all the button reads Open all")
  local one = true
  local lineH = HC.SIZE.rowH
  for _, it in ipairs(itemsOf(v, "card")) do if it.h ~= lineH or not it.plan.folded then one = false end end
  ok(one, "A: every folded card is one condensed line (" .. lineH .. " high, a row elsewhere's height)")
  local fw
  for _, it in ipairs(itemsOf(v, "card")) do fw = fw or widgetOf(v, it.key) end
  ok(fw ~= nil and fw.line.f:IsVisible() and not fw.open:IsVisible() and not fw.reward:IsVisible() and not fw.nameB:IsVisible(),
    "A: a folded card draws its line alone: no box, no reward line, no objective")
  ok(fw ~= nil and fw.line.nameB:IsVisible() and fw.line.foldB:IsVisible() and fw.line.trackB:IsVisible(), "A: its line has the arrow, the name and the track box")
end

-- ---- a fold keeps the card where it was on screen; a group folds to its heading --------------------------------
do
  local quests = {}
  for i = 1, 90 do          -- enough that the list is longer than the column with every card folded to a line
    local q = {}
    for k, x in pairs(Scenes.HUB_CARDS_MOCK[(i - 1) % 5 + 1]) do q[k] = x end
    q.quest = 9000 + i
    quests[i] = q
  end
  local v, data = view({ quests = quests })
  v:ScrollTo(cardItem(v, 9004).y - 200)
  local it = cardItem(v, 9004)
  local w = cardW(v, 9004)
  ok(w ~= nil, "A: the card to fold is in view")
  if w then
    local yBefore = rectOf(w.f)[2]
    local hBefore = it.h
    scriptOf(w.foldB, "OnClick")(w.foldB, "LeftButton")
    local now = cardItem(v, 9004)
    local w2 = cardW(v, 9004)
    ok(now.h < hBefore and now.plan.folded, "A: the card folded (" .. hBefore .. " to " .. now.h .. ")")
    ok(w2 and math.abs(rectOf(w2.f)[2] - yBefore) < 0.6, "A: the folded card stayed where it was on screen")
    eq(data.calls[#data.calls][1] .. " " .. tostring(data.calls[#data.calls][2]) .. " " .. tostring(data.calls[#data.calls][3]),
      "fold 9004 true", "A: the fold arrow asks the data to fold that card")
    -- the folded card's own arrow stands where the open card's stood (a press on it stays under the pointer), and
    -- opens the card again, where it was
    local fx = rectOf(w.foldB)[1]
    ok(w2 and math.abs(rectOf(w2.line.foldB)[1] - fx) < 0.6, "A: the folded line's arrow stands where the open card's did")
    scriptOf(w2.line.foldB, "OnClick")(w2.line.foldB, "LeftButton")
    local back = cardItem(v, 9004)
    local w3 = cardW(v, 9004)
    ok(not back.plan.folded and back.h == hBefore, "A: the folded line's arrow opens the card again (" .. back.h .. ")")
    ok(w3 and math.abs(rectOf(w3.f)[2] - yBefore) < 0.6 and w3.open:IsVisible() and not w3.line.f:IsVisible(), "A: and it is the open card again, where it was")
  end
  -- "Minimize all" with the "Still to do here" heading in view: that heading stays where it was on screen
  local th = v:itemOf("group:todo")
  v:ScrollTo(th.y - 300)
  local hw0 = widgetOf(v, "group:todo")
  local y0 = hw0 and rectOf(hw0.f)[2]
  scriptOf(v.foldAllB, "OnClick")(v.foldAllB, "LeftButton")
  local hw1 = widgetOf(v, "group:todo")
  ok(y0 and hw1 and math.abs(rectOf(hw1.f)[2] - y0) < 0.6, "A: Minimize all keeps the heading in view where it was on screen ("
    .. tostring(y0) .. ", " .. tostring(hw1 and rectOf(hw1.f)[2]) .. ")")
  scriptOf(v.foldAllB, "OnClick")(v.foldAllB, "LeftButton")
  local hw = widgetOf(v, "group:todo") or (function() v:ScrollTo(v:itemOf("group:todo").y) return widgetOf(v, "group:todo") end)()
  scriptOf(hw.f, "OnClick")(hw.f, "LeftButton")
  local left = 0
  for _, x in ipairs(v.items) do if x.kind == "card" and not x.card.done then left = left + 1 end end
  eq(left, 0, "A: a folded group is its heading alone")
end

-- ---- long titles wrap, nothing is cut -----------------------------------------------------------------------------
do
  local v = view({ quests = Scenes.HUB_CARDS_LONG, tracked = { [9201] = true } })
  local w = cardW(v, 9201)
  ok(w ~= nil, "A: the long card is drawn")
  if w then
    ok(w.name:GetNumLines() >= 2, "A: the long title wraps (" .. w.name:GetNumLines() .. " lines)")
    local n, f = rectOf(w.name), rectOf(w.f)
    ok(n[2] + w.name:GetStringHeight() <= f[4] - HC.SIZE.cardPadY + 0.6, "A: the wrapped title is not cut: every line inside its card")
    ok(w.trackOn:IsVisible(), "A: a tracked quest's box is filled")
    local count = w.objs[2] and w.objs[2].count:GetText()
    eq(count, "140 / 150", "A: a large count")
    local c, b = rectOf(w.objs[2].count), rectOf(w.objs[2].bar)
    ok(b[3] <= c[1] + 0.6, "A: the bar still ends before a wide count")
    eq(w.objs[7] and w.objs[7].count:GetText(), "? / 5", "A: the model's own count words are drawn as they are")
    for i, o in ipairs(w.objs) do
      local wr, rr = rectOf(o.words), rectOf(o.f)
      if o.f:IsVisible() and wr[2] + o.words:GetStringHeight() > rr[4] + 0.6 then ok(false, "A: objective " .. i .. "'s words run out of their row") end
    end
  end
  local r = cardW(v, 9202)
  if r then
    local hl, f = rectOf(r.handLink), rectOf(r.f)
    ok(hl[2] + r.handLink:GetStringHeight() <= f[4] - HC.SIZE.cardPadY + 0.6 and hl[3] <= f[3], "A: a long hand-in line wraps inside its card, not cut (" .. table.concat(hl, ",") .. " / " .. table.concat(f, ",") .. " h " .. r.handLink:GetStringHeight() .. ")")
  end
end

-- ---- 900 wide: two columns, not stretched ---------------------------------------------------------------------------
do
  local v = view(nil, 900, 686, 380)
  eq(v.view.cols, 2, "A: 900 wide: two columns of cards")
  ok(v.view.colW < 450 and v.view.colW >= HC.SIZE.colMin, "A: each about as wide as at 410 (" .. math.floor(v.view.colW) .. ")")
  local v2 = view(nil, 410, 686)
  eq(v2.view.cols, 1, "A: 410 wide: one column")
  local v3 = view(nil, 1349, 686, 0)
  eq(v3.view.cols, 3, "A: 1349 wide (the plan's 3440 x 1440 example): three columns")
end

-- ---- empty states ------------------------------------------------------------------------------------------------
do
  local function notes(v) local t = {} for _, it in ipairs(itemsOf(v, "note")) do t[#t + 1] = it.text end return table.concat(t, " | ") end
  local v = view({ quests = {}, elsewhere = {} })
  ok(notes(v):find("Your quest log is empty.", 1, true), "A: nothing in the log: the empty words (" .. notes(v) .. ")")
  eq(#itemsOf(v, "card") + #itemsOf(v, "head"), 0, "A: nothing in the log: no heading, no card")
  local z = view({ quests = {} })
  ok(notes(z):find(HC.WORDS.noneHere, 1, true) and #itemsOf(z, "row") == 2, "A: none for this zone: a line says so, the rows elsewhere follow")
  local f, data, env = view()
  data.foldGroup("ready", true) data.foldGroup("todo", true) data.foldGroup("elseReady", true) data.foldGroup("else", true)
  f:Paint(env)
  ok(notes(f):find(HC.WORDS.allFolded, 1, true) and #itemsOf(f, "head") == 3, "A: everything folded: three headings and the line saying how to open them")
  local un = view({ unknown = true })
  ok(notes(un) == "Your quest log has not been read yet." and (un.countFs:GetText() or "") == "",
    "A: the log not read (another character shown): the model's own line, no count, not \"empty\" (" .. notes(un) .. ")")
  -- two rows of the same quest (a held goal listed twice): two keys, both drawn
  local dup = view({ quests = {}, elsewhere = { { quest = 9101, name = "The Everlook Report", zone = "Winterspring" },
    { quest = 9101, name = "The Everlook Report", zone = "Winterspring" } } })
  local rows = itemsOf(dup, "row")
  ok(#rows == 2 and rows[1].key ~= rows[2].key and widgetOf(dup, rows[1].key) and widgetOf(dup, rows[2].key)
    and widgetOf(dup, rows[1].key) ~= widgetOf(dup, rows[2].key), "A: two rows of one quest id get two keys and two rows drawn ("
    .. tostring(rows[1] and rows[1].key) .. ", " .. tostring(rows[2] and rows[2].key) .. ")")
  -- an estimated experience keeps its "~"
  local est = view({ quests = { { quest = 9501, name = "A Guess", colour = "yellow", xp = 1200, xpEst = true, money = 50 } }, elsewhere = {} })
  local ew = cardW(est, 9501)
  ok(ew and ew.reward:GetText():find("~1,200 xp", 1, true) ~= nil, "A: an estimated experience is drawn with its ~ (" .. tostring(ew and ew.reward:GetText()) .. ")")
  ok(HC.xpWords({ xp = 1200, xpText = "~1,200 xp at 20" }) == "~1,200 xp at 20", "A: the model's own experience words win when it hands them (xpText)")
  local nc = view({ cap = false })
  eq(nc.countFs:GetText(), "7 in your log", "A: no log limit reported: no \"of N\"")
end

-- ---- review S06: marks, the header over the list, the counts' column, the rest ------------------------------------
-- a frame takes the mouse: its EnableMouse as last set; a Button never set takes it (the game's default)
local function takesMouse(o)
  local s = P(o)
  local fl = s.flags and s.flags.EnableMouse
  if fl then return fl[1] == true end
  return s.kind == "Button"
end
-- every visible frame under root that takes the mouse and holds the point (clipping ignored: whether a clipped
-- child takes the mouse in Forever is not known, notes/hub-seams.md), the topmost first (strata, then level)
local STRATA_ORDER = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5 }
local function mouseAt(root, x, y)
  local hits = {}
  local function walk(o)
    local s = P(o)
    if not s or not s.isFrame then return end
    if o:IsVisible() and takesMouse(o) then
      local r = rectOf(o)
      if r and x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4] then hits[#hits + 1] = o end
    end
    for _, kid in ipairs(s.kids) do walk(kid) end
  end
  walk(root)
  table.sort(hits, function(a, b)
    local sa, sb = STRATA_ORDER[a:GetFrameStrata()] or 3, STRATA_ORDER[b:GetFrameStrata()] or 3
    if sa ~= sb then return sa > sb end
    return a:GetFrameLevel() > b:GetFrameLevel()
  end)
  return hits
end
local function overlaps(a, b) return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] end

-- MF1: a held quest not finished shows "!" (take) in its difficulty colour; a ready one "?" (turnin)
do
  local v = view()
  local todo, ready = cardW(v, 9003), cardW(v, 9001)
  eq(todo and todo.mark.mark, "take", "S06 MF1: a to-do card's mark is the \"!\" (take), not the map's grey \"?\"")
  eq(todo and todo.mark.colourKey, "yellow", "S06 MF1: in the model's markColour (yellow on an orange quest, as the mock-up draws it and P2-043 says)")
  eq(ready and ready.mark.mark, "turnin", "S06 MF1: a ready card's mark is the \"?\" (turnin)")
  v:ScrollTo(v.total)
  local rw
  for _, it in ipairs(itemsOf(v, "row")) do rw = rw or widgetOf(v, it.key) end
  eq(rw and rw.mark.mark, "take", "S06 MF1: an elsewhere row's mark is the \"!\" too")
  -- a row elsewhere opens at its own zone (as Panel.rowClick does)
  if rw then
    scriptOf(rw.nameB, "OnClick")(rw.nameB, "LeftButton")
    local st = v.host.state
    eq(st.openedZone[#st.opened], rw.item.row.zoneKey, "S06 note 4: an elsewhere row opens its quest at its own zone")
  end
end

-- MF2: a card scrolled under the header: "Minimize all" is the topmost thing that takes the mouse there, and no
-- control of the list that takes the mouse lies under the header at all
do
  local quests = {}
  for i = 1, 30 do          -- enough that every card can be scrolled up under the header
    local q = {}
    for k, x in pairs(Scenes.HUB_CARDS_MOCK[(i - 1) % 5 + 1]) do q[k] = x end
    q.quest, q.name = 9700 + i, q.name .. " " .. i
    quests[i] = q
  end
  local v = view({ quests = quests, elsewhere = {} })
  local fb = rectOf(v.foldAllB)
  local cx, cy = (fb[1] + fb[3]) / 2, (fb[2] + fb[4]) / 2
  local headR = rectOf(v.head)
  -- scroll each to-do card so its track box's centre lies at the button's centre height
  local tried, underBtn, topOk, clear = 0, 0, true, true
  local bad = {}
  for _, it in ipairs(itemsOf(v, "card")) do
    if it.plan.trackY then
      v:ScrollTo(it.y + it.plan.trackY + HC.SIZE.trackBox / 2 - (cy - headR[4]))
      local w = widgetOf(v, it.key)
      if w and w.trackB:IsVisible() then
        tried = tried + 1
        local tr = rectOf(w.trackB)
        if overlaps(tr, fb) then
          underBtn = underBtn + 1
          -- the point where the track box and the button overlap: what a press there reaches
          local px = (math.max(tr[1], fb[1]) + math.min(tr[3], fb[3])) / 2
          local py = (math.max(tr[2], fb[2]) + math.min(tr[4], fb[4])) / 2
          local hits = mouseAt(v.frame, px, py)
          if hits[1] ~= v.foldAllB then topOk = false bad[#bad + 1] = tostring(it.key) end
        end
        -- nothing of the list that takes the mouse overlaps the header
        local function walk(o)
          local s = P(o)
          if not s or not s.isFrame then return end
          if o ~= v.body and o:IsVisible() and takesMouse(o) then
            local r = rectOf(o)
            if r and overlaps(r, headR) then clear = false bad[#bad + 1] = "under: " .. tostring(it.key) end
          end
          for _, kid in ipairs(s.kids) do walk(kid) end
        end
        walk(v.body)
      end
    end
  end
  ok(tried >= 5 and underBtn >= 1, "S06 MF2: cards scrolled so their track box lies under Minimize all (" .. tried .. " tried, " .. underBtn .. " right under it)")
  ok(topOk, "S06 MF2: Minimize all is the topmost frame taking the mouse at its centre (" .. table.concat(bad, ", ") .. ")")
  ok(clear, "S06 MF2: no control of a card half under the header takes the mouse (" .. table.concat(bad, ", ") .. ")")
  ok(v.head:GetFrameLevel() > v.body:GetFrameLevel() + 5, "S06 MF2: the header's level is above the list's")
end

-- SF4: the counts in one right-aligned column, the bars lined up from card to card
do
  local v = view({ quests = Scenes.HUB_CARDS_LONG, elsewhere = {} })
  v:ScrollTo(0)
  local rights, bars = {}, {}
  for _, it in ipairs(itemsOf(v, "card")) do
    local w = widgetOf(v, it.key)
    if w then
      for _, o in ipairs(w.objs) do
        if o.f:IsVisible() and o.count:IsVisible() then rights[#rights + 1] = rectOf(o.count)[3] end
        if o.f:IsVisible() and o.bar:IsVisible() then bars[#bars + 1] = rectOf(o.bar)[3] end
      end
    end
  end
  local function same(t) for i = 2, #t do if math.abs(t[i] - t[1]) > 0.6 then return false end end return #t >= 2 end
  ok(same(rights), "S06 SF4: every count ends at one right edge (" .. table.concat(rights, ",") .. ")")
  ok(same(bars), "S06 SF4: every bar ends at one x, card to card (" .. table.concat(bars, ",") .. ")")
end

-- SF9: no experience and no money: no empty reward line; the track box on the title line; "reputation" when said
do
  local v = view({ quests = Scenes.HUB_CARDS_LONG, elsewhere = {} })
  local it = cardItem(v, 9203)
  ok(it and it.plan.rewardY == nil and it.plan.trackTitle, "S06 SF9: a card with no reward has no reward line; its track box joins the title line")
  local w = cardW(v, 9203) or (function() v:ScrollTo(it.y) return cardW(v, 9203) end)()
  if w then
    local tb, nm = rectOf(w.trackB), rectOf(w.name)
    ok(tb[2] < nm[2] + HC.SIZE.titleLine and tb[1] >= nm[3], "S06 SF9: the track box sits on the title line, after the name")
  end
  ok(HC.rewardText({ reputation = true }):find("reputation", 1, true) ~= nil, "S06 SF9: \"reputation\" when the model says the reward is reputation")
  ok(HC.rewardText({ failed = true, xpText = "4,300 xp" }):find("Failed", 1, true) ~= nil, "S06 SF7: a failed quest says Failed on its reward line")
  local fi = cardItem(v, 9204)
  ok(fi and fi.plan.reward:find("Failed", 1, true) ~= nil, "S06 SF7: the failed card is drawn with Failed")
end

-- SF7: goal rows show their own line, notInGame's label first
do
  local v = view({ quests = {}, elsewhere = {}, goals = Scenes.HUB_CARDS_GOALS })
  local infos = {}
  for _, it in ipairs(itemsOf(v, "row")) do infos[#infos + 1] = it.plan.info end
  local all = table.concat(infos, " | ")
  ok(all:find("in Andorhal", 1, true) and all:find("not in the game yet", 1, true), "S06 SF7: goal rows draw their line and their notInGame label (" .. all .. ")")
end

-- SF8: a finished objective of one line is struck; one of two lines is faint alone
do
  local v = view({ quests = Scenes.HUB_CARDS_LONG, elsewhere = {} })
  local it = cardItem(v, 9201)
  local one, two = it.plan.objs[4], it.plan.objs[5]
  ok(one.done and one.oneLine and two.done and not two.oneLine, "S06 SF8: one finished objective of one line, one of two")
  local w = cardW(v, 9201)
  if w then
    ok(w.objs[4].strike:IsVisible() and not w.objs[5].strike:IsVisible(), "S06 SF8: the one-line one is struck, the two-line one is not")
  end
end

-- SF3: a repaint measures nothing it measured before; SF2: a measure too small is corrected from the shown text
do
  local v = view({ quests = Scenes.HUB_CARDS_LONG }, 410, 300)          -- 300 high: the list is longer than the column
  v:ScrollTo(40)
  local asked = v.m.asked
  v:Paint()
  eq(v.m.asked, asked, "S06 SF3: a repaint of the same list asks the client for no new measure")
  eq(v.off, 40, "S06 SF3: and keeps the scroll place")
  -- the hidden measurer answers one line for a long title: the shown title is taller, it is learned, the card grows
  local w0 = cardW(v, 9201)
  local trueH = w0 and w0.name:GetStringHeight()
  v.m.cacheH, v.m.cacheW = {}, {}
  local fs = v.m.h.name
  local real = fs.GetStringHeight
  fs.GetStringHeight = function() return 20 end
  v:ScrollTo(0)
  v:Paint()
  fs.GetStringHeight = real
  local it = cardItem(v, 9201)
  ok(trueH and trueH > 30 and it.plan.nameH >= trueH - 0.5, "S06 SF2: a title measured short is learned from the shown text (" .. tostring(it.plan.nameH) .. " for " .. tostring(trueH) .. ")")
end

-- SF5 and SF6: every text 50% wider (the owner's wider face): the header's count clear of Minimize all; no two texts
-- of a card overlap; every text inside its card
do
  local saved = {}
  for k, x in pairs(PC.TEXT.em) do saved[k] = x PC.TEXT.em[k] = x * 1.5 end
  for _, case in ipairs({ { 40, 410 }, { false, 410 }, { 40, 360 } }) do
    local cap, width = case[1], case[2]
    local v = view({ cap = cap, quests = (function() local t = {} for _, q in ipairs(Scenes.HUB_CARDS_MOCK) do t[#t + 1] = q end for _, q in ipairs(Scenes.HUB_CARDS_LONG) do t[#t + 1] = q end return t end)() }, width, 686)
    local c, b = rectOf(v.countFs), rectOf(v.foldAllB)
    ok(c[3] <= b[1] - 4 or c[2] >= b[4], "S06 SF5: wide face, " .. width .. " wide: the count line clear of Minimize all (count " .. table.concat(c, ",") .. ", button " .. table.concat(b, ",") .. ")")
    local cr = rectOf(v.chips[1].b)
    ok(cr[2] >= c[4] - 0.6, "S06 SF5: wide face: the chips below the count line")
    local fails = {}
    for pass = 1, 6 do
      v:ScrollTo((pass - 1) * 400)
      for _, it in ipairs(itemsOf(v, "card")) do
        local w = widgetOf(v, it.key)
        if w then
          local f = rectOf(w.f)
          local texts = {}
          local function add(fs, nm)
            if fs:IsVisible() and (fs:GetText() or "") ~= "" then
              local r = rectOf(fs)
              local h = fs:GetStringHeight()
              local wd = math.min(fs:GetStringWidth(), r[3] - r[1])
              local jr = (fs.GetJustifyH and fs:GetJustifyH() == "RIGHT") and r[3] - wd or r[1]
              texts[#texts + 1] = { jr, r[2], jr + wd, r[2] + h, nm }
            end
          end
          add(w.name, "name") add(w.reward, "reward") add(w.handFs, "hand") add(w.handLink, "handLink") add(w.doneFs, "done") add(w.chainFs, "chain")
          for i, o in ipairs(w.objs) do if o.f:IsVisible() then add(o.words, "words" .. i) add(o.place, "place" .. i) add(o.count, "count" .. i) end end
          for _, t in ipairs(texts) do
            if t[1] < f[1] - 0.6 or t[3] > f[3] + 0.6 or t[2] < f[2] - 0.6 or t[4] > f[4] + 0.6 then fails[#fails + 1] = it.key .. " " .. t[5] .. " outside" end
          end
          for i = 1, #texts do for j = i + 1, #texts do
            local a, bb = texts[i], texts[j]
            if a[1] < bb[3] - 0.6 and bb[1] < a[3] - 0.6 and a[2] < bb[4] - 0.6 and bb[2] < a[4] - 0.6 then fails[#fails + 1] = it.key .. " " .. a[5] .. "/" .. bb[5] end
          end end
        end
      end
    end
    ok(#fails == 0, "S06 SF6: wide face (cap " .. tostring(cap) .. "): no text of a card over another or outside it (" .. table.concat(fails, "; ") .. ")")
  end
  for k, x in pairs(saved) do PC.TEXT.em[k] = x end
end

-- SF1: the track box is one switch
do
  HC.TRACK_BOX = false
  local v = view()
  local any = false
  for _, pw in ipairs(v.pools.card) do if pw.trackB:IsVisible() or pw.line.trackB:IsVisible() then any = true end end
  for _, pw in ipairs(v.pools.row) do if pw.trackB:IsVisible() then any = true end end
  ok(not any, "S06 SF1: HubCards.TRACK_BOX = false: no card and no line shows a track box")
  local rw
  for _, it in ipairs(itemsOf(v, "row")) do rw = rw or widgetOf(v, it.key) end
  -- (M1-095) a row elsewhere is a one-line row: its words are `rest`
  local words = rw and (rw.item.plan.cut and (shown(rw.rest) and rw.rest or rw.place) or rw.info)
  ok(rw and math.abs(rectOf(words)[3] - (rectOf(rw.f)[3] - HC.SIZE.lineRight)) < 0.6, "S06 SF1: and a line's words then end at the line's edge (no room kept)")
  HC.TRACK_BOX = true
end

-- note 6: no "Minimize all" with no card
do
  local v = view({ quests = {}, elsewhere = {} })
  ok(not v.foldAllB:IsVisible(), "S06 note 6: an empty log shows no Minimize all")
end

---------------------------------------------------------------------------------------------------------------
-- 2026-12-14, after the owner's first look in game ("I'd like to see a lot more at a time"; "having some better
-- organization/clarity on what is finished vs what isn't would help"; "There needs to be a track/untrack button for
-- the in your log elsewhere for each quest"). The made-up log of the scene hub-cards-log (Scenes.HUB_CARDS_LOG): one
-- quest of this zone, twenty elsewhere (five ready, fifteen to do in six zones), in a 380 x 600 column.
---------------------------------------------------------------------------------------------------------------
local LOG = Scenes.HUB_CARDS_LOG
local function logView(extra, w, h)
  local o = { quests = LOG.here, elsewhere = LOG.elsewhere, tracked = {}, cap = 25 }
  for k, x in pairs(extra or {}) do o[k] = x end
  return view(o, w or 380, h or 600, 899)
end
local function rowItem(v, id) for _, it in ipairs(v.items) do if it.kind == "row" and it.row.quest == id then return it end end return nil end
local function rowW(v, id)
  local it = rowItem(v, id)
  if not it then return nil end
  if not widgetOf(v, it.key) then v:ScrollTo(it.y - 100) end
  return widgetOf(v, it.key)
end
local function inked(fs, c)
  local r, g, b = fs:GetTextColor()
  return math.abs(r - c[1]) < 0.01 and math.abs(g - c[2]) < 0.01 and math.abs(b - c[3]) < 0.01
end
-- where a text's letters are: its box cut to its string's width (from the right for a right-justified text)
local function drawn(fs)
  local r = rectOf(fs)
  local wd = math.min(fs:GetStringWidth(), r[3] - r[1])
  local x = (fs.GetJustifyH and fs:GetJustifyH() == "RIGHT") and r[3] - wd or r[1]
  return { x, r[2], x + wd, r[2] + fs:GetStringHeight() }
end
local function chipsText(v) return v.chips[1].fs:GetText() .. "|" .. v.chips[2].fs:GetText() .. "|" .. v.chips[3].fs:GetText() end
local function headKeys(v) local t = {} for _, it in ipairs(itemsOf(v, "head")) do t[#t + 1] = it.group.key end return table.concat(t, ",") end

-- ---- the sizes: much more at a time -------------------------------------------------------------------------------
do
  local v = logView()
  local it = cardItem(v, 9801)
  eq(it and it.h, 87, "dense: a card with three objectives is 87 high (157 with the mock-up's sizes, the place under each objective)")
  local same = 0
  for _, q in ipairs(it.plan.objs) do if q.same then same = same + 1 end end
  eq(same, 3, "dense: each of its three places stands on its objective's own line")
  eq(HC.FONT.name[1] .. " " .. HC.FONT.name[2], "title 14", "dense: a card's title is the serif face at 14 (17 before)")
  eq(HC.SIZE.rowH, 19, "dense: a condensed line is 19 high (22 before)")
  local lines = 0
  for _, r in ipairs(itemsOf(v, "row")) do if r.y >= v.off and r.y + r.h <= v.off + v:viewH() then lines = lines + 1 end end
  ok(lines >= 15, "dense: 380 x 600, one open card: " .. lines .. " of the 20 quests elsewhere are whole in view, with their headings")
  eq(v.headH, 58, "dense: the header is 58 high (72 before)")
  -- a place that does not fit its objective's line goes under the words, whole (nothing is cut)
  local lv = view({ quests = Scenes.HUB_CARDS_LONG, elsewhere = {} })
  local lw = cardW(lv, 9201)
  local q1, o1 = lw.item.plan.objs[1], lw.objs[1]
  local words, place = rectOf(o1.words), rectOf(o1.place)
  ok(q1.same ~= true and math.abs(place[1] - words[1]) < 0.6 and place[2] >= words[4] - 0.6,
    "dense: a place that does not fit beside long words sits under them, at their left edge")
  ok(o1.place:GetStringWidth() <= place[3] - place[1] + 0.6 or o1.place:GetNumLines() > 1, "dense: and it is whole there")
  local q3, o3 = lw.item.plan.objs[3], lw.objs[3]
  ok(q3.same == true and math.abs(rectOf(o3.place)[1] - (rectOf(o3.words)[3] + HC.SIZE.placeGap)) < 0.6,
    "dense: in the same card a short objective has its place on its own line")
  -- words of ONE line whose place does not fit the rest of that line: the place goes under, whole, clear of the count
  local far = "The far bank of the river under the old mill, east of the second bridge"
  local sv = view({ elsewhere = {}, quests = { { quest = 9811, name = "A Long Way", level = 12, colour = "yellow", xp = 100,
    objectives = { { text = "Bone Dust", have = 3, need = 10, place = { text = far, at = { zone = "m1420", x = 47, y = 34 } } } } } } }, 380, 600, 899)
  local sw = cardW(sv, 9811)
  local sq, so = sw.item.plan.objs[1], sw.objs[1]
  ok(sq.oneLine == true and sq.wordsNat + HC.SIZE.placeGap + sq.placeNat > sq.wordsW, "dense (the case): one line of words, and its place does not fit beside them")
  local swords, splace, scount = rectOf(so.words), drawn(so.place), rectOf(so.count)
  ok(sq.same ~= true and splace[2] >= swords[4] - 0.6 and math.abs(splace[1] - swords[1]) < 0.6, "dense: that place sits under its words, at their left edge")
  ok(so.place:GetStringWidth() <= rectOf(so.place)[3] - rectOf(so.place)[1] + 0.6 or so.place:GetNumLines() > 1, "dense: whole")
  ok(not (splace[1] < scount[3] - 0.6 and scount[1] < splace[3] - 0.6 and splace[2] < scount[4] - 0.6 and scount[2] < splace[4] - 0.6), "dense: and clear of the count")
end

-- ---- finished against unfinished: the groups, the zones, the rows ---------------------------------------------------
do
  local v = logView()
  local C = NS.Skin.C
  eq(headKeys(v), "todo,elseReady,else", "order: this zone's, then ready elsewhere, then still to do elsewhere")
  local hw = widgetOf(v, "group:elseReady")
  eq(hw and hw.fs:GetText(), "READY TO HAND IN, ELSEWHERE 5", "order: the ready heading elsewhere, with its count")
  ok(hw and inked(hw.fs, C.hubGreen), "order: that heading is green")
  local tw = widgetOf(v, "group:else")
  eq(tw and tw.fs:GetText(), "STILL TO DO, ELSEWHERE 15", "order: the to-do heading elsewhere, with its count")
  ok(tw and not inked(tw.fs, C.hubGreen), "order: and it is not green")
  local zs, order = {}, {}
  for _, it in ipairs(itemsOf(v, "zone")) do zs[#zs + 1] = it.zone.name .. " " .. it.zone.n end
  eq(table.concat(zs, " | "), "Silverpine Forest 5 | Tirisfal Glades 4 | Hillsbrad Foothills 3 | Other zones 3",
    "order: the zones as small headings, the one with the most quests first; the zones of one quest together last")
  local lastY = -1
  local rising = true
  for _, it in ipairs(v.items) do
    if it.group == "else" then
      order[#order + 1] = it.kind == "zone" and ("[" .. it.zone.name .. "]") or tostring(it.row.quest)
      if it.y < lastY then rising = false end
      lastY = it.y + it.h
    end
  end
  eq(table.concat(order, " "), "[Silverpine Forest] 9911 9912 9913 9914 9915 [Tirisfal Glades] 9921 9922 9923 9924 [Hillsbrad Foothills] 9931 9932 9933 [Other zones] 9961 9951 9941",
    "order: each zone's heading, then its rows; the single zones by name")
  ok(rising, "order: each under the one before, none over another")
  -- a zone's heading: its name, its count against the name, a hairline after the count
  local zi = itemsOf(v, "zone")[1]
  local zw = widgetOf(v, zi.key)
  ok(zw and zw.fs:GetText() == "Silverpine Forest" and zw.n:GetText() == "5", "order: a zone heading says the zone and how many")
  if zw then
    local a, b, c = rectOf(zw.fs), rectOf(zw.n), rectOf(zw.rule)
    ok(math.abs(b[1] - (a[3] + 6)) < 0.6 and c[1] >= b[3] + 7.4, "order: the count stands against the name's right edge, the hairline after the count")
    ok(not (P(zw.f).flags and P(zw.f).flags.EnableMouse and P(zw.f).flags.EnableMouse[1] == true), "order: a zone heading takes no mouse")
    -- (review note 10) the hairline on whole pixels, under every heading in view
    local half, seenZ = {}, 0
    for _, it in ipairs(itemsOf(v, "zone")) do
      local w2 = widgetOf(v, it.key)
      if w2 and w2.f:IsVisible() then
        seenZ = seenZ + 1
        local fr, rl = rectOf(w2.f), rectOf(w2.rule)
        if fr[2] % 1 == 0 and (rl[2] % 1 ~= 0 or rl[4] % 1 ~= 0 or math.abs(math.abs(rl[4] - rl[2]) - 1) > 0.01) then half[#half + 1] = it.zone.name .. " " .. rl[2] end
      end
    end
    ok(seenZ >= 2 and #half == 0, "order: every zone heading's hairline is one pixel high on whole pixels (" .. seenZ .. " seen; " .. table.concat(half, ", ") .. ")")
  end
  -- a row under its zone's heading does not repeat the zone; it says how far the quest is, before the experience
  local r = rowItem(v, 9912)
  ok(r and not r.plan.info:find("Silverpine", 1, true), "rows: a row under its zone's heading does not repeat the zone")
  local a, b = r.plan.info:find("0/3", 1, true), r.plan.info:find("1,350 xp", 1, true)
  ok(a and b and a < b, "rows: it says how far the quest is (0/3), before the experience")
  ok(rowItem(v, 9914).plan.info:find("/", 1, true) == nil, "rows: a quest with nothing to count says no figure")
  local o = rowItem(v, 9941)
  ok(o.plan.info:find("The Barrens", 1, true) and o.plan.info:find("5/12", 1, true), "rows: a row under \"Other zones\" says its zone, then how far")
  ok(rowItem(v, 9915).plan.info:find("Failed", 1, true) ~= nil, "rows: a failed quest says Failed")
  local d = rowItem(v, 9902)
  ok(d.plan.info:find("The Sepulcher", 1, true) and not d.plan.info:find("/", 1, true), "rows: a ready row says where it is handed in, and no progress figure")
  ok(rowItem(v, 9905).plan.info:find("The Barrens", 1, true) ~= nil, "rows: a ready row whose hand-in has no place says its zone")
  -- a ready row: green name, a green band, "?", DONE; the words end before DONE, DONE before the box's room
  local dw = rowW(v, 9902)
  ok(dw and dw.band:IsVisible() and dw.doneFs:IsVisible() and dw.doneBg:IsVisible() and dw.mark.mark == "turnin" and inked(dw.name, C.hubGreen),
    "rows: a ready row is green all over: its band, its name, a \"?\" and DONE")
  if dw then
    -- (M1-095) a one-line row: the name, the place, the rest
    -- (M1-102 fix round) the place outlasts what the quest gives: the words may all be gone at 380
    local hasRest = dw.rest:IsVisible()
    local chip, box, fr = rectOf(dw.doneBg), rectOf(dw.trackB), rectOf(dw.f)
    local info = hasRest and drawn(dw.rest) or drawn(dw.place)
    ok(math.abs(info[3] - (chip[1] - HC.SIZE.lineChipGap)) < 0.6, "rows: the words (or the place) end against DONE's left edge")
    ok(chip[3] <= box[1] - HC.SIZE.infoGap + 0.6 and math.abs(box[3] - (fr[3] - HC.SIZE.lineRight)) < 0.6, "rows: DONE before the track box, the box at the row's right edge")
    local pl = drawn(dw.place)
    ok(dw.place:IsVisible() and (not hasRest or math.abs(pl[3] - info[1]) < 0.6), "rows: the place stands against the words' left edge")
    ok(drawn(dw.name)[3] <= pl[1] - 0.6, "rows: the name ends before the place begins")
  end
  local uw = rowW(v, 9912)
  ok(uw and not uw.band:IsVisible() and not uw.doneFs:IsVisible() and not uw.doneBg:IsVisible() and uw.mark.mark == "take" and inked(uw.name, C.hubText),
    "rows: a row still to do has no band, no DONE, a \"!\" and a plain name")
  -- same-named quests stay told apart: both tags are drawn, whole (M1-095: the base name may be cut, the tag never)
  local s1, s2 = rowW(v, 9922), nil
  local function full(w) return w and (w.name:GetText() .. (w.tail:IsVisible() and (" " .. w.tail:GetText()) or "")) end
  local n1 = full(s1)
  s2 = rowW(v, 9923)
  local n2 = full(s2)
  ok(n1 and n2 and n1 ~= n2 and n1:find("(from Deathguard Burgess)", 1, true) and n2:find("(from Executor Zygand)", 1, true),
    "rows: two quests of one name are drawn with their tags (" .. tostring(n1) .. " / " .. tostring(n2) .. ")")
  for _, w in ipairs({ s1, s2 }) do
    local t = drawn(w.tail)
    ok(w.tail:IsVisible() and w.tail:GetStringWidth() <= rectOf(w.tail)[3] - rectOf(w.tail)[1] + 0.6 and t[3] <= drawn(w.place:IsVisible() and w.place or w.rest)[1] + 0.6,
      "rows: the tag is whole and ends before the words (" .. w.tail:GetText() .. ")")
  end
  -- (M1-095) every row elsewhere is ONE line: no wrap, inside its row; a name cut by the game says itself whole in its tooltip
  local bad = {}
  for step = 0, 3 do
    v:ScrollTo(step * 200)
    for _, it in ipairs(itemsOf(v, "row")) do
      local w = widgetOf(v, it.key)
      if w then
        local nm, fr = rectOf(w.name), rectOf(w.f)
        if it.h ~= HC.SIZE.rowH or nm[2] + w.name:GetStringHeight() > fr[4] + 0.6 or P(w.name).wrap ~= false then bad[#bad + 1] = tostring(it.row.quest) end
        if it.plan.nameCut and HC.lineTip(it.row)[1].text ~= it.row.name then bad[#bad + 1] = it.row.quest .. " tip" end
      end
    end
  end
  eq(table.concat(bad, ","), "", "rows: every row elsewhere is one line, its name one line inside it; a cut name is whole in its tooltip")
end

-- ---- one look: a folded card is a condensed line ------------------------------------------------------------------
do
  local v, data, env = logView()
  local openFold = rectOf(cardW(v, 9801).foldB)[1]
  data.foldAll(true)
  v:Paint(env)
  local ci, ri = cardItem(v, 9801), rowItem(v, 9911)
  ok(ci.plan.folded and ci.h == ri.h and ci.h == HC.SIZE.rowH, "one look: a folded card is as high as a row elsewhere (" .. ci.h .. ", " .. ri.h .. ")")
  local cw, rw = cardW(v, 9801), rowW(v, 9911)
  cw = cardW(v, 9801)
  if cw and rw then
    local ln = cw.line
    -- (M1-095) a row elsewhere has its mark out at the left margin; a folded card keeps its fold arrow there, so its
    -- mark stays where the open card's is, right of the row's
    ok(rectOf(ln.mark.frame)[1] > rectOf(rw.mark.frame)[1] + 10 and math.abs(rectOf(ln.mark.frame)[1] - (rectOf(ln.foldB)[3] + 2)) < 6,
      "one look: its mark stands after its fold arrow, the row's out at the margin")
    ok(math.abs(rectOf(ln.trackB)[1] - rectOf(rw.trackB)[1]) < 0.6 and math.abs(drawn(ln.info)[3] - drawn(rw.rest)[3]) < 0.6,
      "one look: its words and its track box end where a row's do")
    ok(ln.mark.mark == "take" and ln.mark.size == rw.mark.size, "one look: the same mark, the same size")
    ok(ci.plan.info:find("0/3", 1, true) and ci.plan.info:find("1,150 xp", 1, true), "one look: it says how far the quest is and what it gives (" .. ci.plan.info .. ")")
    ok(math.abs(rectOf(ln.foldB)[1] - openFold) < 0.6, "one look: its arrow stands where the open card's did")
    ok(not cw.bg:IsVisible() and not cw.reward:IsVisible(), "one look: no box, no reward line")
  else
    ok(false, "one look: the folded card and a row are drawn")
  end
  -- a ready card folded: green as a ready row
  local rv, rdata, renv = view()
  rdata.foldAll(true)
  rv:Paint(renv)
  local gw = cardW(rv, 9001)
  ok(gw and gw.line.band:IsVisible() and gw.line.doneFs:IsVisible() and inked(gw.line.name, NS.Skin.C.hubGreen) and gw.line.mark.mark == "turnin",
    "one look: a ready card folded is green, with its \"?\" and DONE, as a ready row")
  ok(cardItem(rv, 9001).plan.info:find("The Bulwark", 1, true) ~= nil, "one look: and says where it is handed in")
end

-- ---- the track box on every condensed line ------------------------------------------------------------------------
do
  local v, data, env, host = logView()
  local G = NS.Game
  local gameCalls, saved = {}, {}
  for k, fn in pairs(G) do
    if type(fn) == "function" then saved[k] = fn G[k] = function(...) gameCalls[#gameCalls + 1] = k return fn(...) end end
  end
  local function tracks() local n = 0 for _, k in ipairs(gameCalls) do if k == "track" then n = n + 1 end end return n end
  local rowClicks = {}
  local realRow = NS.Panel.rowClick
  NS.Panel.rowClick = function(st, r, e, shift) rowClicks[#rowClicks + 1] = { r.id, shift } return realRow(st, r, e, shift) end
  local rw = rowW(v, 9912)
  ok(rw and rw.trackB:IsVisible() and not rw.trackOn:IsVisible(), "track: a row elsewhere has its track box, empty while the quest is not tracked")
  local tb, info, fr = rectOf(rw.trackB), drawn(rw.rest), rectOf(rw.f)
  ok(math.abs(tb[3] - (fr[3] - HC.SIZE.lineRight)) < 0.6 and tb[3] - tb[1] <= 12.6, "track: the box is small, at the row's right edge")
  ok(info[3] <= tb[1] - HC.SIZE.infoGap + 0.6, "track: the row's words stand to its left (pushed in)")
  ok(not overlaps(rectOf(rw.nameB), tb), "track: the box and the name's own press do not lie over each other")
  -- the row's own press opens the quest and tracks nothing
  local opened = #host.state.opened
  scriptOf(rw.nameB, "OnClick")(rw.nameB, "LeftButton")
  ok(#host.state.opened == opened + 1 and host.state.opened[#host.state.opened] == 9912, "track: a press on the row's name opens the quest")
  ok(#rowClicks == 0 and tracks() == 0, "track: and tracks nothing")
  -- the box tracks that quest and nothing else; it opens nothing
  opened = #host.state.opened
  rw = rowW(v, 9912)
  scriptOf(rw.trackB, "OnClick")(rw.trackB, "LeftButton")
  ok(#rowClicks == 1 and rowClicks[1][1] == 9912 and rowClicks[1][2] == true, "track: a press on a row's box goes through NS.Panel.rowClick(shift = true) for that quest")
  eq(tracks(), 1, "track: and reaches Game.track once")
  local only = true
  for _, k in ipairs(gameCalls) do if k ~= "track" and not k:find("^logCap") and not k:find("[Ss]tatus") then only = false end end
  ok(only, "track: no other action of the game (" .. table.concat(gameCalls, ", ") .. ")")
  eq(#host.state.opened, opened, "track: the box opens nothing")
  -- a ready row's box, and a folded card's
  rowClicks = {}
  local dw = rowW(v, 9903)
  scriptOf(dw.trackB, "OnClick")(dw.trackB, "LeftButton")
  ok(#rowClicks == 1 and rowClicks[1][1] == 9903, "track: a ready row's box tracks that quest")
  data.foldAll(true)
  v:Paint(env)
  v:ScrollTo(0)
  rowClicks = {}
  local cw = cardW(v, 9801)
  ok(cw and cw.line.trackB:IsVisible(), "track: a folded card's line has its track box")
  scriptOf(cw.line.trackB, "OnClick")(cw.line.trackB, "LeftButton")
  ok(#rowClicks == 1 and rowClicks[1][1] == 9801, "track: and it tracks that quest")
  rowClicks = {}
  cw = cardW(v, 9801)
  opened = #host.state.opened
  scriptOf(cw.line.nameB, "OnClick")(cw.line.nameB, "LeftButton")
  ok(#rowClicks == 0 and host.state.opened[#host.state.opened] == 9801 and #host.state.opened == opened + 1, "track: a press on the folded card's name opens it and tracks nothing")
  data.foldAll(false)
  -- the box follows the game's state (the model's `tracked`), whoever changed it
  env.tracked[9912] = true
  v:Paint(env)
  rw = rowW(v, 9912)
  ok(rw.trackOn:IsVisible() and rw.strip:IsVisible(), "track: tracked in the game: the box is filled, the row has its strip")
  -- its tooltip: Stop tracking / Track
  local tips = {}
  local realTip = NS.Skin.tipShow
  NS.Skin.tipShow = function(owner, rows) tips[#tips + 1] = rows end
  scriptOf(rw.trackB, "OnEnter")(rw.trackB)
  eq(tips[1] and tips[1][1] and tips[1][1].text, "Stop tracking", "track: a tracked quest's box says Stop tracking")
  scriptOf(rw.trackB, "OnLeave")(rw.trackB)
  env.tracked[9912] = nil
  v:Paint(env)
  rw = rowW(v, 9912)
  ok(not rw.trackOn:IsVisible() and not rw.strip:IsVisible(), "track: no longer tracked in the game: the box is empty again, the strip gone")
  scriptOf(rw.trackB, "OnEnter")(rw.trackB)
  eq(tips[2] and tips[2][1] and tips[2][1].text, "Track", "track: an untracked quest's box says Track")
  scriptOf(rw.trackB, "OnLeave")(rw.trackB)
  -- the name's tooltip says the row's figures in words
  scriptOf(rw.nameB, "OnEnter")(rw.nameB)
  local words = {}
  for _, row in ipairs(tips[3] or {}) do words[#words + 1] = tostring(row.text) end
  ok(table.concat(words, " | "):find("0 of 3 objectives finished", 1, true) ~= nil, "rows: the name's tooltip says the figure in words (" .. table.concat(words, " | ") .. ")")
  NS.Skin.tipShow = realTip
  -- a call the game refuses: what it answered is said, the box stays empty (as on a card)
  local said = {}
  local realPrint = NS.print
  NS.print = function(t) said[#said + 1] = tostring(t) end
  local wrapped = G.track
  G.track = function() return false, "The game would not track that." end
  scriptOf(rw.trackB, "OnClick")(rw.trackB, "LeftButton")
  G.track = wrapped
  NS.print = realPrint
  rw = rowW(v, 9912)
  ok(table.concat(said, " | "):find("The game would not track that.", 1, true) ~= nil and not rw.trackOn:IsVisible(),
    "track: a refused call is said in chat and the box stays empty (" .. table.concat(said, " | ") .. ")")
  for k, fn in pairs(saved) do G[k] = fn end
  NS.Panel.rowClick = realRow
  -- a goal that is not in the log has no box (only a held quest can be tracked), and keeps the box's room
  local gv = view({ quests = {}, elsewhere = {}, goals = Scenes.HUB_CARDS_GOALS })
  local gi = itemsOf(gv, "row")[1]
  local gw = gi and widgetOf(gv, gi.key)
  ok(gw and not gw.trackB:IsVisible() and gi.plan.boxRoom > 0, "track: a goal not in the log shows no box")
end

-- ---- review-first-look-ui.md, SF1 and SF6: a line's box after its frame was given another quest; the mouse; the repaint ----
do
  local G = NS.Game
  local realTrack, realRow = G.track, NS.Panel.rowClick
  local pressed, gameIds = {}, {}
  local v, data, env, host = view({ quests = LOG.here, elsewhere = LOG.elsewhere, tracked = {}, cap = 25 }, 380, 180, 899)
  -- the game's own answer: it tracks (or stops tracking) the quest asked for, and its state is what a paint reads
  G.track = function(id) gameIds[#gameIds + 1] = id env.tracked[id] = not env.tracked[id] or nil return true end
  NS.Panel.rowClick = function(st, r, e, shift) pressed[#pressed + 1] = r.id return realRow(st, r, e, shift) end
  local function mouseOn(f) local fl = P(f).flags and P(f).flags.EnableMouse return fl ~= nil and fl[1] == true end
  local function whole(it) return it.y >= v.off - 0.01 and it.y + it.h <= v.off + v:viewH() + 0.01 end
  local served = {}                                   -- a line's box -> the quests it was pressed for
  local presses, wrong, noMouse = 0, {}, 0
  -- every line whole in view (a row elsewhere or a folded card): its box pressed; the quest tracked must be its own
  local function pressAll(label)
    for _, it in ipairs(v.items) do
      local e = (it.kind == "row" and it.row) or (it.kind == "card" and it.plan.folded and it.card) or nil
      local wdg = e and whole(it) and widgetOf(v, it.key) or nil
      local ln = wdg and (it.kind == "row" and wdg or wdg.line) or nil
      if ln and ln.trackB:IsVisible() then
        if not mouseOn(ln.trackB) then noMouse = noMouse + 1 end
        local n, g = #pressed, #gameIds
        scriptOf(ln.trackB, "OnClick")(ln.trackB, "LeftButton")
        presses = presses + 1
        if not (#pressed == n + 1 and pressed[#pressed] == e.quest and #gameIds == g + 1 and gameIds[#gameIds] == e.quest) then
          wrong[#wrong + 1] = label .. ": the line of " .. tostring(e.quest) .. " tracked " .. tostring(pressed[#pressed])
        end
        served[ln.trackB] = served[ln.trackB] or {}
        served[ln.trackB][e.quest] = true
      end
    end
  end
  local function sweep(label)
    v:ScrollTo(0)
    local last, steps = -1, 0
    while v.off ~= last and steps < 60 do
      last = v.off
      pressAll(label)
      v:ScrollTo(v.off + 57)                          -- three lines a step: every frame is given other quests
      steps = steps + 1
    end
  end
  sweep("scrolled")
  -- folded, then regrouped (the chips), then open again: the same frames, other quests
  data.foldAll(true) v:Paint(env) sweep("every card folded")
  data.setChip("todo") v:Paint(env) sweep("the chip To do")
  data.setChip("done") v:Paint(env) sweep("the chip Done")
  data.setChip("all") data.foldAll(false) v:Paint(env) sweep("open again")
  local reused, boxes = 0, 0
  for _, ids in pairs(served) do
    boxes = boxes + 1
    local n = 0
    for _ in pairs(ids) do n = n + 1 end
    if n > 1 then reused = reused + 1 end
  end
  ok(presses >= 60 and reused >= 3, "SF1 (the case): " .. presses .. " presses on " .. boxes .. " boxes, " .. reused .. " of them pressed for more than one quest")
  eq(#wrong, 0, "SF1: a line's box tracks the quest its line shows NOW, after a scroll, a fold and a regroup (" .. table.concat(wrong, "; ", 1, math.min(#wrong, 3)) .. ")")
  eq(noMouse, 0, "SF1: every box whole in view takes the mouse")

  -- SF6 / B2-15: a line half under the header or past the column's foot has no live control
  for id in pairs(env.tracked) do env.tracked[id] = nil end
  v:Paint(env)
  local halfSeen, live = 0, {}
  for _, off in ipairs({ 9, 47, 104, 161, 218 }) do
    v:ScrollTo(off)
    for _, it in ipairs(v.items) do
      local wdg = it.kind == "row" and widgetOf(v, it.key) or nil
      if wdg and not whole(it) and it.y + it.h > v.off and it.y < v.off + v:viewH() then
        halfSeen = halfSeen + 1
        if mouseOn(wdg.trackB) then live[#live + 1] = "box of " .. it.row.quest .. " at " .. off end
        if mouseOn(wdg.nameB) then live[#live + 1] = "name of " .. it.row.quest .. " at " .. off end
      end
    end
  end
  ok(halfSeen >= 3, "SF6 (the case): rows cut by the header or the foot were seen (" .. halfSeen .. ")")
  eq(#live, 0, "SF6: a row not wholly in view has no live box and no live name (" .. table.concat(live, "; ", 1, math.min(#live, 3)) .. ")")

  -- SF6 / B2-16: the press repaints the column itself: the box fills with no paint asked from outside
  v:ScrollTo(0)
  local rw = rowW(v, 9912)
  ok(rw and not rw.trackOn:IsVisible(), "SF6 (the case): the row's box is empty before the press")
  scriptOf(rw.trackB, "OnClick")(rw.trackB, "LeftButton")
  rw = rowW(v, 9912)
  ok(env.tracked[9912] == true and rw.trackOn:IsVisible() and rw.strip:IsVisible(), "SF6: after the press the box is filled and the row has its strip, with no repaint from outside")
  scriptOf(rw.trackB, "OnClick")(rw.trackB, "LeftButton")
  rw = rowW(v, 9912)
  ok(env.tracked[9912] == nil and not rw.trackOn:IsVisible(), "SF6: a second press empties it again")

  -- SF6 / B2-17: the press asks Panel.canTrack itself: the box of a quest that cannot be tracked does nothing even
  -- when its script is run (a goal not in the log: its box is hidden, the script is still there)
  local gv = view({ quests = {}, elsewhere = {}, goals = Scenes.HUB_CARDS_GOALS })
  local gi = itemsOf(gv, "row")[1]
  local gw = gi and widgetOf(gv, gi.key)
  local n, g = #pressed, #gameIds
  ok(gw and type(gi.row.quest) == "number" and not NS.Panel.canTrack({ id = gi.row.quest }, env), "SF6 (the case): a goal with a quest id that cannot be tracked")
  scriptOf(gw.trackB, "OnClick")(gw.trackB, "LeftButton")
  ok(#pressed == n and #gameIds == g, "SF6: its box's own script tracks nothing (the press asks Panel.canTrack)")
  -- and a held quest once the track action is gone
  G.track = nil
  rw = rowW(v, 9912)
  n = #pressed
  scriptOf(rw.trackB, "OnClick")(rw.trackB, "LeftButton")
  eq(#pressed, n, "SF6: with no track action a press reaches nothing")
  G.track, NS.Panel.rowClick = realTrack, realRow
end

-- ---- sixty rows elsewhere: the rows and their boxes are a pool ------------------------------------------------------
do
  local many = {}
  for i = 1, 60 do
    many[i] = { quest = 12000 + i, name = "Far Errand " .. i, zone = "Far Zone " .. (i % 7), zoneKey = "z" .. (i % 7), xp = 100 * i,
      done = i % 4 == 0, handIn = (i % 4 == 0) and { who = "Far Keeper", place = "Far Camp " .. (i % 3) } or nil,
      progress = (i % 4 ~= 0) and { done = i % 3, of = 3 } or nil }
  end
  local before = HC.made
  local v = view({ quests = {}, elsewhere = many, cap = 60 }, 380, 600)
  eq(#itemsOf(v, "row"), 60, "pool: 60 rows are in the list")
  local wheel = scriptOf(v.body, "OnMouseWheel")
  local maxRows, maxZones, steps, lastOff = 0, 0, 0, -1
  local missing = 0
  while v.off ~= lastOff and steps < 500 do
    lastOff = v.off
    for _, it in ipairs(itemsOf(v, "row")) do
      local w = widgetOf(v, it.key)
      if w and not w.trackB:IsVisible() then missing = missing + 1 end
    end
    wheel(v.body, -1)
    steps = steps + 1
    maxRows, maxZones = math.max(maxRows, #v.pools.row), math.max(maxZones, #v.pools.zone)
  end
  local bound = math.ceil(v:viewH() / HC.SIZE.rowH) + 2
  ok(steps > 5 and maxRows <= bound, "pool: at most " .. bound .. " row frames (" .. maxRows .. ") for 60 rows, scrolled through")
  eq(missing, 0, "pool: every row in view had its track box")
  local seen, n = {}, 0
  for _, w in ipairs(v.pools.row) do if w.trackB and not seen[w.trackB] then seen[w.trackB] = true n = n + 1 end end
  eq(n, #v.pools.row, "pool: one track box a row frame (the boxes are pooled with the rows)")
  ok(maxZones <= 8, "pool: the zone headings are a pool too (" .. maxZones .. ")")
  local afterScroll = HC.made - before
  for _ = 1, steps do wheel(v.body, 1) end
  eq(HC.made - before, afterScroll, "pool: scrolling back makes no new frame (" .. afterScroll .. " made)")
end

-- ---- the chips agree with the headings ------------------------------------------------------------------------------
do
  local v = logView()
  eq(chipsText(v), "All 21|Done 5|To do 16", "chips: Done counts every quest ready to hand in, To do every quest still to do: All = Done + To do")
  scriptOf(v.chips[2].b, "OnClick")(v.chips[2].b, "LeftButton")
  eq(headKeys(v), "elseReady", "chips: under Done the ready quests, here and elsewhere (none is ready here)")
  eq(#itemsOf(v, "row"), 5, "chips: Done 5 shows five")
  scriptOf(v.chips[3].b, "OnClick")(v.chips[3].b, "LeftButton")
  eq(headKeys(v), "todo,else", "chips: under To do the quests still to do, here and elsewhere")
  eq(#itemsOf(v, "card") + #itemsOf(v, "row"), 16, "chips: To do 16 shows sixteen")
  -- the made-up source counting this zone only (HubCardsData.CHIP_SCOPE = "here", the mock-up's picture)
  local h = logView({ scope = "here" })
  eq(chipsText(h), "All 21|Done 0|To do 1", "chips: counted here only, Done and To do are this zone's cards")
  scriptOf(h.chips[2].b, "OnClick")(h.chips[2].b, "LeftButton")
  local notes = {}
  for _, it in ipairs(itemsOf(h, "note")) do notes[#notes + 1] = it.text end
  ok(#itemsOf(h, "row") == 0 and table.concat(notes, " | "):find("Nothing here is ready to hand in.", 1, true) ~= nil, "chips: and Done then shows this zone's only (" .. table.concat(notes, " | ") .. ")")
end

-- ---- every text 50% wider (the owner's wider face): no text of a condensed line over another or outside its line --
do
  local saved = {}
  for k, x in pairs(PC.TEXT.em) do saved[k] = x PC.TEXT.em[k] = x * 1.5 end
  for _, width in ipairs({ 380, 360, 900 }) do
    local v, data, env = logView({ tracked = LOG.tracked }, width, 600, width > 400 and 380 or 899)
    for pass = 1, 2 do
      local fails, seen = {}, 0
      for step = 0, 8 do
        v:ScrollTo(step * 250)
        for _, it in ipairs(v.items) do
          local wdg = (it.kind == "row" or (it.kind == "card" and it.plan.folded)) and widgetOf(v, it.key) or nil
          if wdg then
            seen = seen + 1
            local ln = it.kind == "row" and wdg or wdg.line
            local f = rectOf(ln.f)
            local parts = {}
            local function add(fs, nm) if fs:IsVisible() and (fs:GetText() or "") ~= "" then local r = drawn(fs) r[5] = nm parts[#parts + 1] = r end end
            add(ln.name, "name") add(ln.info, "words") add(ln.doneFs, "DONE")
            if ln.trackB:IsVisible() then local r = rectOf(ln.trackB) parts[#parts + 1] = { r[1], r[2], r[3], r[4], "box" } end
            do local r = rectOf(ln.mark.frame) parts[#parts + 1] = { r[1], r[2], r[3], r[4], "mark" } end
            for _, t in ipairs(parts) do
              if t[1] < f[1] - 0.6 or t[3] > f[3] + 0.6 or t[2] < f[2] - 0.6 or t[4] > f[4] + 0.6 then fails[#fails + 1] = it.key .. " " .. t[5] .. " outside" end
            end
            for i = 1, #parts do for j = i + 1, #parts do
              local a, b = parts[i], parts[j]
              if a[1] < b[3] - 0.6 and b[1] < a[3] - 0.6 and a[2] < b[4] - 0.6 and b[2] < a[4] - 0.6 then fails[#fails + 1] = it.key .. " " .. a[5] .. "/" .. b[5] end
            end end
          end
        end
      end
      ok(seen > 20 and #fails == 0, "wide face, " .. width .. " wide" .. (pass == 2 and ", every card folded" or "") .. ": no part of a condensed line over another or outside it ("
        .. seen .. " lines; " .. table.concat(fails, "; ") .. ")")
      data.foldAll(true)
      v:Paint(env)
    end
  end
  for k, x in pairs(saved) do PC.TEXT.em[k] = x end
end

eq(#caughtLog, 0, "A: nothing raised in part A (" .. table.concat(caughtLog, "; ") .. ")")

---------------------------------------------------------------------------------------------------------------
-- Part B: the real model (HubCardsData.lua) drawn by HubCards.lua
---------------------------------------------------------------------------------------------------------------
do
  PC.install(client.defaultState(), SCREEN)
  local F = dofile(here .. "fixtures_logic.lua")
  local NSB = F.load(dir, { "Rules", "Xp", "Labels", "Chains", "Model", "Where", "View", "State", "Panel", "HubCardsData", "Skin", "HubCards" })
  local errs = {}
  NSB.caught = function(where, e) errs[#errs + 1] = tostring(where) .. ": " .. tostring(e) end
  F.extend(NSB.DB, {
    [6001] = { name = "Clear the Ridge", level = 18, reward = { money = 7500 } },
    [6003] = { name = "Five Errands", level = 20, reward = { money = 120 },
               objectives = { { kind = "npc", id = 8, n = 6 }, { kind = "item", id = 4, n = 15 }, { kind = "object", id = 1, n = 1 } } },
    [6004] = { name = "Nothing To Do", level = 17 },
    [6011] = { name = "Peak Delivery", level = 21, home = "m1426", starts = { npc = { 4 }, object = {}, item = {} }, ends = { npc = { 4 }, object = {} } },
  })
  NSB.Chains.reset(); NSB.Model.clearCache(); NSB.Model.resetHubs(); NSB.View.reset()
  NSB.Game = { track = function() return true end }        -- the track action is there (Panel.canTrack asks)
  NSB.QuestSheet = { quest = function(id, e) return NSB.DB.quest(id, e and e.side) end }
  local GAME = { [6003] = {
    { text = "Boar slain: 6/6", type = "monster", need = 6, have = 6, finished = true },
    { text = "Boar Tusk: 14/15", type = "item", need = 15, have = 14, finished = false },
    { text = "Notice Board: 0/1", type = "object", need = 1, have = 0, finished = false } } }
  local env = F.env({ log = { [6001] = "complete", [6003] = "active", [6004] = "active", [6011] = "active" },
    objectives = function(id) return GAME[id] or {} end, logCap = 40, tracked = { [6003] = true } })
  local st = NSB.State.new({})
  st.zone = "m1411"
  NSB.HubCardsData.reset()
  local m = NSB.HubCardsData.model(st, env)
  ok(type(m) == "table" and #m.groups > 0, "B: the real model has groups (" .. (type(m) == "table" and #m.groups or 0) .. ")")
  local opened = {}
  local host = { state = setmetatable({ openQuest = function(self, id) opened[#opened + 1] = id end }, { __index = st }),
    env = function() return env end }
  local holder = CreateFrame("Frame", nil, UIParent)
  holder:SetSize(410, 686)
  holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 869, -113)
  local v = NSB.HubCards.create(holder, host)          -- no opts.data: NS.HubCardsData itself
  v:Layout(410, 686)
  v:Paint(env)
  eq(#errs, 0, "B: the real model draws with nothing raised (" .. table.concat(errs, "; ") .. ")")
  local cards = 0
  for _, g in ipairs(m.groups) do cards = cards + #(g.cards or {}) end
  eq(#itemsOf(v, "card"), cards, "B: one card a card of the model (" .. cards .. ")")
  eq(v.countFs:GetText(), m.count, "B: the count line is the model's own")
  local five = cardItem(v, 6003)
  ok(five ~= nil and #five.plan.objs == #five.card.objectives and #five.plan.objs > 0, "B: every objective of the model is planned")
  local w = cardW(v, 6003)
  if w then
    local counts = {}
    for _, o in ipairs(w.objs) do if o.f:IsVisible() and o.count:IsVisible() then counts[#counts + 1] = o.count:GetText() end end
    ok(table.concat(counts, ","):find("14", 1, true) ~= nil, "B: the game's count is drawn (" .. table.concat(counts, ",") .. ")")
    ok(w.trackOn:IsVisible(), "B: the model's tracked = true fills the box")
    eq(w.mark.mark, "take", "B: the real model's to-do card shows the \"!\" (its mark \"progress\" drawn as take)")
    eq(w.item.key, "card:6003", "B: the card's widget is keyed by the model's own key")
    scriptOf(w.nameB, "OnClick")(w.nameB, "LeftButton")
    eq(opened[1], 6003, "B: the name opens that quest")
  end
  local fb = w and w.foldB
  if fb then
    scriptOf(fb, "OnClick")(fb, "LeftButton")
    ok(cardItem(v, 6003).plan.folded, "B: the fold arrow folds the card through HubCardsData.fold")
  end
  scriptOf(v.chips[2].b, "OnClick")(v.chips[2].b, "LeftButton")
  eq(v.model.chip, "done", "B: the chip Done goes through HubCardsData.setChip")
  for _, it in ipairs(itemsOf(v, "card")) do ok(it.card.done, "B: under Done only ready cards: " .. tostring(it.card.name)) end
  NSB.HubCardsData.reset()
  eq(#errs, 0, "B: nothing raised in part B (" .. table.concat(errs, "; ") .. ")")
end

-- ---- 2026-12-14: a name too long for its line beside the words: the shortest of three ways (V:planLine) ----------
do
  local function lineH(n) return math.floor(math.max(HC.SIZE.rowH, n + 2 * HC.SIZE.rowPad) + 0.5) end
  local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  local v = logView({}, 380, 600)
  local m = v.m
  local one = m.height("row", "X", 1000)
  local w = v.colW
  -- (1) a short name: one line, all its words beside it
  local short = { quest = 9701, name = "Fields of Grief", mark = "progress", zone = "Tirisfal Glades", zoneKey = "m1420", xp = 360, money = 100, progress = { done = 7, of = 10 } }
  local p1 = v:planLine(short, w, false)
  ok(not p1.short and not p1.under and p1.h == HC.SIZE.rowH, "ways: a short name is one line, " .. HC.SIZE.rowH .. " high, all its words beside it")
  eq(plain(p1.info), "7/10 \194\183 360 xp \194\183 1s", "ways: the words: how far, then what it gives")
  -- (2) a name that fits once the reward leaves the line: one line, the reward in the tooltip
  local mid = { quest = 9702, name = "Wanted: Maggot Eye (from Deathguard Burgess)", mark = "progress", zone = "Tirisfal Glades", zoneKey = "m1420", xp = 625, money = 500, progress = { done = 0, of = 1 } }
  local full = HC.lineInfo(mid)
  local room = w - (HC.SIZE.edge + HC.SIZE.cardPadX + HC.SIZE.indent + HC.SIZE.rowMark + HC.SIZE.lineMarkGap) - (HC.SIZE.lineRight + HC.SIZE.trackBox + HC.SIZE.infoGap)
  ok(m.width("row", mid.name) > room - m.width("rowInfo", full) - 8 and m.width("row", mid.name) <= room - m.width("rowInfo", HC.lineInfo(mid, true)) - 8,
    "ways (the case): this name does not fit beside all its words and fits beside the short ones")
  local p2 = v:planLine(mid, w, false)
  ok(p2.short == true and not p2.under, "ways: the reward leaves the line (plan.short)")
  eq(plain(p2.info), "0/1", "ways: the progress figure stays")
  eq(p2.h, HC.SIZE.rowH, "ways: and the quest stays one line")
  ok(math.abs(p2.nameH - one) < 0.6, "ways: the name on one line")
  local tip = {}
  for _, r in ipairs(HC.lineTip(mid)) do tip[#tip + 1] = plain(r.text) end
  ok(table.concat(tip, "|"):find("625 xp", 1, true) ~= nil, "ways: the reward is in the name's tooltip (" .. table.concat(tip, "|") .. ")")
  -- (3) every text 50% wider, a name of two lines on the whole width that would be three beside its words: the
  -- words go under, on a line of their own, whole
  local saved = {}
  for k, x in pairs(PC.TEXT.em) do saved[k] = x PC.TEXT.em[k] = x * 1.5 end
  local vw = logView({}, 380, 600)
  local mw = vw.m
  local long = { quest = 9703, name = "The Rescue of the Captured Deathstalkers of Durnholde Keep", mark = "progress", zone = "Hillsbrad Foothills", zoneKey = "m1424", showZone = true, xp = 2450, money = 2000 }
  local p3 = vw:planLine(long, vw.colW, false)
  local way = p3.under and "under" or (p3.short and "short" or "beside")
  local besideH = mw.height("row", long.name, math.max(40, vw.colW - p3.nameX - p3.right - mw.width("rowInfo", HC.lineInfo(long)) - 8))
  ok(p3.nameH + (p3.under and mw.height("rowInfo", p3.info, 4000) or 0) <= besideH + 0.5,
    "ways, wide face: the way taken (" .. way .. ") is no taller than the name wrapped beside all its words")
  ok(p3.under or p3.short, "ways, wide face: the long name does not stay wrapped beside all its words (" .. way .. ")")
  -- drawn: no text over another, whatever the way
  for _, e in ipairs({ long, mid }) do
    local fake = { quests = {}, elsewhere = { e }, tracked = {}, cap = 25 }
    local vv = view(fake, 380, 600, 899)
    local it = rowItem(vv, e.quest)
    local wdg = it and widgetOf(vv, it.key)
    -- (M1-095) a row elsewhere is a one-line row now: its name, place and rest side by side, none over another
    if ok(wdg ~= nil and it.plan.cut == true, "ways, wide face: the row of quest " .. e.quest .. " is drawn, one line") then
      local f = rectOf(wdg.f)
      local parts = { drawn(wdg.name) }
      if wdg.place:IsVisible() then parts[#parts + 1] = drawn(wdg.place) end
      if wdg.rest:IsVisible() then parts[#parts + 1] = drawn(wdg.rest) end
      local apart = true
      for a = 1, #parts do for b = a + 1, #parts do
        local x, y = parts[a], parts[b]
        if x[1] < y[3] - 0.6 and y[1] < x[3] - 0.6 then apart = false end
      end end
      ok(apart, "ways, wide face: quest " .. e.quest .. ": the name, the place and the words do not cross")
      local inside = true
      for _, x in ipairs(parts) do if x[4] > f[4] + 0.6 or x[1] < f[1] - 0.6 or x[3] > f[3] + 0.6 then inside = false end end
      ok(inside and it.h == HC.SIZE.rowH, "ways, wide face: quest " .. e.quest .. ": all inside the line, one line high")
    end
  end
  for k, x in pairs(saved) do PC.TEXT.em[k] = x end
  -- (4) a name of one line on the whole width that would be three lines in the room its words leave: the words go
  -- under it, whole, and the line is two lines high instead of three
  do
    local vu = logView({}, 380, 600)
    local mu = vu.m
    local probe = vu:planLine({ quest = 9705, name = "X", mark = "progress", zoneKey = "m1" }, vu.colW, false)
    local fullW = vu.colW - probe.nameX - probe.right
    local zone, name = "Zone", "Name"
    local function wordsOf(z) return HC.lineInfo({ quest = 9705, name = "X", zone = z, zoneKey = "m1", showZone = true }) end
    while mu.width("rowInfo", wordsOf(zone .. " of Far")) <= 0.66 * fullW do zone = zone .. " of Far" end
    while mu.width("row", name .. " and On") <= 0.92 * fullW do name = name .. " and On" end
    local e5 = { quest = 9705, name = name, mark = "progress", zone = zone, zoneKey = "m1", showZone = true }
    local iw = mu.width("rowInfo", HC.lineInfo(e5))
    local line1 = mu.height("row", "X", 1000)
    local besideH = mu.height("row", name, math.max(40, fullW - iw - 8))
    ok(mu.height("row", name, fullW) < line1 + 0.5 and besideH > 2.5 * line1 and iw <= fullW and HC.lineInfo(e5, true) == HC.lineInfo(e5),
      "ways (the case): one line on the whole width, three or more beside its words, no reward to drop")
    local p5 = vu:planLine(e5, vu.colW, false)
    ok(p5.under == true and not p5.short, "ways: the words go under the name (plan.under)")
    ok(math.abs(p5.nameW - fullW) < 0.6 and math.abs(p5.nameH - line1) < 0.6, "ways: the name has the line's whole width, on one line")
    eq(p5.h, lineH(line1 + mu.height("rowInfo", HC.lineInfo(e5), 4000)), "ways: the line is the name's line and the words' line high")
    ok(p5.h < lineH(besideH), "ways: shorter than the name wrapped beside its words (" .. p5.h .. " against " .. lineH(besideH) .. ")")
    -- (M1-095) drawn as a goal: the rows elsewhere are one-line rows now; the three ways stay for goals and folded cards
    local vv = view({ quests = {}, elsewhere = {}, goals = { e5 }, tracked = {}, cap = 25 }, 380, 600, 899)
    local it = rowItem(vv, 9705)
    local wdg = it and widgetOf(vv, it.key)
    if ok(wdg ~= nil and it.plan.under == true, "ways: that row is drawn, its words under") then
      local n, i, f, mk = drawn(wdg.name), drawn(wdg.info), rectOf(wdg.f), rectOf(wdg.mark.frame)
      ok(i[2] >= n[4] - 0.6, "ways: the words start under the name's last line")
      ok(i[4] <= f[4] + 0.6 and i[1] >= mk[1] - 0.6 and i[3] <= f[3] + 0.6, "ways: the words inside the line")
    end
  end
  -- (5) words wider than the whole line are never put under the name (they would run out of the line at the left)
  local narrow = logView({}, 380, 600)
  local e4 = { quest = 9704, name = "A Name", mark = "progress", zone = string.rep("A Very Long Zone Name ", 4), zoneKey = "m1", showZone = true }
  ok(narrow.m.width("rowInfo", HC.lineInfo(e4)) > narrow.colW, "ways (the case): these words are wider than the whole column")
  local p4 = narrow:planLine(e4, narrow.colW, false)
  ok(not p4.under, "ways: words wider than the line never go under the name")
end

-- ---- 2026-12-15 (M1-089, M1-095): reputation; the rows elsewhere one line each ------------------------------------
do
  local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  -- the words
  local e = { xpText = "3,300 xp", xp = 3300, money = 2500, repText = "250 Undercity +2", reps = { "250 Undercity", "75 Darkspear Trolls", "50 Orgrimmar" }, reputation = true }
  eq(plain(HC.rewardText(e)), "3,300 xp \194\183 25s \194\183 250 Undercity +2", "rep: a card's reward line: experience, money, then reputation")
  eq(plain(HC.rewardText({ repText = "~75 Booty Bay", reputation = true })), "~75 Booty Bay", "rep: no experience: the reputation itself, with its ~, not the word \"reputation\"")
  eq(plain(HC.rewardText({ reputation = true })), "reputation", "rep: a model with no repText still says \"reputation\"")
  eq(HC.repShort(e), "250 rep +2", "rep: the short form keeps the amount and the count")
  eq(HC.repShort({ repText = "~75 Booty Bay" }), "~75 rep", "rep: and the ~")
  local tip = {}
  for _, r in ipairs(HC.cardTip(e)) do tip[#tip + 1] = plain(r.text) end
  ok(table.concat(tip, "|"):find("250 Undercity reputation|75 Darkspear Trolls reputation|50 Orgrimmar reputation", 1, true) ~= nil,
    "rep: an open card's name tooltip lists every faction (" .. table.concat(tip, "|") .. ")")
  local row = { name = "Trouble in the Deeps", done = true, zone = "Ashenvale", zoneKey = "m1440", xpText = "220 xp", xp = 220, repText = "250 Undercity", reps = { "250 Undercity" },
    handIn = { who = "Je'neu Sancrea", place = "Zoram'gar Outpost", zone = "Ashenvale", where = "Ashenvale, Zoram'gar Outpost" } }
  local place, rest = HC.lineParts(row)
  ok(plain(place) == "Ashenvale, Zoram'gar Outpost" and plain(rest) == "220 xp \194\183 250 Undercity", "rows: a ready row's parts: the zone and the place; experience and reputation")
  tip = {}
  for _, r in ipairs(HC.lineTip(row)) do tip[#tip + 1] = plain(r.text) end
  local tt = table.concat(tip, "|")
  ok(tip[1] == "Trouble in the Deeps" and tt:find("Hand in to Je'neu Sancrea, Ashenvale, Zoram'gar Outpost", 1, true) and tt:find("250 Undercity reputation", 1, true)
    and not tt:find("|Ashenvale|", 1, true), "rows: its tooltip: the whole name, who and where, the reputation; the zone not twice (" .. tt .. ")")

  -- drawn: the scene's rows at 380 and 460, with the plain and the wide face
  local R = Scenes.HUB_CARDS_REP
  local Z = HC.SIZE
  for _, wider in ipairs({ 1, 1.5 }) do
    local saved = {}
    for k, x in pairs(PC.TEXT.em) do saved[k] = x PC.TEXT.em[k] = x * wider end
    for _, wd in ipairs({ 380, 460 }) do
      local tag = wd .. (wider > 1 and " wide face" or "")
      local v = view({ quests = R.here, elsewhere = R.elsewhere, tracked = R.tracked, cap = 25 }, wd, 600, 1279 - wd)
      local bad, seen = {}, 0
      for _, it in ipairs(itemsOf(v, "row")) do
        local w = widgetOf(v, it.key)
        if w then
          seen = seen + 1
          local p, f = it.plan, rectOf(w.f)
          local q = tostring(it.row.quest)
          if not p.cut or it.h ~= Z.rowH then bad[#bad + 1] = q .. " not one line" end
          local parts = { { drawn(w.name), "name" } }
          if w.tail:IsVisible() then parts[#parts + 1] = { drawn(w.tail), "tag" } end
          if w.place:IsVisible() then parts[#parts + 1] = { drawn(w.place), "place" } end
          if w.rest:IsVisible() then parts[#parts + 1] = { drawn(w.rest), "rest" } end
          if w.doneBg:IsVisible() then parts[#parts + 1] = { rectOf(w.doneBg), "DONE" } end
          if w.trackB:IsVisible() then parts[#parts + 1] = { rectOf(w.trackB), "box" } end
          for a = 1, #parts do
            local x = parts[a][1]
            if x[1] < f[1] - 0.6 or x[3] > f[3] + 0.6 or x[4] > f[4] + 0.6 then bad[#bad + 1] = q .. " " .. parts[a][2] .. " outside" end
            for b = a + 1, #parts do
              local y = parts[b][1]
              if x[1] < y[3] - 0.6 and y[1] < x[3] - 0.6 then bad[#bad + 1] = q .. " " .. parts[a][2] .. "/" .. parts[b][2] end
            end
          end
          -- the mark out at the left margin; the box at the right one, DONE before it
          if math.abs(rectOf(w.mark.frame)[1] - (f[1] + Z.edge + Z.cutMarkX)) > 0.6 then bad[#bad + 1] = q .. " mark not at the margin" end
          if w.trackB:IsVisible() and math.abs(rectOf(w.trackB)[3] - (f[3] - Z.lineRight)) > 0.6 then bad[#bad + 1] = q .. " box moved" end
          if w.doneBg:IsVisible() and math.abs(rectOf(w.doneBg)[3] - (rectOf(w.trackB)[1] - Z.infoGap)) > 1.6 then bad[#bad + 1] = q .. " DONE moved" end
          -- the name keeps its share (or its whole width when shorter); the text is one line, never wrapped
          -- (review M4) pinned in pixels, not read back from the constant: at 380 a name keeps 70 px at least, at 460 90
          local share = math.min(wd == 380 and 70 or 90, p.nameNat - 1)
          if rectOf(w.name)[3] - rectOf(w.name)[1] + (p.tag and (p.tagW + Z.tailGap) or 0) < share then bad[#bad + 1] = q .. " name under its share" end
          if P(w.name).wrap ~= false or P(w.place).wrap ~= false or P(w.rest).wrap ~= false then bad[#bad + 1] = q .. " wraps" end
          -- what the plan keeps whole is whole in its box (the game cuts only what the plan says it cuts)
          local function whole(fs) local r = rectOf(fs) return fs:GetStringWidth() <= r[3] - r[1] + 0.6 end
          if w.rest:IsVisible() and not p.infoCut and not whole(w.rest) then bad[#bad + 1] = q .. " rest cut" end
          if w.place:IsVisible() and not p.placeCut and not whole(w.place) then bad[#bad + 1] = q .. " place cut" end
          if w.tail:IsVisible() and not whole(w.tail) then bad[#bad + 1] = q .. " tag cut" end
          -- a ready row always shows where it is handed in
          if it.row.done and not w.place:IsVisible() then bad[#bad + 1] = q .. " no place" end
          -- (review M3, L1) the name takes the free room: anchored, no width of ours, its right edge 8 px before the
          -- first text at its right (the tag's, when a cut same-named quest's); and the plan reads the same edge
          local nxt = (w.place:IsVisible() and w.place) or (w.rest:IsVisible() and w.rest) or nil
          local nm = (p.tag and p.nameCut) and w.tail or w.name
          if nxt and (not p.tag or p.nameCut) and math.abs(rectOf(nm)[3] - (rectOf(nxt)[1] - 8)) > 0.6 then
            bad[#bad + 1] = q .. " name not up to the place (" .. string.format("%.1f/%.1f", rectOf(nm)[3], rectOf(nxt)[1]) .. ")"
          end
          if (P(w.name).w or 0) > 0 then bad[#bad + 1] = q .. " name given a width" end
          -- (review M5) a text drawn whole is given no width (the game sizes it to its text: no rounding can cut it)
          if w.rest:IsVisible() and not p.infoCut and (P(w.rest).w or 0) > 0 then bad[#bad + 1] = q .. " whole rest given a width" end
          if w.place:IsVisible() and not p.placeCut and (P(w.place).w or 0) > 0 then bad[#bad + 1] = q .. " whole place given a width" end
          local dn = rectOf(w.name)[3] - rectOf(w.name)[1]
          if not p.tag and math.abs(dn - p.nameW) > 1 then
            bad[#bad + 1] = q .. string.format(" plan %.1f, drawn %.1f", p.nameW, rectOf(w.name)[3] - rectOf(w.name)[1])
          end
          -- (review M1) a ready row's place, cut, still says its zone whole while anything it gives is beside it
          local hz = it.row.handIn and it.row.handIn.zone
          if p.placeCut and hz and w.rest:IsVisible() and w.place:IsVisible() then
            local zw = v.m.width("rowInfo", hz .. ",")
            if rectOf(w.place)[3] - rectOf(w.place)[1] < zw - 0.6 then bad[#bad + 1] = q .. " place cut inside its zone's name" end
          end
        end
      end
      ok(seen == #R.elsewhere and #bad == 0, "rows " .. tag .. ": " .. seen .. " rows elsewhere, each one line: mark at the left margin, the name (its share at least), the place, the words, DONE and the box at the right margin, none over another, all inside (" .. table.concat(bad, "; ") .. ")")
      -- a ready row with room: the zone and the place in it, the experience and the reputation (by name at 460)
      local tw = rowW(v, 9861)
      local pl, rs = tw and plain(tw.place:GetText()) or "", tw and plain(tw.rest:GetText()) or ""
      ok(pl == "Ashenvale, Zoram'gar Outpost", "rows " .. tag .. ": a ready row says the zone, then the place (" .. pl .. ")")
      -- (review M1) the order things leave a short line: the money, the faction's name, the experience; the place
      -- last. At 460 all of it; at 380 the place whole and "250 rep" (the experience gone before the place is cut)
      if wider == 1 then
        local want = wd == 460 and " \194\183 220 xp \194\183 250 Undercity" or " \194\183 250 rep"
        eq(rs, want, "rows " .. tag .. ": the place whole, then what it gives as the order keeps it")
      end
      -- a row with three factions: the biggest and "+2"; one with none: no reputation words
      local three = rowW(v, 9863)
      local rest3 = three and plain(three.rest:GetText()) or ""
      local tip3 = {}
      for _, r in ipairs(HC.lineTip(three and three.item.row or {})) do tip3[#tip3 + 1] = plain(r.text) end
      local inTip = table.concat(tip3, "|"):find("350 Orgrimmar reputation|100 Darkspear Trolls reputation|75 Thunder Bluff reputation", 1, true) ~= nil
      -- (M1-102 fix round) the place outlasts what it gives: a row short of room may give up the reputation entirely
      ok(three and inTip and (rest3:find("+2", 1, true) or three.item.plan.dropped == "gives"),
        "rows " .. tag .. ": three factions: \"+2\" on the line (or, at 380 with the wide face, the line too short: what it gives in the tooltip only), all three in the tooltip (" .. rest3 .. ")")
      -- (review L2) a loss is never hidden behind "+N": the line names it, or keeps its amount ("150, -25 rep")
      local lw = rowW(v, 9871)
      local lr = lw and plain(lw.rest:GetText()) or ""
      ok(lr:find("-25 Bloodsail Buccaneers", 1, true) or lr:find("150, -25 rep", 1, true), "rows " .. tag .. ": a loss shows on the line (" .. lr .. ")")
      local none = rowW(v, 9864)
      ok(none and not plain(none.rest:GetText()):find("rep", 1, true) and not plain(none.rest:GetText()):find("Undercity", 1, true), "rows " .. tag .. ": no reputation, no reputation words")
      -- the open card: the reward line ends before the track box
      local cw = cardW(v, 9851)
      ok(cw and math.abs(rectOf(cw.reward)[3] - (rectOf(cw.trackB)[1] - Z.infoGap)) < 0.6 and P(cw.reward).wrap == false, "rep " .. tag .. ": the card's reward line ends before its track box (the game cuts what is longer)")
    end
    for k, x in pairs(saved) do PC.TEXT.em[k] = x end
  end
  -- (review M3) the order a short line gives things up, the column narrowed step by step: first everything, then no
  -- money ("Undercity" whole), then "250 rep" beside the experience, then "250 rep" alone, then the place cut; never
  -- back. Read from the words drawn, not from the plan's list of ways.
  for _, wider in ipairs({ 1, 1.5 }) do
    local saved = {}
    for k, x in pairs(PC.TEXT.em) do saved[k] = x PC.TEXT.em[k] = x * wider end
    local seq, last, back = {}, 0, {}
    for wd = 740, 300, -4 do                       -- (from 760 the card list splits in two columns)
      local v = view({ quests = R.here, elsewhere = R.elsewhere, tracked = R.tracked, cap = 25 }, wd, 600, 1279 - wd)
      local it = rowItem(v, 9873)
      local rs, p = plain(it.plan.rest or ""), it.plan
      local hasMoney, hasXp = rs:find("%d+s") ~= nil or rs:find("%d+g") ~= nil, rs:find(" xp", 1, true) ~= nil
      local byName, short = rs:find("250 Undercity", 1, true) ~= nil, rs:find("250 rep", 1, true) ~= nil
      local rank = (hasMoney and byName and hasXp and not p.placeCut and p.place) and 1
        or (not hasMoney and byName and hasXp and not p.placeCut and p.place) and 2
        or (short and hasXp and not p.placeCut and p.place) and 3
        or (short and not hasXp and not p.placeCut and p.place) and 4
        or (short and not hasXp and p.placeCut) and 5
        or 6
      if rank < last then back[#back + 1] = wd .. ": " .. rank .. " after " .. last end
      if rank ~= last then seq[#seq + 1] = rank .. "@" .. wd end
      last = math.max(last, rank)
    end
    local s = table.concat(seq, " ")
    ok(#back == 0 and s:find("^1@") and s:find(" 2@") and s:find(" 3@") and s:find(" 4@"),
      "rows: the order a short line gives up its words" .. (wider > 1 and " (wide face)" or "") .. ": money, the faction's name, the experience, then the place (" .. s .. (#back > 0 and ("; back: " .. table.concat(back, ", ")) or "") .. ")")
    for k, x in pairs(saved) do PC.TEXT.em[k] = x end
  end
  -- (review L6) the open card's reward line gives way as a row does: whole at 380; in a narrow card the money first,
  -- then "250 rep +2", then the experience; never empty
  do
    local v = view({ quests = R.here, elsewhere = R.elsewhere, tracked = R.tracked, cap = 25 }, 380, 600, 899)
    local card = cardItem(v, 9851).card
    local got = {}
    for _, cw in ipairs({ 380, 195, 170, 140, 100 }) do got[#got + 1] = plain(v:planCard(card, cw).reward) end
    eq(table.concat(got, " | "), "3,300 xp \194\183 25s \194\183 250 Undercity +2 | 3,300 xp \194\183 250 Undercity +2 | 3,300 xp \194\183 250 rep +2 | 250 rep +2 | 250 rep +2",
      "rep: the card's reward line at 380, 195, 170, 140 and 100 wide")
  end
  -- the box of a one-line row still tracks through the one allowed path
  local v = view({ quests = R.here, elsewhere = R.elsewhere, tracked = R.tracked, cap = 25 }, 380, 600, 899)
  local calls = {}
  local real = NS.Panel.rowClick
  NS.Panel.rowClick = function(st, r, en, shift) calls[#calls + 1] = { r.id, shift } return true end
  local rw = rowW(v, 9861)
  scriptOf(rw.trackB, "OnClick")(rw.trackB, "LeftButton")
  NS.Panel.rowClick = real
  ok(#calls == 1 and calls[1][1] == 9861 and calls[1][2] == true, "rows: a one-line row's box goes through NS.Panel.rowClick for its quest")
end

---------------------------------------------------------------------------------------------------------------
-- 2026-12-15 (M1-102): levels after a card's title and a row's name; the kind symbols. The scene hub-cards-kinds
-- (Scenes.HUB_CARDS_KINDS): three cards (plain, PvP, elite), rows elsewhere with a dungeon, a raid, a PvP, an elite
-- and plain quests.
---------------------------------------------------------------------------------------------------------------
do
  local K = Scenes.HUB_CARDS_KINDS
  local Z = HC.SIZE
  local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  local function kview(wd) return view({ quests = K.here, elsewhere = K.elsewhere, tracked = K.tracked, cap = 25, levels = true }, wd, 700, 1279 - wd) end
  local function anchoredTo(fs, rel, point, relPoint)
    for _, pt in ipairs(P(fs).points or {}) do if pt.rel == rel and pt.point == point and pt.relPoint == relPoint then return pt end end
    return nil
  end
  -- the real data: the owner's example is PvP, and only PvP (its questFlags 72 carry Labels' raid bit)
  local S = NS.HubShelfData
  for _, id in ipairs({ 8120, 8105 }) do
    local side = id == 8120 and "H" or "A"
    local q = NS.DB.quest(id, side)
    local ks = q and S.kindsOf(id, q, { side = side }) or nil
    ok(q and q.name == "The Battle for Arathi Basin!" and ks and #ks == 1 and ks[1].key == "pvp",
      "kinds: \"The Battle for Arathi Basin!\" (" .. id .. ") is a PvP quest and nothing else (" .. tostring(ks and ks[1] and ks[1].key) .. ")")
  end
  -- the shelf's quest tabs: the same reading on its row (the symbol before the name: WikiList's `lead`), and its tooltip
  do
    local row = { id = 8120, kind = "quest", level = 55, minLevel = 50 }
    S.dungeonFields(row, { side = "H" }, NS.DB.quest(8120, "H"))
    ok(row.kindKey == "kind:pvp" and row.kinds and row.kinds[1].tip == "PvP quest", "kinds: the shelf's row of the owner's example carries the PvP symbol (" .. tostring(row.kindKey) .. ")")
    local lines = {}
    for _, l in ipairs(NS.HubShelf.tipOf(row) or {}) do lines[#lines + 1] = l.text end
    ok(table.concat(lines, "|"):find("Level 55, lowest level 50|PvP quest|", 1, true), "kinds: and its tooltip says so (" .. table.concat(lines, "|") .. ")")
    local cols = S.columns("take")
    local nameCol
    for _, c in ipairs(cols or {}) do if c.key == "name" then nameCol = c end end
    ok(nameCol and nameCol.lead and nameCol.lead(row) == "kind:pvp", "kinds: the shelf's name column leads with it")
  end
  for _, wider in ipairs({ 1, 1.5 }) do
    local saved = {}
    for kk, x in pairs(PC.TEXT.em) do saved[kk] = x PC.TEXT.em[kk] = x * wider end
    for _, wd in ipairs({ 380, 460 }) do
      local tag = wd .. (wider > 1 and " wide face" or "")
      local v = kview(wd)
      local bad = {}
      -- cards: the levels right after the title, against its right edge, whole, inside the card; the title one line
      for _, id in ipairs({ 9951, 9952, 9953, 9954 }) do
        local w = cardW(v, id)
        local p = w and w.item.plan
        if not (w and p and p.lv and w.lv:IsVisible()) then bad[#bad + 1] = id .. " no levels"
        else
          -- (fix round, M1) the title is never cut: one line as wide as its text, or wrapped in the room the level
          -- leaves; " · min N" goes before the title wraps; the level at the title's (first line's) right edge
          local full = plain(HC.levelText(w.item.card))
          local nat, fw = v.m.width("name", tostring(w.item.card.name)), v.m.width("lv", HC.levelText(w.item.card))
          local fits = nat + 5 + fw <= p.titleW
          if fits ~= (plain(w.lv:GetText()) == full) then bad[#bad + 1] = id .. " min dropped wrongly (" .. plain(w.lv:GetText()) .. ")" end
          if P(w.name).wrap ~= false then
            if not anchoredTo(w.lv, w.name, "TOPLEFT", "TOPRIGHT") then bad[#bad + 1] = id .. " levels not at the first line's end" end
            local lr = rectOf(w.lv)
            local lvEnd, roomEnd = lr[1] + w.lv:GetStringWidth(), rectOf(w.name)[1] + p.titleW
            if math.abs(lvEnd - roomEnd) > 1.5 then
              bad[#bad + 1] = id .. string.format(" wrapped title narrower than its room (levels end %.1f, room ends %.1f)", lvEnd, roomEnd)
            end
            if nat + 5 + v.m.width("lv", plain(w.lv:GetText())) <= p.titleW then bad[#bad + 1] = id .. " wraps though it fits" end
          else
            if not anchoredTo(w.lv, w.name, "LEFT", "RIGHT") then bad[#bad + 1] = id .. " levels not on the title's edge" end
            if w.name:GetStringWidth() > rectOf(w.name)[3] - rectOf(w.name)[1] + 0.6 then bad[#bad + 1] = id .. " title cut" end
          end
          if (P(w.lv).w or 0) > 0 then bad[#bad + 1] = id .. " levels given a width" end
          local lr, f = rectOf(w.lv), rectOf(w.f)
          if lr[1] - rectOf(w.name)[3] < Z.lvGap - 0.6 then bad[#bad + 1] = id .. " levels touch the title" end
          if lr[3] > f[3] - Z.cardPadX + 0.6 then bad[#bad + 1] = id .. " levels outside the card" end
          if w.trackB:IsVisible() and lr[3] > rectOf(w.trackB)[1] + 0.6 and lr[2] < rectOf(w.trackB)[4] and rectOf(w.trackB)[2] < lr[4] then bad[#bad + 1] = id .. " levels over the box" end
          if (P(w.name).w or 0) > 0 and P(w.name).wrap == false then bad[#bad + 1] = id .. " one-line title given a width" end
        end
      end
      local c1 = cardW(v, 9951)
      eq(c1 and plain(c1.lv:GetText()), "33 \194\183 min 28", "levels " .. tag .. ": the card's words")
      -- the level in the quest's difficulty colour: the yellow card's and the red card's differ, each the game's own
      local function lead(fs) return fs and (fs:GetText() or ""):match("^|c(%x%x%x%x%x%x%x%x)") end
      local function hexOf(c) return string.format("ff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) end
      local c3 = cardW(v, 9953)
      ok(lead(c1 and c1.lv) == hexOf(NS.Skin.colour("yellow")) and lead(c3 and c3.lv) == hexOf(NS.Skin.colour("red")),
        "levels " .. tag .. ": the level in the quest's difficulty colour (" .. tostring(lead(c1 and c1.lv)) .. ", " .. tostring(lead(c3 and c3.lv)) .. ")")
      -- rows: the level after the name (its own edge, or the name ends against it when cut); one line, nothing over
      for _, it in ipairs(itemsOf(v, "row")) do
        local w = widgetOf(v, it.key)
        local p = it.plan
        if w and p.lv then
          local q = tostring(it.row.quest)
          if not w.lv:IsVisible() then bad[#bad + 1] = q .. " level hidden" end
          if (P(w.lv).w or 0) > 0 then bad[#bad + 1] = q .. " level given a width" end
          local nm = (p.tag and w.tail:IsVisible()) and w.tail or w.name
          local gap = rectOf(w.lv)[1] - rectOf(nm)[3]
          if math.abs(gap - Z.lvGap) > 0.6 then bad[#bad + 1] = q .. string.format(" level %.1f from the name", gap) end
          if w.lv:GetStringWidth() > rectOf(w.lv)[3] - rectOf(w.lv)[1] + 0.6 then bad[#bad + 1] = q .. " level cut" end
          local nxt = (w.place:IsVisible() and w.place) or (w.rest:IsVisible() and w.rest) or nil
          if nxt and rectOf(w.lv)[3] > rectOf(nxt)[1] - 0.6 then bad[#bad + 1] = q .. " level over the words" end
          if it.h ~= Z.rowH then bad[#bad + 1] = q .. " not one line" end
        elseif w and w.lv:IsVisible() then bad[#bad + 1] = tostring(it.row.quest) .. " level drawn though dropped" end
      end
      -- the symbols: the first kind's, before the name; none on a plain quest
      local function kindOn(w) return w and w.kind and w.kind.frame:IsVisible() and w.kind.resolved and w.kind.resolved.key or nil end
      local got = {}
      for _, id in ipairs({ 9952, 9953, 9951 }) do got[#got + 1] = tostring(kindOn(cardW(v, id))) end
      for _, id in ipairs({ 9962, 9963, 9964, 9965, 9966 }) do got[#got + 1] = tostring(kindOn(rowW(v, id))) end
      eq(table.concat(got, " "), "kind:pvp kind:elite nil kind:dungeon kind:pvp nil kind:raid kind:elite", "kinds " .. tag .. ": the symbols on cards and rows")
      -- (fix round) the long title wraps at 380 (never cut); a row's level slot keeps room for "60" whatever its level
      if wd == 380 then
        local lw = cardW(v, 9954)
        ok(lw and ((wider > 1) == (P(lw.name).wrap ~= false and lw.item.plan.lvWrap == true)) and plain(lw.lv:GetText()) == "37", "levels " .. tag .. ": a long title loses \"min\" first (in the tooltip), then wraps (the wide face), its level at the first line's end ("
          .. tostring(lw and P(lw.name).wrap) .. ", " .. tostring(lw and lw.item.plan.lvWrap) .. ", " .. tostring(lw and plain(lw.lv:GetText())) .. ")")
      end
      local slotOk = true
      for _, it in ipairs(itemsOf(v, "row")) do
        local pp = it.plan
        if pp.lvSlot and pp.lvSlot < v.m.width("lv", "60") - 0.01 then slotOk = false end
      end
      local p9 = v:planCut(setmetatable({ lvText = "9", minText = "min 5", level = 9 }, { __index = rowItem(v, 9964).row }), 380)
      ok(slotOk and p9.lvSlot and p9.lvSlot >= v.m.width("lv", "60") - 0.01, "levels " .. tag .. ": a row's level slot holds \"60\" even for level 9")
      local kw = rowW(v, 9963)
      if kw and kindOn(kw) and rectOf(kw.kind.frame)[3] > rectOf(kw.name)[1] + 0.6 then bad[#bad + 1] = "9963 symbol over the name" end
      ok(#bad == 0, "levels " .. tag .. ": on every card and row, after the name, whole, one line, nothing over another (" .. table.concat(bad, "; ") .. ")")
    end
    for kk, x in pairs(saved) do PC.TEXT.em[kk] = x end
  end
  -- the tooltips: the level in words, the kind and who says so
  local v = kview(380)
  local tip = {}
  for _, r in ipairs(HC.lineTip(rowW(v, 9963).item.row)) do tip[#tip + 1] = plain(r.text) end
  local t = table.concat(tip, "|")
  ok(t:find("Level 29, lowest level 20|PvP quest|A player-versus-player quest", 1, true), "kinds: a row's tooltip says its levels, \"PvP quest\" and who says so (" .. t .. ")")
  tip = {}
  for _, r in ipairs(HC.cardTip(cardW(v, 9952).item.card)) do tip[#tip + 1] = plain(r.text) end
  ok(table.concat(tip, "|"):find("Level 35, lowest level 30|PvP quest", 1, true), "kinds: and an open card's")
  tip = {}
  for _, r in ipairs(HC.lineTip(rowW(v, 9965).item.row)) do tip[#tip + 1] = plain(r.text) end
  ok(table.concat(tip, "|"):find("Raid quest: Onyxia's Lair", 1, true), "kinds: a raid quest's tooltip names the raid")
  -- (fix round, M2) the tooltips of the cards and of the shelf say the word the rows draw for a quest that scales
  local tipC = {}
  for _, r in ipairs(HC.levelKindTip({ level = -1, minLevel = 10 }, {})) do tipC[#tipC + 1] = plain(r.text) end
  local tipS = {}
  for _, l in ipairs(NS.HubShelf.tipOf({ kind = "quest", level = -1, minLevel = 10 }) or {}) do tipS[#tipS + 1] = l.text end
  ok(tipC[1] == "Level: " .. S.SCALES .. ", lowest level 10" and tipS[1] == tipC[1], "levels: a quest that scales: one word, drawn and in both tooltips (" .. tostring(tipC[1]) .. " / " .. tostring(tipS[1]) .. ")")
  -- the order a short row gives up its words: the money, then the level, then the faction's name, the experience, the
  -- place (a ready row with all of them), the column narrowed step by step; never back
  for _, wider in ipairs({ 1, 1.5 }) do
    local saved = {}
    for kk, x in pairs(PC.TEXT.em) do saved[kk] = x PC.TEXT.em[kk] = x * wider end
    local seq, last, back = {}, 0, {}
    for wd = 740, 300, -4 do
      local vv = kview(wd)
      local it = rowItem(vv, 9961)
      local p = it.plan
      local rs = plain(p.rest or "")
      local money, xp, byName, short = rs:find("%d+s") ~= nil, rs:find(" xp", 1, true) ~= nil, rs:find("250 Undercity", 1, true) ~= nil, rs:find("250 rep", 1, true) ~= nil
      local lv = p.lv ~= nil
      local whole = p.place and not p.placeCut
      local rank = (money and lv and byName and xp and whole) and 1
        or (not money and lv and byName and xp and whole) and 2
        or (lv and short and xp and whole) and 3
        or (lv and short and not xp and whole) and 4
        or (lv and not short and not byName and not xp and not money and whole) and 5
        or (not lv and whole) and 6
        or 7
      if rank < last then back[#back + 1] = wd .. ": " .. rank .. " after " .. last end
      if rank > last then seq[#seq + 1] = rank .. "@" .. wd end
      last = math.max(last, rank)
    end
    local sq = table.concat(seq, " ")
    ok(#back == 0 and sq:find("^1@") and sq:find(" 2@") and sq:find(" 3@") and sq:find(" 4@") and sq:find(" 5@") and sq:find(" 6@"),
      "levels: a short row gives up the money, the faction's name, the experience, the reputation, then its level; the place last" .. (wider > 1 and " (wide face)" or "") .. " (" .. sq .. (#back > 0 and ("; back: " .. table.concat(back, ", ")) or "") .. ")")
    for kk, x in pairs(saved) do PC.TEXT.em[kk] = x end
  end
end

io.stdout:write(("hubcards_mock: %d checks, %d failed\n"):format(pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
