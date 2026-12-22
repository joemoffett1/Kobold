-- Kobold's Candle: the hub's shelf under the map: a strip of tabs with counts on the tabs or their chips, and one
-- list below (slice S04 of the one-window plan, ticket M1-063, 2026-12-13; notes/hub-shelf.md). DRAWING: the game
-- only through type() checks and pcall, as the kit (Skin.lua) does. The contract is notes/hub.md: this file fills
-- the slot "shelf" (NS.Hub.slot{ key = "shelf", build, layout, paint, hide }) and draws what
-- NS.HubShelfData.model(state, env, NS.Hub.tab()) answers (3.3.4: the tabs, the columns, the rows, ready / wait /
-- empty). NOT SEEN IN GAME.
--
--   HubShelf.build(parent, host) -> frame       the slot's build (host: notes/hub.md, Hub.host's table)
--   HubShelf.layout(frame, w, h)                every size change; h at or under the tab strip's height: the strip only
--   HubShelf.paint(frame, scopes, env)          the model asked again and drawn; the list keeps its scroll place
--   HubShelf.hide(frame)                        the window hid, or the rectangle went to something else
--   HubShelf.press(frame, row [, part])         what a row's click does (part "name": the name's link was clicked)
--   HubShelf.pressTab(frame, key)               what a tab's click does: NS.Hub.setTab(key)
--   HubShelf.syncTrackBoxes(frame)              after the window's marks pass: the track boxes in view filled again (M1-234)
--   HubShelf.view(frame) -> what the last paint drew (tests and scenes read it): tabs { key, text, x, y, w, h, line,
--                                     chosen, how, shown }, lines, stripH, tab, list (the WikiList), listShown,
--                                     message, note, ready, frames (every frame this shelf and its lists made),
--                                     repaints (the waiting work's own repaints)
--   HubShelf.shut() / HubShelf.setShut(on [, lend])  the shelf PUT AWAY (M1-238): nothing of it is left, the window
--                                     hides its slot (it reads shut() for Hub.rects' opts.shelfShut and lays the hub
--                                     out again on HubShelf.onShut(fn)). The control is the top bar's shelf switch
--                                     (HubMapTools.lua); the two small arrows that stood at the right end of the tab
--                                     line are gone. setShut(on) is the player's own act and is saved
--                                     (NS.Hub.setShelfAway: settings.hideShelf); lend = true saves nothing: a giver's
--                                     quests borrow a shelf put away until Back (followGiver).
--
-- Rules kept (the plan's 3.1, the spec's part 11): a tab's label and its count are ONE font string; a tab's width is
-- its text's measured width (Skin.textWidth: GetStringWidth) plus its padding, and the tabs wrap to another line when
-- the next would not fit; one list per tab, each a WikiList (a fixed pool of row frames however many rows); its
-- scroll place is kept on a repaint (it goes to the top only when the zone changes); the row open at the side is
-- filled and outlined with real textures (WikiList's opts.picked). A row's click does what 3.3.2's table says and
-- nothing else: a quest opens at the side (host.state:openQuest), a monster is picked (host.state:back() when a quest
-- is open, then NS.Hub.select), a gathering line is picked and its NAME opens its page, every other row opens its
-- page (NS.Hub.go). Nothing here names NS.Game, and no function here is called `click` (noauto_test.lua, rule 6).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubShelf = NS.HubShelf or {}
NS.HubShelf = HubShelf

local type, pairs, ipairs, pcall, tostring, tonumber, setmetatable = type, pairs, ipairs, pcall, tostring, tonumber, setmetatable
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

-- The sizes. The mock-up's were a 37 high strip, a 25 head and 36 high rows with the name in Friz 17; the owner saw
-- them in game on 2026-12-14 ("the font is likely too big making the rows too tall. I'd like to see a lot more at a
-- time"): now a 28 strip, a 20 head, 22 high rows, the name in Friz 13 (the kit's `body` role), the mark 15. The
-- window reads `tabs`, `head` and `row` from this table at run time (Window.lua, Hub.rects): keep the three names.
-- Tabs start 10 in, 11 each side of the text (5 at the least), the chosen tab's gold line 2 high.
HubShelf.SIZE = { tabs = 28, startX = 10, padX = 11, padMin = 4, viewsPadMin = 8, line = 2, head = 20, row = 22, mark = 15, chip = 15 }
HubShelf.ROLE = { tab = "button", name = "body", cell = "pgBody", note = "pgNote" }
HubShelf.TAB_SIZE = 13                           -- the tab face: the button role's own size (the mock-up's was 14)
HubShelf.NOTE_H = 16                             -- the model's note: one quiet line at the foot of the list
HubShelf.STRIP_R = 2                             -- the tab line's own right pad (M1-238: two fold arrows of 22 stood here)
HubShelf.DIM_KEYS = { where = true, type = true, what = true, friendly = true, next = true }  -- dim cells (part 3)
-- which column goes first when the shelf is too narrow (WikiList's `drop`: the highest first), for a model column that
-- names none; the name, the mark and the money never go. (2026-12-14, review SF2) The chain mark goes BEFORE From /
-- Still needs: at the smallest window (the shelf 528 wide) From then stays, so a quest's tag is its short one and two
-- quests of one name are told apart by who gives them, not by a tag so long that the name was cut to two letters.
HubShelf.DROP = { where = 6, next = 6, friendly = 6, chain = 5.5, rep = 5.2, what = 5, from = 5, needs = 5, source = 5,
  does = 5, type = 4, points = 3, prof = 3, owned = 3, level = 2, xp = 1, quests = 3 }
-- Quest lists only. The text columns can give a little room to the measured levels
-- and coin amount on a wider face. Names and destinations get most of the spare width.
HubShelf.QUEST_TABS = { take = true, have = true, notyet = true, never = true, done = true }
HubShelf.QUEST_COLS = {
  name = { min = 133, flex = 0.5 },
  from = { min = 89, flex = 0.2 }, needs = { min = 112, flex = 0.2 },
  where = { min = 68, flex = 0.3 }, next = { min = 105, flex = 0.35 },
  -- (M1-227) Rep is one line that is never cut (the first of its forms that fits its cell: "200 Frostwolf Clan ...",
  -- "200 rep ...", "200 ..."). (Review S6) Its least width is the 58 it had, so From, Where and the name keep their
  -- room on a narrow shelf; its share is 0.2 (0.15 before) so the cell holds a faction's name at the default window
  -- (0.15 gives From 2, Where 3 and the name 6 more there, and "200 rep ..." for the longer names). The smallest
  -- window drops the column (HubShelf.DROP): at 940 the shelf is 520 inside and the columns' least widths leave 40,
  -- a column of 36: tried, it cuts even "100 ..." and takes the 28 and 12 the names and From have over their least.
  -- The XP cell then says the amount of a quest that gives reputation alone (HubShelfData: xp.fit).
  rep = { min = 58, flex = 0.2 }, why = { min = 160, flex = 0.5 }, note = { min = 80, flex = 0.1 },
  xp = { width = 62 }, money = { width = 54 },
}
-- (M1-236) The small face is wider than Arial Narrow was, a point smaller too, and a giver's name that fitted From
-- was newly cut. The room: WikiList's cells are padded 3 a side (5), and the measured columns (LV, MIN, XP, Gold) are
-- their widest words plus that padding (LEVEL_PAD 6, was 10; MIN never under 42, was 46). On the lists with XP and
-- Gold that frees 10 to 12, and From's least width takes it (89, was 77), so a column leaves a narrow shelf at the
-- width it left before and every text column is at least as wide for its words as it was. The status lists have no
-- XP and no Gold: there From has 81 (77), Where 70 (66), and Why 160 (150, in QUEST_COLS above). Where's least
-- on the other quest lists is 68 (66).
HubShelf.STATUS_TABS = { notyet = true, never = true, done = true }
HubShelf.STATUS_COLS = { from = { min = 81, flex = 0.2 }, where = { min = 70, flex = 0.3 } }
-- (M1-087) the levels after a quest's name: "33 · min 28", in the name's colour (the difficulty colour). In the name's tail (WikiList's `tail`: hung from the name's own right edge, never
-- placed by a width; the name is cut before it). Two spaces after a tag.
-- (M1-090..092) the quest-status chips on the "All quests" tab: a band of their own over the table (as the Items tab
-- has chips). (M1-227, the owner in game 2026-12-15: "It was better as a single row and the can take is too big") ONE
-- row of small chips of even weight, CHIPS_H high: no zone name, no "Your log" heading, each chip as wide as its own
-- words plus padX a side; `sep` is the room before the log's two lists (Here, Elsewhere), a thin rule in it. padMin
-- and gapMin: what a shelf too narrow for the short words squeezes to before a chip goes to a second line.
HubShelf.CHIPS_H = 20
HubShelf.CHIP = { size = 12, padX = 7, padMin = 3, gap = 4, gapMin = 2, h = 16, startX = 8, sep = 13, lineGap = 2 }
-- what a chip's hover says under its words (the headings that said it are gone)
HubShelf.CHIP_TIPS = {
  take = "Quests of this zone you can take now.",
  notyet = "Quests of this zone that open to you later.",
  never = "Quests of this zone that are closed to you for good.",
  done = "Quests of this zone you have handed in.",
  special = "Hand-ins of this zone that come in groups, each group one row.",
  have = "In your quest log: to do in this zone.",
  elsewhere = "In your quest log: to do in other zones.",
}
HubShelf.WAIT ="Still reading this list..."     -- only when a model that is not ready names no wait line
HubShelf.EMPTY = "Nothing here."                 -- only when a model names no empty line
HubShelf.TICK = 0.5                              -- a data with no waiting(): a repaint at most this often

local objs = setmetatable({}, { __mode = "k" })  -- frame -> our own record (no field is written on a frame)
HubShelf.log = { presses = 0, last = nil }

---------------------------------------------------------------------------------------------------------------
-- The model and what is picked
---------------------------------------------------------------------------------------------------------------

local function hub() return isTable(NS.Hub) and NS.Hub or nil end
local function data() return isTable(NS.HubShelfData) and NS.HubShelfData or nil end
-- (M1-243) the quest colours, the settings "Name colour" and "Level colour" (HubCardsData, the one owner): the colour
-- KEY a quest's name and its level are drawn in. Without the logic file: the key as it comes.
function HubShelf.nameKey(key)
  local D = NS.HubCardsData
  if isTable(D) and isFn(D.nameKey) then return D.nameKey(key) end
  return key
end
function HubShelf.levelKey(key)
  local D = NS.HubCardsData
  if isTable(D) and isFn(D.levelKey) then return D.levelKey(key) end
  return key
end

local function modelOf(o, env)
  local D, H = data(), hub()
  if not (D and isFn(D.model)) then return nil end
  local st = isTable(o.host) and o.host.state or nil
  -- (M1-088) the tabs' own searches, for the tables the model narrows; a tab with a working body narrows its own rows
  local find = o.findArg or {}
  o.findArg = find
  for k in pairs(find) do find[k] = nil end
  for k, t in pairs(HubShelf.finds or {}) do
    local B = HubShelf.bodyOf(k)
    if not (B and not (o.bodies[k] and o.bodies[k].failed)) then find[k] = t end
  end
  -- (review H2) a book shown on the map: the shelf keeps the books' zone while the map stays on the book's zone; the
  -- player going anywhere else (another zone, Back) ends it
  if o.pin then
    if isTable(st) and st.zone == o.pin.at then
      o.pinState = o.pinState or setmetatable({}, { __index = function(_, k) return o.host.state[k] end })
      rawset(o.pinState, "zone", o.pin.zone)
      st = o.pinState
    else
      o.pin = nil
    end
  end
  local ok, m = pcall(D.model, st, env, H and isFn(H.tab) and H.tab() or nil, find)
  if not ok then caught("the shelf's model", m) return nil end
  return isTable(m) and m or nil
end

-- the row open at the side: a quest row whose quest the state has open, else the hub's picked row
function HubShelf.isPicked(o, r)
  if not isTable(r) then return false end
  local st = isTable(o.host) and o.host.state or nil
  if r.kind == "quest" then
    return isTable(st) and st.open == true and st.sel ~= nil and st.sel == r.id
  end
  -- (M1-094) a group's line: its quest open at the side, or its book's place the one shown on the map
  if r.kind == "groupLine" then
    if isTable(st) and st.open == true and st.sel ~= nil and st.sel == r.quest then return true end
    local H0 = hub()
    local sel0 = H0 and isFn(H0.selected) and H0.selected() or nil
    return isTable(sel0) and sel0.id == HubShelf.bookPickId(r)
  end
  if r.kind == "group" then return false end
  local H = hub()
  local sel = H and isFn(H.selected) and H.selected() or nil
  if not isTable(sel) then return false end
  if sel == r then return true end
  return r.id ~= nil and sel.id == r.id and sel.kind == r.kind
end

---------------------------------------------------------------------------------------------------------------
-- What a click does
---------------------------------------------------------------------------------------------------------------

local function goLink(link)
  local H = hub()
  if not (isTable(link) and type(link.kind) == "string" and H and isFn(H.go)) then return false end
  return H.go(link.kind, link.id, link.variant, link.tab)
end

local function said(o, text)
  HubShelf.log.presses = HubShelf.log.presses + 1
  HubShelf.log.last = text
  if o then o.view.pressed = text end
end

-- part: "row" (the row) | "name" (the name's link). Each kind as the plan's 3.3.2 table says; nothing else.
---------------------------------------------------------------------------------------------------------------
-- (M1-097, 2026-12-15) A PERSON a body names: a recipe's seller, a trainer, an item's seller or dropper. The owner in
-- game: "pin on map the person who sells it when you click on their name similar to how it pulls it to the spot for
-- quests when you click on the location". HubShelf.person makes the row a press picks (from the data's spawns: a
-- creature row with `at`, drawn by HubPicks as any picked monster is); pickFromBody(frame, person, "person") is the
-- press: the map goes to the person's zone when it shows another (Hub.showOnMap, as a book's "show" and a card's
-- place do), then the person is picked (Hub.select). Only the player's press reaches it. A person with no known place
-- gives no row (nil): the body leaves the name plain.
---------------------------------------------------------------------------------------------------------------
HubShelf.PERSON_TIP = "Click: show on the map"
HubShelf.personLog = { made = 0, presses = 0, moved = 0, refused = 0, last = nil }
local personKept = {}      -- "id|zone" -> the row (one table per person and zone: HubPicks keeps its work per row)

local function zoneKnown(key)
  local DB = NS.DB
  if not (isTable(DB) and isFn(DB.zone)) then return true end
  local ok, z = pcall(DB.zone, key)
  return ok and isTable(z)
end

-- npc: the person's id; name: the name the body shows; zone: the zone the shelf shows (its spawns there come first)
function HubShelf.person(npc, name, zone)
  local id = tonumber(npc)
  local DB = NS.DB
  if not (id and isTable(DB) and isFn(DB.npc)) then return nil end
  -- (the Quests part's spawns first: every place; then the Compendium part's one point)
  local memo = tostring(id) .. "|" .. tostring(zone)
  local hit = personKept[memo]
  if hit ~= nil then return hit or nil end
  local ok, n = pcall(DB.npc, id)
  local spawns = ok and isTable(n) and isTable(n.spawns) and n.spawns or nil
  local function placesOn(m)
    local out = {}
    for _, p in ipairs(isTable(spawns and spawns[m]) and spawns[m] or {}) do
      local x, y = isTable(p) and tonumber(p[1]), isTable(p) and tonumber(p[2])
      if x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 then out[#out + 1] = { x, y } end
    end
    return out
  end
  local map, pts = nil, nil
  local here = type(zone) == "string" and tonumber(zone:match("^m(%d+)$")) or nil
  if here and spawns then
    local p = placesOn(here)
    if #p > 0 then map, pts = here, p end
  end
  if not map and spawns then
    -- elsewhere: the lowest map number with a place that is a zone of the data (the same answer every time)
    local maps = {}
    for m in pairs(spawns) do if tonumber(m) then maps[#maps + 1] = tonumber(m) end end
    table.sort(maps)
    for _, m in ipairs(maps) do
      local p = placesOn(m)
      if #p > 0 and zoneKnown("m" .. m) then map, pts = m, p break end
    end
  end
  if not map then
    -- the Compendium part's creatures the Quests part lacks (vendors such as Gishah): ONE point, as the zone's own
    -- lists read it (WikiPlaceData's packed record: name, title, map, x, y); a creature the wiki hides: none
    local k = rawget(_G, "KoboldDB")
    local craw = isTable(k) and isTable(k.raw) and isTable(k.raw.compendium) and isTable(k.raw.compendium.creature)
      and k.raw.compendium.creature or nil
    local s = craw and craw[id]
    local PD = NS.WikiPlaceData
    local Wk = NS.Wiki
    local hidden = isTable(Wk) and isFn(Wk.hidden) and Wk.hidden("creature", id) or false
    if type(s) == "string" and isTable(PD) and isFn(PD.head) and not hidden then
      local okH, h = pcall(PD.head, s, 5)
      local m, x, y = okH and isTable(h) and tonumber(h[3]), okH and isTable(h) and tonumber(h[4]), okH and isTable(h) and tonumber(h[5])
      if m and x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 and zoneKnown("m" .. m) then
        map, pts = m, { { x, y } }
        if name == nil and type(h[1]) == "string" then name = h[1] end
      end
    end
  end
  if not map then if ok then personKept[memo] = false end return nil end   -- (M1-226) a read that raised: asked again
  local row = { kind = "creature", id = id, name = tostring(name or (isTable(n) and n.name) or id), person = true,
    link = { kind = "creature", id = id }, at = { zone = "m" .. map, points = pts } }
  HubShelf.personLog.made = HubShelf.personLog.made + 1
  personKept[memo] = row
  return row
end
function HubShelf.forgetPeople() personKept = {} end

local function pressPerson(o, row)
  local L = HubShelf.personLog
  local at = row.at
  local H = hub()
  if not (isTable(at) and type(at.zone) == "string" and H and isFn(H.select)) then return false end
  L.presses = L.presses + 1
  local st = isTable(o.host) and o.host.state or nil
  if isTable(st) and st.open == true and isFn(st.back) then st:back() end
  if not (isTable(st) and st.zone == at.zone) then
    -- another zone: the map goes there first (the zone change clears the pick, so the pick comes after)
    if not isFn(H.showOnMap) then return false end
    local p1 = isTable(at.points) and at.points[1] or nil
    local okS, why = H.showOnMap({ zone = at.zone, x = p1 and p1[1], y = p1 and p1[2], label = row.name })
    if not okS then
      L.refused = L.refused + 1
      if type(why) == "string" and isFn(NS.print) then NS.print(why) end
      return false
    end
    L.moved = L.moved + 1
  end
  L.last = tostring(row.id) .. " " .. at.zone
  said(o, "person " .. tostring(row.id) .. " " .. at.zone)
  H.select(row)
  return true
end

-- the small pressable box over a person's name (a level above the row, so the rest of the row keeps its own click,
-- shift-click and right-click): its own font string in the link blue the cards use for places, lighter under the
-- mouse, the tooltip "Click: show on the map". style(fs): the body's font on it. press(): the body's call of
-- pickFromBody (a body sets the button's OnClick itself, one line, to hand a right-click (the wiki menu) and a
-- shift-click (the chat link) to the row's own handlers: review of M1-097 M1; only a plain left click picks the person). HubShelf.showPerson places it over the body's own font string `over` (which keeps the row's layout
-- and is hidden while the box shows); HubShelf.hidePerson puts it away and shows `over` again.
function HubShelf.personBox(parent, style, press)
  local Sk = K()
  local b, fs = Sk.link(parent, "line", Sk.C.hubBlue, function(_, button)
    if isFn(press) and (button == nil or button == "LeftButton") then press() end
  end)
  -- both buttons: the body's own OnClick (set over this one) hands a right-click and a shift-click to the row
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
  if isFn(parent.GetFrameLevel) and isFn(b.SetFrameLevel) then
    local okL, lv = pcall(parent.GetFrameLevel, parent)
    if okL and tonumber(lv) then pcall(b.SetFrameLevel, b, lv + 1) end
  end
  if isFn(style) then pcall(style, fs) end
  local box = { b = b, fs = fs, shown = false }
  if isFn(b.SetScript) then
    b:SetScript("OnEnter", function()
      box.lit, box.ink = true, "hubText"
      Sk.ink(fs, Sk.C.hubText)
      pcall(Sk.tipShow, b, { { text = box.name or "" }, { text = HubShelf.PERSON_TIP, colour = Sk.C.hubDim } })
    end)
    b:SetScript("OnLeave", function()
      box.lit, box.ink = false, "hubBlue"
      Sk.ink(fs, Sk.C.hubBlue)
      pcall(Sk.tipHide)
    end)
  end
  call(b, "Hide")
  return box
end

-- Hand a physical Shift-click on a seller name to the item row as well.
function HubShelf.linkHeld()
  local sh = rawget(_G, "IsShiftKeyDown")
  if isFn(sh) then
    local ok, v = pcall(sh)
    return ok and (v == true or v == 1)
  end
  return false
end

function HubShelf.showPerson(box, over, text, name, room)
  if not box then return end
  local Sk = K()
  box.name, box.text, box.shown = name or text, text, true
  call(box.fs, "SetText", text or "")
  call(box.fs, "ClearAllPoints")
  call(box.fs, "SetPoint", "LEFT", over, "LEFT", 0, 0)
  -- as wide as the name (measured, never estimated), never wider than the room the body gave its own string (room:
  -- the width the body set on `over`; nil: the name's own width)
  local okW, w = pcall(Sk.textWidth, box.fs)
  w = okW and tonumber(w) or nil
  room = tonumber(room)
  if w and room and room > 0 and w > room then call(box.fs, "SetWidth", room) else call(box.fs, "SetWidth", 0) end
  box.w = (w and room and room > 0) and math.min(w, room) or w
  box.room = room
  box.ink = box.lit and "hubText" or "hubBlue"
  Sk.ink(box.fs, Sk.C[box.ink])
  call(box.fs, "Show")
  call(box.b, "Show")
  call(over, "SetAlpha", 0)        -- the row's own string keeps the layout (price and need anchor to it), unseen
  box.over = over
end

function HubShelf.hidePerson(box, over)
  if box and box.shown then
    box.shown = false
    call(box.b, "Hide")
  end
  if over then call(over, "SetAlpha", 1) end
  if box and box.over == over then box.over = nil end
end

-- The tile and a local suggestion use the same side column. Close an open quest first,
-- leaving the map, shelf and the player's choice of whether to show the log alone.
function HubShelf.pickCreature(st, row)
  local H = hub()
  if not (H and isFn(H.select)) then return false end
  if isTable(st) and st.open == true and isFn(st.back) then st:back() end
  H.select(row)
  return true
end

local function pressRow(o, row, part, tabKey)
  if not isTable(row) then return false end
  if HubShelf.dropEvery then HubShelf.dropEvery("a row") end    -- a press of ours gives the keyboard back
  if row.wide ~= nil then return HubShelf.pressGroupRow(o, row) end      -- (M1-094) a quest group's own row
  if part == "person" then return pressPerson(o, row) end                -- (M1-097) a person's name: on the map
  local st = isTable(o.host) and o.host.state or nil
  local tab = tabKey or (o.model and o.model.tab or nil)     -- tabKey: a body's own tab (HubShelf.pickFromBody)
  local H = hub()
  if row.kind == "quest" then
    if (part == "rep" or part == "from" or part == "where") and NS.CompendiumMap then
      local link = NS.CompendiumMap.shelfLink(row, part)
      if link and link.kind == "person" and NS.CompendiumMap.beside(link.id, link.name or row.from) then return true end
      if link and goLink(link) then return true end
    end
    local id = tonumber(row.id) or (isTable(row.link) and tonumber(row.link.id))
    if not (id and isTable(st) and isFn(st.openQuest)) then return false end
    said(o, "quest " .. id)
    st:openQuest(id)
    return true
  end
  -- (review S26 SF1) a boss row of the Bosses tab WITHOUT one monster (Ring of Law, Hyjal Summit's): picked (its ring
  -- lit and its floor turned, Dungeon.lua hears the pick) and its own page opened through its link, as every other
  -- non-monster row's; the side page has no monster to show for it
  if tab == "boss" and row.kind ~= "creature" and isTable(row.link) then
    said(o, "pick and page " .. tostring(row.kind) .. " " .. tostring(row.id))
    if isTable(st) and st.open == true and isFn(st.back) then st:back() end
    if H and isFn(H.select) then H.select(row) end
    return goLink(row.link)
  end
  if tab == "mob" or tab == "boss" or (tab == "npc" and row.kind == "creature") then
    -- (a creature row on another tab, an Items tab's vendor or a Professions tab's trainer, opens its page below)
    said(o, "pick " .. tostring(row.kind) .. " " .. tostring(row.id))
    return HubShelf.pickCreature(st, row)
  end
  if tab == "gath" and part ~= "name" then
    -- a gathering line: its nodes on our map; its NAME is the link to its page
    said(o, "pick " .. tostring(row.kind) .. " " .. tostring(row.id))
    if H and isFn(H.select) then H.select(row) end
    return true
  end
  local link = row.link
  said(o, "page " .. tostring(isTable(link) and link.kind) .. " " .. tostring(isTable(link) and link.id))
  return goLink(link)
end

HubShelf.pressAs = pressRow
function HubShelf.press(frame, row, part)
  local o = objs[frame] or frame
  if not isTable(o) or not isTable(o.view) then return false end
  local ok, res = pcall(pressRow, o, row, part)
  if not ok then caught("a shelf row", res) return false end
  return res
end

---------------------------------------------------------------------------------------------------------------
-- The columns: the model's, each in a holder of ours (the model's column table is never written: mob and npc are
-- WikiPlace's own). Our copy reads every field from the model's column of the latest paint, and adds the look.
---------------------------------------------------------------------------------------------------------------

local function sigOf(tabKey, cols)
  local keys = {}
  for i, c in ipairs(cols or {}) do keys[i] = tostring(isTable(c) and c.key) end
  return tostring(tabKey) .. ":" .. table.concat(keys, ",")
end

-- a cell's words that are not a value ("no data yet" from a page's own text, which comes with a colour escape made
-- for the parchment; "reputation"; "no sale"): drawn without the escape, in the hub's second-rank colour (hubDim)
local function stripEscape(t)
  if type(t) ~= "string" or not t:find("|", 1, true) then return t, false end
  local out = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  return out, out ~= t
end
function HubShelf.quietWord(t)
  local D = data() or {}
  return t == D.NO_DATA or t == D.REPUTATION or t == D.NO_SALE or t == "no data yet"
end

-- (M1-087, fix round 2026-12-15) a quest row's levels, right after the name: two narrow FIXED columns of the drawing's
-- own (the model's columns are unchanged), "36" in the quest's difficulty colour and "min 30" dim, in the small plain
-- face of the other cells. Fixed widths, never placed by a text's measure: the owner's wider font cuts them with the
-- game's ellipsis at worst (the tooltip says "Level 36, lowest level 30"), never over the name. The name's column
-- ends where they start; the name (and its tag, the name's tail, anchored to the name's own right edge) is cut by the
-- game before them.
HubShelf.LEVEL_COLS = { lv = 30, min = 42 }
-- (review H1, 2026-12-15) the owner's wider font cut every "min NN" at 46 (it needs about 46 for the text alone). The
-- two widths are now MEASURED by the client (Skin.textWidth of the widest words the columns hold, in their own face)
-- plus the cell's padding, never less than LEVEL_COLS; the room comes from the name's column (it is the flexible one).
-- Measured once per shelf frame (the face does not change while the game runs).
-- The longest quest payments in the shipped rows include all three coins (e.g. 2g 99s 65c).
-- (M1-227, seen in game 2026-12-15: "reput...") The XP cell is drawn in the reward face (WikiList draws a column
-- keyed "xp" in the `body` role, Friz, since M1-116), wider than the plain cell face its 62 was fitted to: measured
-- too, in that face, over the widest experience. The word a quest of reputation alone gets there is whole when the
-- column holds it, else its short form (the data's REPUTATION_FORMS, WikiList's `fit`): never a cut word.
HubShelf.LEVEL_SAMPLES = { lv = { "60", "all" }, min = { "min 60" }, money = { 99999 }, xp = { "99,999 xp" } }
HubShelf.SAMPLE_ROLE = { xp = "body" }
HubShelf.LEVEL_PAD = 6
function HubShelf.levelWidths(o)
  -- (M1-236) the face does change once on a client that takes the small face's file late (Skin.faceEpoch): the
  -- widths kept were measured in the fall back's letters, and are measured again (listFor gives them to its lists)
  if isTable(o) and o.levelW ~= nil then
    local e = K().faceEpoch
    if o.levelEpoch ~= e then o.levelEpoch, o.levelW = e, nil end
  end
  if isTable(o) and isTable(o.levelW) then return o.levelW end
  local out = { lv = HubShelf.LEVEL_COLS.lv, min = HubShelf.LEVEL_COLS.min, money = HubShelf.QUEST_COLS.money.width,
    xp = HubShelf.QUEST_COLS.xp.width }
  local f = isTable(o) and o.frame or nil
  if f then
    local Sk = K()
    local fs = o.levelFs
    if not fs then fs = Sk.text(f, HubShelf.ROLE.cell) o.levelFs = fs call(fs, "Hide") end
    for key, words in pairs(HubShelf.LEVEL_SAMPLES) do
      local role = HubShelf.SAMPLE_ROLE[key] or HubShelf.ROLE.cell
      Sk.font(fs, role)
      for _, t in ipairs(words) do
        call(fs, "SetText", key == "money" and Sk.coins(t) or t)
        local wd = Sk.textWidth(fs, role)
        if type(wd) == "number" then out[key] = max(out[key], math.ceil(wd) + HubShelf.LEVEL_PAD) end
      end
    end
    Sk.font(fs, HubShelf.ROLE.cell)
    call(fs, "SetText", "")
    o.levelW, o.levelEpoch = out, Sk.faceEpoch
  end
  return out
end
function HubShelf.levelWords(r)
  if not isTable(r) then return nil, nil end
  local lv, mn = r.lvText, r.minText
  if lv == nil and mn == nil then
    local D = data()
    if D and isFn(D.levelWords) then lv, mn = D.levelWords(r) end
  end
  return lv, mn
end
local function levelColumns(o)
  local C = K().C
  local W = HubShelf.levelWidths(o)
  local lv = { key = "lv", title = "LV", tipTitle = "Quest level", kind = "text", width = W.lv, min = false,
    flex = false, role = HubShelf.ROLE.cell }
  lv.sort = function(r) return tonumber(r.level) end
  lv.text = function(r) local a = HubShelf.levelWords(r) return a or "" end
  lv.colour = function(r)
    if isTable(r) and type(r.levelColour or r.colour) == "string" then return K().questLevelColour(HubShelf.levelKey(r.levelColour or r.colour)) end
    return C.hubText
  end
  local mn = { key = "min", title = "MIN", tipTitle = "Minimum level", kind = "text", width = W.min, min = false,
    flex = false, role = HubShelf.ROLE.cell }
  mn.sort = function(r) local n = tonumber(r.minLevel) return n and n > 0 and n or nil end
  mn.text = function(r) local _, b = HubShelf.levelWords(r) return b or "" end
  mn.colour = function() return C.hubDim end
  return lv, mn
end
HubShelf._levelColumns = levelColumns   -- (tests)
-- the row's own tooltip lines (WikiList's opts.tip): the levels in words, every reputation, why (a status list)
function HubShelf.tipOf(r)
  if isTable(r) and r.wide ~= nil then return HubShelf.groupTip(r) end   -- (M1-094) a quest group's own row
  if not isTable(r) or r.kind ~= "quest" then return nil end
  local lines = {}
  local C = K().C
  local D = data()
  local words = D and isFn(D.levelTipWords) and D.levelTipWords(r.level, r.minLevel) or nil   -- the ONE wording
  if words then lines[#lines + 1] = { text = words, colour = C.hubDim } end
  -- (M1-102) what kind of quest it is, the word for the symbol before its name ("PvP quest"), and who says so
  for _, k in ipairs(isTable(r.kinds) and r.kinds or {}) do
    lines[#lines + 1] = { text = tostring(k.tip), colour = C.hubText }
    if type(k.why) == "string" then lines[#lines + 1] = { text = k.why, colour = C.hubDim } end
  end
  if r.objective and r.objective ~= r.next then lines[#lines + 1] = { text = r.objective, colour = C.hubText } end
  if type(r.why) == "string" and r.why ~= "" then lines[#lines + 1] = { text = r.why, colour = C.hubText } end
  if isTable(r.rep) and isTable(r.rep.lines) then
    for _, l in ipairs(r.rep.lines) do lines[#lines + 1] = { text = l, colour = K().rewardColour(l:find(": %-") and "loss" or "rep") } end
  end
  if r.xp and r.xp > 0 then lines[#lines+1] = { text = r.xpText or tostring(r.xp), colour = C.hubXp } end
  if r.money and r.money > 0 then lines[#lines+1] = { text = K().coins(r.money), colour = C.hubGold } end
  return #lines > 0 and lines or nil
end

local function copyColumn(holder, src, tab, view)
  holder.src = src
  local C = K().C
  local c = setmetatable({}, { __index = function(_, k) return holder.src[k] end })
  local key = src.key
  -- the quest tabs' own widths in this look (a fixed model column given a min and a share loses its `width`)
  -- (a status list is a tab of its own, or a view of the take tab: the chips over "All quests")
  local status = HubShelf.STATUS_TABS[tab] or (view ~= nil and HubShelf.STATUS_TABS[view]) or false
  local own = HubShelf.QUEST_TABS[tab] and ((status and HubShelf.STATUS_COLS[key]) or HubShelf.QUEST_COLS[key]) or nil
  if isTable(own) then
    if tonumber(own.width) then c.width, c.min, c.flex = own.width, false, false
    else c.width, c.min, c.flex = false, tonumber(own.min) or false, tonumber(own.flex) or false end
  end
  c.title = tostring(src.title or ""):upper()        -- the mock-up's small capitals
  -- a narrow shelf drops columns rather than scroll sideways: the model's own order when it gives one, else ours
  if src.drop == nil and HubShelf.DROP[key] then c.drop = HubShelf.DROP[key] end
  if key == "mark" then
    c.mark = true
    c.kind = "icon"
    return c
  end
  c.role = key == "name" and HubShelf.ROLE.name or HubShelf.ROLE.cell
  local WL = NS.WikiList
  local base
  if key == "name" then
    base = function(r)
      local s = holder.src
      if isFn(s.colour) then local ok, v = pcall(s.colour, r) if ok and isTable(v) then return v end end
      if isTable(r) and type(r.colour) == "string" then
        -- (M1-243) a quest's name takes the setting "Name colour" (the quest yellow, or by level); any other row's
        -- name (an item's quality, a creature's) keeps its own colour
        return K().colour(r.kind == "quest" and HubShelf.nameKey(r.colour) or r.colour)
      end
      return C.hubText
    end
  elseif key == "prof" or key == "level" then
    -- the Professions tab's "you cannot" (tone "red": the profession lacking, or its skill under the level) is on the
    -- profession and the level, as the mock-up colours the Profession cell; the recipe's name keeps its own colour
    base = function(r) if isTable(r) and r.tone == "red" then return C.hubRed end return C.hubText end
  elseif key == "xp" then
    base = function() return C.hubXp end
  elseif key == "money" or key == "sell" then
    base = function() return C.hubGold end
  elseif key == "rep" then
    -- (M1-227) one line of words in the cards' reputation ink; a quest that only loses standing in the loss ink
    base = function(r)
      local t = isTable(r) and isTable(r.rep) and r.rep.text or ""
      return K().rewardColour(tostring(t):sub(1, 1) == "-" and "loss" or "rep")
    end
  elseif HubShelf.DIM_KEYS[key] then
    base = function() return C.hubDim end
  end
  -- the model's text is drawn as it comes ("6,200 xp", "~ 6,200 xp", "reputation": the data adds the words; nothing is
  -- added here), less a colour escape; a word that is not a value is dim
  if isFn(src.text) then
    c.text = function(r)
      local t = WL.cell(holder.src, r)
      return (stripEscape(t))
    end
    c.colour = function(r)
      local raw = WL.cell(holder.src, r)
      local t, had = stripEscape(raw)
      if had or HubShelf.quietWord(t) then return C.hubDim end
      if base then return base(r) end
      return nil
    end
  else
    c.colour = base
  end
  return c
end

---------------------------------------------------------------------------------------------------------------
-- The widget
---------------------------------------------------------------------------------------------------------------

local function make(o, kind, parent)
  o.made = o.made + 1
  return CreateFrame(kind, nil, parent)
end

local function dirty(o)
  local h = o.host
  if isTable(h) and isFn(h.dirty) then
    local ok, err = pcall(h.dirty, "shelf")
    if not ok then caught("the shelf's repaint", err) end
  else
    HubShelf.paint(o.frame)
  end
end

-- what the data works on next (HubShelfData.waiting: { zone, key }): it changes when a piece of work is done, that is
-- when a tab's rows or count have arrived
local function workKey(D)
  if not isFn(D.waiting) then return nil end
  local ok, w = pcall(D.waiting)
  if not ok or not isTable(w) then return false end
  return tostring(w.zone) .. ":" .. tostring(w.key)
end

local function repaint(o)
  o.view.repaints = (o.view.repaints or 0) + 1
  dirty(o)
end

-- one slice of waiting work a frame (HubShelfData.step). A repaint when a piece of work is done (a tab's count or
-- rows arrived: what the data works on next changed), and once when it all is; never one a slice. At most one a
-- frame: this runs once a frame. A data without waiting(): a repaint every TICK while it goes, and at the end.
local function pump(o, elapsed)
  if not o.waiting then return end
  local D = data()
  if not (D and isFn(D.step)) then o.waiting = false return end
  local ok, more = pcall(D.step)
  if not ok then caught("the shelf's reading", more) o.waiting = false return end
  if more then
    o.worked, o.idle = true, false
    local now = workKey(D)
    if now == nil then                                 -- a data with no waiting(): every TICK
      o.since = o.since + (tonumber(elapsed) or 0)
      if o.since >= HubShelf.TICK then o.since = 0 repaint(o) end
      return
    end
    if now ~= false then                               -- more waits: a repaint only when a piece of work is done
      if now ~= o.work then o.work, o.worked = now, false repaint(o) end
      return
    end
  end
  o.waiting, o.work = false, nil
  if o.worked then o.worked = false repaint(o) return end
  -- the work was done by someone else (another reader of the same zone stepped it, S11): what was painted still
  -- waits, so ONE repaint to show it; once only until this shelf works again, so a tab that never gets ready (a stub
  -- data) cannot repaint every frame
  if not o.idle then o.idle = true repaint(o) end
end

---------------------------------------------------------------------------------------------------------------
-- Bodies: a tab that draws its own body (2026-12-14; notes/hub-shelf.md "Bodies"). A plain table filled at load, in
-- any order:   NS.HubShelfBodies[tabKey] = { build(parent, host) -> frame, layout(frame, w, h), paint(frame, ctx),
--                                             hide(frame), count(ctx) optional, busy(ctx) optional }
-- While that tab is picked its body is shown INSTEAD of the table, in the shelf's body box: everything under the tab
-- strip, less the "Showing" band while something is picked. Built once, the first time its tab shows; laid out when
-- the box changes; painted on every repaint of the shelf; hidden when another tab shows, the shelf folds or the
-- window closes. ctx = { zone, env, host }: ONE table, refilled before each call (read it, do not keep it).
-- count(ctx, frame) can also return a third value, true, when the body explains its empty results itself.
-- A body that raises (in any of its functions) is dropped for the session: said once (NS.caught), and its tab shows
-- the table from then on. A tab with no body is the table exactly as before.
---------------------------------------------------------------------------------------------------------------
local bodyOwner = setmetatable({}, { __mode = "k" })   -- a body's frame -> { o = the shelf's record, key = its tab }

-- the registered body of a tab (it needs build and paint), or nil
function HubShelf.bodyOf(tabKey)
  local all = NS.HubShelfBodies
  local B = (isTable(all) and tabKey ~= nil) and all[tabKey] or nil
  if isTable(B) and isFn(B.build) and isFn(B.paint) then return B end
  return nil
end

local function bodyRec(o, key)
  local r = o.bodies[key]
  if not r then r = { key = key } o.bodies[key] = r end
  return r
end

local function ctxOf(o, env)
  local c = o.ctx
  c.zone, c.env, c.host = o.model and o.model.zone or nil, env, o.host
  c.jobFailed, c.findRevision = o.model and o.model.jobFailed, o.findRevision
  -- (M1-088) the shown tab's own search (nil: none) and the room its box takes at the right end of the body's strip
  local tab = o.model and o.model.tab or nil
  c.find = tab and HubShelf.findOf and HubShelf.findOf(tab) or nil
  c.findW = o.findW or 0
  return c
end

local function hostEnv(o)
  if isTable(o.host) and isFn(o.host.env) then
    local ok, v = pcall(o.host.env)
    if ok then return v end
  end
  return nil
end

-- a body raised: dropped, said once, its frame put away; the caller shows the table
local function bodyFail(o, key, what, err)
  local r = bodyRec(o, key)
  r.failed, r.shown = true, false
  if o.shownBody == key then o.shownBody, o.bodyBusy = nil, false end
  caught("the tab \"" .. tostring(key) .. "\" under the map (its own drawing, " .. tostring(what) .. "); its table is shown instead", err)
  if r.frame then call(r.frame, "Hide") end
end

-- the body of a tab, built (once), or nil: no body, or one that failed
local function bodyReady(o, key)
  local B = HubShelf.bodyOf(key)
  if not B then return nil end
  local r = bodyRec(o, key)
  if r.failed then return nil end
  if not r.frame then
    if not o.bodyBox then
      o.bodyBox = make(o, "Frame", o.frame)
      call(o.bodyBox, "Hide")
    end
    local ok, f = pcall(B.build, o.bodyBox, o.host)
    if not ok or not isTable(f) then bodyFail(o, key, "build", ok and "it gave no frame" or f) return nil end
    r.frame = f
    bodyOwner[f] = { o = o, key = key }
    call(f, "Hide")
    o.view.bodyBuilds = (o.view.bodyBuilds or 0) + 1
  end
  return B
end

-- the number a body puts on its tab's label, or nil (no body, none given: the data's own count stays)
local function bodyCount(o, key)
  local B = HubShelf.bodyOf(key)
  if not (B and isFn(B.count)) then return nil end
  if bodyRec(o, key).failed then return nil end
  local ok, n, of, ownMessage = pcall(B.count, o.ctx, o.bodies[key].frame)
  if not ok then bodyFail(o, key, "count", n) return nil end
  -- (M1-088) with ctx.find on: n matches of `of` (the list's whole); a body that gives one number keeps its label
  -- A body can explain an empty list itself (filtered matches, or data unavailable).
  return type(n) == "number" and n or nil, type(of) == "number" and of or nil, ownMessage == true
end

local function hideBody(o, key)
  local r = o.bodies[key]
  if not (r and r.frame and r.shown) then return end
  r.shown = false
  local B = HubShelf.bodyOf(key)
  if B and isFn(B.hide) then
    local ok, err = pcall(B.hide, r.frame)
    if not ok then caught("the tab \"" .. tostring(key) .. "\" under the map (its own drawing, hide)", err) end
  end
  call(r.frame, "Hide")
  o.view.bodyHides = (o.view.bodyHides or 0) + 1
end

-- (M1-241) the window's resize corner lies on the shelf's foot while the column is put away (NS.Window.cornerOn):
-- the table and a tab's own body then end HubShelf.CORNER short of the shelf's right edge, so the corner covers no
-- row and no scrollbar. The tab strip above keeps the whole width.
HubShelf.CORNER = 18
local function cornerW()
  local W = NS.Window
  if not (isTable(W) and isFn(W.cornerOn)) then return 0 end
  local ok, on = pcall(W.cornerOn)
  return (ok and on == "shelf") and HubShelf.CORNER or 0
end
HubShelf.cornerW = cornerW

-- the shown body in its box: under the strip and the "Showing" band, w x h; laid out when that changed. -> shown
local function placeBody(o, key, showH, h)
  local B, r = HubShelf.bodyOf(key), o.bodies[key]
  if not (B and r and r.frame) or r.failed then return false end
  local box = o.bodyBox
  local bw = max(1, o.w - cornerW())
  call(box, "ClearAllPoints")
  call(box, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -(o.stripH + showH))
  call(box, "SetSize", bw, h)
  call(box, "Show")
  if r.w ~= bw or r.h ~= h then
    call(r.frame, "ClearAllPoints")
    call(r.frame, "SetPoint", "TOPLEFT", box, "TOPLEFT", 0, 0)
    call(r.frame, "SetSize", bw, h)
    if isFn(B.layout) then
      local ok, err = pcall(B.layout, r.frame, bw, h)
      if not ok then bodyFail(o, key, "layout", err) return false end
    end
    r.w, r.h, r.fresh = bw, h, true
    o.view.bodyLayouts = (o.view.bodyLayouts or 0) + 1
  end
  if not r.shown then r.shown, r.fresh = true, true end
  call(r.frame, "Show")
  o.view.bodyBox = { y = o.stripH + showH, w = bw, h = h }
  return true
end

-- one paint of the shown body, and whether its sliced job still runs (busy). -> painted
local function paintBody(o, key, env, model)
  local B, r = HubShelf.bodyOf(key), o.bodies[key]
  if not (B and r and r.frame and r.shown) then return false end
  local ctx = ctxOf(o, env)
  ctx.model = model                                  -- (M1-226) the model this repaint built (nil: the body reads its own)
  r.fresh = false
  local ok, err = pcall(B.paint, r.frame, ctx)
  if not ok then bodyFail(o, key, "paint", err) return false end
  o.view.bodyPaints = (o.view.bodyPaints or 0) + 1
  local busy = false
  if isFn(B.busy) then
    local okB, b = pcall(B.busy, ctx)
    if not okB then bodyFail(o, key, "busy", b) return false end
    busy = b == true
  end
  o.bodyBusy = busy
  return true
end

-- a body shown anew (after a fold, a resize) is painted; one that fails leaves the table (a whole paint)
local function settleBody(o)
  local key = o.shownBody
  local r = key and o.bodies[key] or nil
  if not (r and r.shown and r.fresh) then return end
  if not paintBody(o, key, o.env) then HubShelf.paint(o.frame, nil, o.env) return end
  if o.model and HubShelf.afterBodyPaint then HubShelf.afterBodyPaint(o, o.model) end
end

-- A busy body (its sliced job still runs) is painted once a frame, as the shelf's own reading is stepped once a
-- frame: the shelf's own OnUpdate, no second ticker. The WHOLE shelf repaints only when the body's count changes
-- (its tab's label) and once when the job is done.
local function bodyTick(o)
  local key = o.shownBody
  local r = key and o.bodies[key] or nil
  if not (r and r.shown and not r.failed) then o.bodyBusy = false return end
  o.env = hostEnv(o)
  if not paintBody(o, key, o.env) then repaint(o) return end
  o.view.bodyTicks = (o.view.bodyTicks or 0) + 1
  if bodyCount(o, key) ~= r.n or not o.bodyBusy then repaint(o) end
end

-- A press on one of a body's rows: the same path as a table row's, by the body's own tab (a Monsters row is picked:
-- its dots on the map, its page at the side; a row of another tab opens its page through row.link). frame: the frame
-- the body's build returned. part: "row" (default) | "name". -> true when the press did something
function HubShelf.pickFromBody(frame, row, part)
  local own = bodyOwner[frame]
  if not own then return false end
  local ok, res = pcall(HubShelf.pressAs, own.o, row, part, own.key)
  if not ok then caught("a shelf row", res) return false end
  return res == true
end

-- is that row the one open at the side / picked on the map (the look a table row has while picked)?
function HubShelf.isPickedInBody(frame, row)
  local own = bodyOwner[frame]
  return own ~= nil and HubShelf.isPicked(own.o, row) == true
end

-- (M1-088) a body's own job changed what its search shows (the Monsters tab's kinds read): one repaint of the shelf,
-- when that body is the one shown (its tab's "matches / all" follows)
function HubShelf.bodyChanged(frame, pressed)
  local own = bodyOwner[frame]
  if not (own and own.o.shownBody == own.key) then return false end
  if pressed then HubShelf.dropEvery("a search action") end
  repaint(own.o)
  return true
end

HubShelf.bodyTick, HubShelf.bodyCountOf, HubShelf.bodyHide, HubShelf.bodyPlace, HubShelf.bodySettle = bodyTick, bodyCount, hideBody, placeBody, settleBody

---------------------------------------------------------------------------------------------------------------
-- (M1-088, 2026-12-15; notes/hub-tab-search.md) A search box of each tab's own. The owner in game: "Search bar is
-- needed for monsters tab as well as any tab it would be useful. Not connected to the main search bar". ONE small edit
-- box of the shelf's (one per shelf frame, made the first time a tab that has it shows), in the strip the tab already
-- has, at its right end: the chips band (the take tab's status chips), the tabs (a plain table), a body's own
-- bar or head (HubShelfBodies' findSpot). It costs no row. Each tab keeps its own text for the session (a zone change
-- keeps it). The text is NOT the bar's search (separate state; nothing of HubBar or HubSuggest hears it).
-- The keyboard (CLAUDE.md, typing_mock): SetAutoFocus(false); it takes the keyboard only when the player clicks it.
-- Typing repaints the shelf (once a frame at most: the keys of one frame are one repaint, in the shelf's OnUpdate);
-- that repaint never rebuilds, hides, re-anchors or rewrites the box: it is moved only when its spot changes (a tab of
-- another strip, a resize, the "Showing" band), written only when the TAB changes. Escape and Enter give the keyboard
-- back (Escape keeps the text: the "x" clears it); a press of the shelf's own (a tab, a row, a chip, "More", the fold,
-- "show all") gives it back; a click anywhere else gives it back where the client sends GLOBAL_MOUSE_DOWN (a probe:
-- HubShelf.findLog.mouse); the box hidden (its own Hide or any parent's: OnHide) gives it back, and a box that is not
-- visible refuses it (OnEditFocusGained), so a hidden box can never hold the keyboard.
---------------------------------------------------------------------------------------------------------------
HubShelf.FIND = { w = 130, h = 16, right = 8, gap = 8, glass = 9, textL = 18, textR = 16, x = 14, size = 11,
  letters = 40, level = 40 }
HubShelf.FIND_HINT = "Search this tab"
-- (review of M1-088 M2) a tab whose search covers less than the whole tab says so on the box: the Professions tab
-- narrows the profession open (its icons pick which one)
HubShelf.FIND_HINTS = { prof = "Search this profession" }
HubShelf.FIND_CLEAR = "clear"
HubShelf.FIND_X = "x"
HubShelf.finds = HubShelf.finds or {}             -- tabKey -> the text typed (the session's)
HubShelf.findLog = { keys = 0, repaints = 0, anchors = 0, writes = 0, drops = 0, shows = 0, hides = 0, refused = 0,
  mouse = "not asked yet" }

local function findTabs() local D = data() return isTable(D) and isTable(D.FIND_TABS) and D.FIND_TABS or {} end
function HubShelf.hasFind(tab) return findTabs()[tab] == true end
function HubShelf.findOf(tab)
  local t = HubShelf.finds[tab]
  if type(t) ~= "string" then return nil end
  local D = data()
  if D and isFn(D.needle) and not D.needle(t) then return nil end
  return t
end

local function boxHasKeys(fd)
  if not fd then return false end
  local ok, has = call(fd.box, "HasFocus")
  return ok and has == true
end

-- the keyboard given back (a press of ours, the tab changed, the shelf folded or closed): ClearFocus, nothing else
local function dropFind(o, why)
  local fd = o and o.find
  if boxHasKeys(fd) then
    call(fd.box, "ClearFocus")
    HubShelf.findLog.drops = HubShelf.findLog.drops + 1
    HubShelf.findLog.dropWhy = why
  end
end
HubShelf.dropFind = dropFind

-- (review of M1-088 H2, 2026-12-15) ways the keyboard comes back that need no GLOBAL_MOUSE_DOWN (it may never come):
--  1. a mouse-down on a frame of OURS that takes the mouse without being the shelf's (the map's canvas, the cards, the
--     bar, the side) and on the game world (WorldFrame): a hook (HookScript only: the hard rules), made once, the first
--     time a box takes the keyboard;
--  2. each frame while a box has the keyboard: a mouse button held down (the game's IsMouseButtonDown) while the
--     pointer is not over the box: a click anywhere, as far as the client tells;
--  3. combat (InCombatLockdown: the keys are the fight's), the character moving (IsPlayerMoving, where the client has
--     it: a probe), and the last resort: no key for HubShelf.FIND_IDLE seconds (counted from the shelf's own frame ticks).
-- findLog.mouseSeen counts the GLOBAL_MOUSE_DOWN events that ARRIVED (findLog.mouse only says it was asked for);
-- HubShelf.findReport() is the one line `/candle hub find` prints.
HubShelf.FIND_IDLE = 8
HubShelf.findLog.mouseSeen = 0
HubShelf.findLog.hooked = 0
local focusedFind                  -- the shared local-search control can also belong to the quest column
local function dropEvery(why)
  if focusedFind then dropFind(focusedFind, why) end
  for _, o in pairs(objs) do dropFind(o, why) end
end
HubShelf.dropEvery = dropEvery
local hookedOn = setmetatable({}, { __mode = "k" })
local function hookDown(f, why)
  if not isTable(f) or hookedOn[f] or not isFn(f.HookScript) then return end
  local ok = pcall(f.HookScript, f, "OnMouseDown", function() dropEvery(why) end)
  if ok then hookedOn[f] = true HubShelf.findLog.hooked = HubShelf.findLog.hooked + 1 end
end
function HubShelf.hookClicks()
  local W = NS.Window
  local w = isTable(W) and isFn(W.built) and W.built() or nil
  if isTable(w) then
    if isTable(w.map) then hookDown(w.map.canvas, "a click on the map") end
    local slots = isTable(w.hub) and w.hub.slots or {}
    for _, k in ipairs({ "cards", "bar", "side", "mapTools", "shelf" }) do
      local r = slots[k]
      if isTable(r) then hookDown(r.frame, "a click on the " .. k) end
    end
  end
  hookDown(rawget(_G, "WorldFrame"), "a click in the world")
end
-- one frame's look while a box has the keyboard (the shelf's OnUpdate)
local function guardFind(o, elapsed)
  local fd = o.find
  if not boxHasKeys(fd) then
    if fd then fd.idle = 0 end
    return
  end
  fd.idle = (fd.idle or 0) + (tonumber(elapsed) or 0)
  local down = rawget(_G, "IsMouseButtonDown")
  if isFn(down) then
    local okL, l = pcall(down, "LeftButton")
    local okR, r = pcall(down, "RightButton")
    if (okL and l) or (okR and r) then
      local okO, over = call(fd.box, "IsMouseOver")
      if not (okO and over == true) then dropFind(o, "a mouse button down outside the box") return end
    end
  end
  local combat = rawget(_G, "InCombatLockdown")
  if isFn(combat) then
    local okC, c = pcall(combat)
    if okC and c == true then dropFind(o, "combat began") return end
  end
  local moving = rawget(_G, "IsPlayerMoving")
  if isFn(moving) then
    local okM, m = pcall(moving)
    if okM and m == true then dropFind(o, "the character moved") return end
  end
  if fd.idle >= HubShelf.FIND_IDLE then dropFind(o, "no key for " .. HubShelf.FIND_IDLE .. " seconds") end
end
HubShelf.guardFind = guardFind

function HubShelf.findReport()
  local L = HubShelf.findLog
  return ("tab search: GLOBAL_MOUSE_DOWN %s, arrived %d time(s)%s; hooks %d; keyboard given back %d time(s), last: %s")
    :format(tostring(L.mouse or "never asked"), L.mouseSeen or 0, (L.mouseSeen or 0) == 0 and " (never seen)" or "",
      L.hooked or 0, L.drops or 0, tostring(L.dropWhy or "none"))
end

-- a click anywhere (the client's GLOBAL_MOUSE_DOWN, asked only while the box has the keyboard): not on the box itself
-- -> the keyboard back. A client that does not know the event: said in findLog.mouse; the presses of ours still give it.
local function listenMouse(fd, on)
  local b = fd.box
  if on then
    local ok, err = call(b, "RegisterEvent", "GLOBAL_MOUSE_DOWN")
    if ok then HubShelf.findLog.mouse = "GLOBAL_MOUSE_DOWN"
    else HubShelf.findLog.mouse = "GLOBAL_MOUSE_DOWN refused: " .. tostring(err) end
  else
    call(b, "UnregisterEvent", "GLOBAL_MOUSE_DOWN")
  end
end

-- The tab and quest log use the same control and keyboard guards. A separate owner supplies its own change and
-- clear callbacks and never writes the tab queries.
function HubShelf.findWidget(o, changed, clear, parent)
  if o.find then return o.find end
  if not isFn(CreateFrame) then return nil end
  local okB, b = pcall(CreateFrame, "EditBox", nil, parent or o.frame)
  if not okB or not isTable(b) then return nil end
  o.made = (o.made or 0) + 1
  local Sk, C, Z = K(), K().C, HubShelf.FIND
  local fd = { box = b, shown = false }
  call(b, "SetAutoFocus", false)                     -- never the keyboard on open
  call(b, "SetMaxLetters", Z.letters)
  call(b, "SetSize", Z.w, Z.h)
  call(b, "SetTextInsets", Z.textL, Z.textR, 0, 0)
  call(b, "EnableMouse", true)
  Sk.font(b, "small", Z.size)
  call(b, "SetTextColor", C.hubText[1], C.hubText[2], C.hubText[3], 1)
  fd.bg = Sk.rect(b, C.hubWell, "BACKGROUND", 1)
  call(fd.bg, "SetAllPoints", b)
  fd.edge = Sk.edge(b, C.hubLine, "BORDER", 1)
  -- the magnifier: the bar's own ring (HubBar.GLASS, our art) and a two-square handle, at a fixed place in the box
  local HB = NS.HubBar
  fd.glass = b:CreateTexture(nil, "ARTWORK")
  call(fd.glass, "SetTexture", (isTable(HB) and type(HB.GLASS) == "string") and HB.GLASS or "Interface\\AddOns\\KoboldsCandle\\Art\\pin_ring.tga")
  call(fd.glass, "SetVertexColor", C.hubDim[1], C.hubDim[2], C.hubDim[3], 1)
  call(fd.glass, "SetSize", Z.glass, Z.glass)
  call(fd.glass, "SetPoint", "LEFT", b, "LEFT", 4, 1)
  fd.handle = {}
  for i = 1, 2 do
    local t = Sk.rect(b, C.hubDim, "ARTWORK")
    call(t, "SetSize", 2, 2)
    call(t, "SetPoint", "TOPLEFT", fd.glass, "BOTTOMRIGHT", i - 3, 2 - i)
    fd.handle[i] = t
  end
  -- the dim words while empty, from the text's inset to the "x"'s place (cut by the game, never placed by a width)
  fd.hint = Sk.text(b, "small", C.hubDim, "ARTWORK")
  Sk.font(fd.hint, "small", Z.size)
  call(fd.hint, "SetText", HubShelf.FIND_HINT)
  call(fd.hint, "SetPoint", "LEFT", b, "LEFT", Z.textL, 0)
  call(fd.hint, "SetPoint", "RIGHT", b, "RIGHT", -4, 0)
  -- the "x": one press empties the box (and gives the keyboard back); shown only while it holds text
  fd.x = CreateFrame("Button", nil, b)
  o.made = o.made + 1
  call(fd.x, "SetSize", Z.x, Z.x)
  call(fd.x, "SetPoint", "RIGHT", b, "RIGHT", -1, 0)
  fd.xFs = Sk.text(fd.x, "small", C.hubDim)
  Sk.font(fd.xFs, "small", Z.size)
  call(fd.xFs, "SetText", HubShelf.FIND_X)
  call(fd.xFs, "SetPoint", "CENTER", fd.x, "CENTER", 0, 1)
  call(fd.x, "EnableMouse", true)
  if isFn(fd.x.RegisterForClicks) then pcall(fd.x.RegisterForClicks, fd.x, "LeftButtonUp") end
  call(fd.x, "Hide")
  local function shownText(t)
    local has = type(t) == "string" and t ~= ""
    call(fd.hint, has and "Hide" or "Show")
    call(fd.x, has and "Show" or "Hide")
  end
  fd.shownText = shownText
  if isFn(fd.x.SetScript) then
    fd.x:SetScript("OnClick", function(_, button)
      if button ~= nil and button ~= "LeftButton" then return end
      local ok, err = pcall(clear or HubShelf.clearFind, o.frame)
      if not ok then caught("the tab's search box (x)", err) end
    end)
    fd.x:SetScript("OnEnter", function() Sk.ink(fd.xFs, C.hubGold) end)
    fd.x:SetScript("OnLeave", function() Sk.ink(fd.xFs, C.hubDim) end)
  end
  if isFn(b.SetScript) then
    b:SetScript("OnTextChanged", function(me, user)
      local ok, t = call(me, "GetText")
      t = (ok and type(t) == "string") and t or ""
      shownText(t)
      if user == false then return end                 -- our own SetText (the tab changed): nothing to narrow
      fd.idle = 0
      if changed then changed(t) return end
      if not fd.tab then return end
      HubShelf.finds[fd.tab] = t
      o.findRevision = (o.findRevision or 0) + 1
      HubShelf.findLog.keys = HubShelf.findLog.keys + 1
      o.findDue = true                                 -- one repaint, next frame, for every key of this frame
    end)
    b:SetScript("OnEscapePressed", function(me) call(me, "ClearFocus") end)
    b:SetScript("OnEnterPressed", function(me) call(me, "ClearFocus") end)
    b:SetScript("OnEditFocusGained", function(me)
      -- a box that is not visible never keeps the keyboard (the worst bug here: keys swallowed by a hidden box)
      local okV, vis = call(me, "IsVisible")
      if okV and vis == false then
        HubShelf.findLog.refused = HubShelf.findLog.refused + 1
        call(me, "ClearFocus")
        return
      end
      focusedFind = o
      Sk.edgeColour(fd.edge, C.hubGold)
      fd.idle = 0
      listenMouse(fd, true)
      pcall(HubShelf.hookClicks)
    end)
    b:SetScript("OnEditFocusLost", function()
      if focusedFind == o then focusedFind = nil end
      Sk.edgeColour(fd.edge, C.hubLine)
      listenMouse(fd, false)
    end)
    b:SetScript("OnHide", function(me) call(me, "ClearFocus") end)
    b:SetScript("OnEvent", function(me, ev)
      if ev ~= "GLOBAL_MOUSE_DOWN" then return end
      HubShelf.findLog.mouseSeen = (HubShelf.findLog.mouseSeen or 0) + 1
      local okO, over = call(me, "IsMouseOver")
      if okO and over == true then return end
      HubShelf.findLog.drops = HubShelf.findLog.drops + 1
      HubShelf.findLog.dropWhy = "a click elsewhere"
      call(me, "ClearFocus")
    end)
  end
  call(b, "Hide")
  o.find = fd
  return fd
end

-- (M1-088) where a body's strip is: its findSpot(frame) -> y, h, listY (from the body's top: the strip the box sits
-- in, and where its list's first row is), else its top 22 and the list under it. -> { y, h, listY } from the shelf's top
HubShelf.FIND_SPOT = { y = 0, h = 22, listY = 26 }
function HubShelf.bodyFindSpot(o, key, top)
  local d = HubShelf.FIND_SPOT
  local y, h, listY = d.y, d.h, d.listY
  local B, r = HubShelf.bodyOf(key), o.bodies[key]
  if B and isFn(B.findSpot) and r and r.frame then
    local ok, a, b, c, x = pcall(B.findSpot, r.frame)
    if ok and type(a) == "number" and type(b) == "number" then
      y, h, listY = a, b, type(c) == "number" and c or (a + b + 2)
      if type(x) == "number" then return { y = top + y, h = h, listY = top + listY, x = x } end
    elseif not ok then caught("the tab \"" .. tostring(key) .. "\" under the map (its own drawing, findSpot)", a) end
  end
  return { y = top + y, h = h, listY = top + listY }
end

-- the box in its spot ({ y, h }: the strip it sits in, from the shelf's top), or hidden (nil). Moved only when the
-- spot changed; its text written only when the tab changed (the box then has no keyboard)
function HubShelf.placeFind(o, spot)
  local fd = o.find
  local v = o.view
  if not (spot and o.model) then
    if fd and fd.shown then
      dropFind(o, "hidden")
      call(fd.box, "Hide")
      fd.shown = false
      HubShelf.findLog.hides = HubShelf.findLog.hides + 1
    end
    v.find = { shown = false, tab = o.model and o.model.tab or nil }
    return
  end
  fd = fd or HubShelf.findWidget(o)
  if not fd then v.find = { shown = false } return end
  local Z = HubShelf.FIND
  local tab = o.model.tab
  local x = spot.x or (o.w - Z.w - Z.right)            -- a body may name its own x (the Items tab's foot: the left)
  local y = spot.y + floor((spot.h - Z.h) / 2)
  local at = x .. ":" .. y
  if fd.at ~= at then
    fd.at = at
    call(fd.box, "ClearAllPoints")
    call(fd.box, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", x, -y)
    local okL, lv = call(o.frame, "GetFrameLevel")
    if okL and type(lv) == "number" then call(fd.box, "SetFrameLevel", lv + Z.level) end
    HubShelf.findLog.anchors = HubShelf.findLog.anchors + 1
  end
  if fd.tab ~= tab then
    dropFind(o, "another tab")
    fd.tab = tab
    local want = HubShelf.finds[tab] or ""
    local okT, cur = call(fd.box, "GetText")
    if not okT or cur ~= want then
      call(fd.box, "SetText", want)
      HubShelf.findLog.writes = HubShelf.findLog.writes + 1
    end
    call(fd.hint, "SetText", HubShelf.FIND_HINTS[tab] or HubShelf.FIND_HINT)
    fd.shownText(want)
  end
  if not fd.shown then
    fd.shown = true
    call(fd.box, "Show")
    HubShelf.findLog.shows = HubShelf.findLog.shows + 1
  end
  v.find = { shown = true, tab = tab, text = HubShelf.finds[tab] or "", x = x, y = y, w = Z.w, h = Z.h, box = fd.box,
    xButton = fd.x, hint = fd.hint, spot = spot }
end

-- "x" / "clear": the tab's text emptied, the keyboard given back, the list whole again (one repaint)
function HubShelf.clearFind(frame)
  local o = objs[frame]
  if not o then return false end
  local fd = o.find
  local tab = (fd and fd.tab) or (o.model and o.model.tab)
  dropEvery("cleared")
  local had = HubShelf.finds[tab] ~= nil and HubShelf.finds[tab] ~= ""
  HubShelf.finds[tab] = nil
  if had then o.findRevision = (o.findRevision or 0) + 1 end
  if fd then
    local okT, cur = call(fd.box, "GetText")
    if okT and cur ~= "" then call(fd.box, "SetText", "") HubShelf.findLog.writes = HubShelf.findLog.writes + 1 end
    fd.shownText("")
  end
  said(o, "clear search " .. tostring(tab))
  if had then dirty(o) end
  return had
end

-- the line in the list's place when nothing matches: 'Nothing here matches "wolf".' and a gold "clear" hung from the
-- sentence's own right edge. y: where the list's first row is (from the shelf's top); nil hides it
local function nothingWidget(o)
  if o.nothing then return o.nothing end
  local Sk, C = K(), K().C
  local f = make(o, "Frame", o.frame)
  local w = { frame = f }
  w.bg = Sk.rect(f, C.hubWin, "BACKGROUND")
  call(w.bg, "SetAllPoints", f)
  w.fs = Sk.text(f, HubShelf.ROLE.cell, C.hubDim)
  call(w.fs, "SetPoint", "LEFT", f, "LEFT", HubShelf.SIZE.startX + 2, 0)
  w.clear, w.clearFs = Sk.link(f, HubShelf.ROLE.cell, C.hubGold, function(_, button)
    if button ~= nil and button ~= "LeftButton" then return end
    HubShelf.clearFind(o.frame)
  end)
  o.made = o.made + 1
  call(w.clearFs, "SetText", HubShelf.FIND_CLEAR)
  call(w.clearFs, "SetPoint", "LEFT", w.fs, "RIGHT", 10, 0)
  call(f, "Hide")
  o.nothing = w
  return w
end
function HubShelf.placeNothing(o, y, text)
  local w = o.nothing
  if not (y and text) then
    if w then call(w.frame, "Hide") end
    o.view.nothing = nil
    return
  end
  w = nothingWidget(o)
  local D = data() or {}
  local words = ((D.EMPTY and D.EMPTY.find) or "Nothing here matches \"%s\"."):format((tostring(text):gsub("|", "||")))
  call(w.fs, "SetText", words)
  call(w.frame, "ClearAllPoints")
  call(w.frame, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -y)
  call(w.frame, "SetSize", o.w - 10, HubShelf.SIZE.row)
  local okL, lv = call(o.frame, "GetFrameLevel")
  if okL and type(lv) == "number" then call(w.frame, "SetFrameLevel", lv + HubShelf.FIND.level - 1) end
  call(w.frame, "Show")
  o.view.nothing = { text = words, y = y, frame = w.frame, clear = w.clear, fs = w.fs }
end

function HubShelf.build(parent, host)
  local Sk = K()
  local C = Sk.C
  local o = { host = host, made = 0, tabs = {}, lists = {}, view = { tabs = {}, repaints = 0 }, w = 788, h = 262,
    waiting = false, worked = false, since = 0, work = nil, bodies = {}, ctx = {}, bodyBusy = false }
  local f = make(o, "Frame", parent)
  o.frame = f
  objs[f] = o
  call(f, "SetPoint", "TOPLEFT", parent, "TOPLEFT", 0, 0)
  call(f, "SetSize", o.w, o.h)
  -- the tab strip: its band and the thin rule under it
  o.strip = make(o, "Frame", f)
  call(o.strip, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  local A = Sk.HUB_ALPHA or {}
  o.stripBg = Sk.rect(o.strip, C.hubShade, "BACKGROUND", nil, A.hubShade)
  call(o.stripBg, "SetAllPoints", o.strip)
  o.stripRule = Sk.rect(o.strip, C.hubLine2, "BORDER")
  call(o.stripRule, "SetPoint", "BOTTOMLEFT", o.strip, "BOTTOMLEFT", 0, 0)
  call(o.stripRule, "SetPoint", "BOTTOMRIGHT", o.strip, "BOTTOMRIGHT", 0, 0)
  call(o.stripRule, "SetHeight", 1)
  if NS.Pins and isFn(NS.Pins.onChange) then NS.Pins.onChange(function() dirty(o) end) end
  o.show = HubShelf.showWidget(o)
  -- the model's note ("+465 world drops"): one quiet line at the foot of the list
  o.noteFs = Sk.text(f, HubShelf.ROLE.note, C.hubDim)
  call(o.noteFs, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", HubShelf.SIZE.startX, 3)
  call(o.noteFs, "Hide")
  if isFn(f.SetScript) then
    f:SetScript("OnUpdate", function(_, elapsed)
      if o.waiting then
        local ok, err = pcall(pump, o, elapsed)
        if not ok then caught("the shelf's reading", err) o.waiting = false end
      end
      if o.bodyBusy then                               -- a tab's own body whose sliced job still runs
        local ok, err = pcall(HubShelf.bodyTick, o)
        if not ok then caught("the shelf's own body", err) o.bodyBusy = false end
      end
      if o.marksDue then                               -- (review M3) the map's marks follow the shelf's groups
        o.marksDue = false
        local ok, err = pcall(HubShelf.marksAgain)
        if not ok then caught("the map's marks after a group changed", err) end
      end
      if o.find then                                   -- (review H2) the keyboard back with no event needed
        local ok, err = pcall(guardFind, o, elapsed)
        if not ok then caught("the tab's search box (guard)", err) end
      end
      if o.findDue then                                -- (M1-088) the keys typed this frame: ONE repaint
        o.findDue = false
        HubShelf.findLog.repaints = HubShelf.findLog.repaints + 1
        local ok, err = pcall(dirty, o)
        if not ok then caught("the tab's search box", err) end
      end
    end)
  end
  call(f, "Show")
  -- (M1-236) the small face taken late: the tabs, the chips, the measured columns and every row were laid out with
  -- the fall back's widths. A shelf that was painted paints ITSELF again in full, with the env it was last given
  -- (its host may never do it: a box of its own has no window behind it). Registered before any of its lists is
  -- made, so each list lays itself out after its columns have their new widths (listFor).
  -- (M1-243) the quest colours changed in Settings ("Name colour", "Level colour"): a shelf that was painted paints
  -- itself again with the env it was last given, so its quests' names and levels take the new colours at once. The
  -- other switches of HubCardsData are the quest column's alone: nothing here for them.
  local CD = NS.HubCardsData
  if isTable(CD) and isFn(CD.onShow) then
    CD.onShow(function(what)
      if (what == "nameColour" or what == "levelColour") and o.model then
        HubShelf.recoloured = (HubShelf.recoloured or 0) + 1
        HubShelf.paint(f, nil, o.env)
      end
    end)
  end
  if isFn(Sk.onSmallFace) then
    Sk.onSmallFace(function() if o.model then HubShelf.paint(f, nil, o.env) end end)
    -- "More"'s open list is a popup, not painted by the window: its rows again LAST, when the tabs have their places
    Sk.onSmallFace(function() if o.view.moreOpen then HubShelf.pressMore(f, true) end end, true)
  end
  return f
end

-- a tab of the pool: its button, its ONE text (label and count), the chosen tab's gold line
local function tabWidget(o, i)
  local t = o.tabs[i]
  if t then return t end
  local Sk = K()
  local b = make(o, "Button", o.strip)
  t = { b = b }
  t.fs = Sk.text(b, HubShelf.ROLE.tab, Sk.C.hubDim)
  Sk.font(t.fs, HubShelf.ROLE.tab, HubShelf.TAB_SIZE)
  call(t.fs, "SetPoint", "LEFT", b, "LEFT", HubShelf.SIZE.padX, 0)
  t.line = Sk.rect(b, Sk.C.hubGold, "ARTWORK")
  call(t.line, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(t.line, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  call(t.line, "SetHeight", HubShelf.SIZE.line)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function()
      if not t.key then return end
      local ok, err = pcall(HubShelf.pressTab, o.frame, t.key)
      if not ok then caught("a shelf tab", err) end
    end)
  end
  o.tabs[i] = t
  return t
end

function HubShelf.pressTab(frame, key)
  local o = objs[frame]
  if not o or type(key) ~= "string" then return false end
  local H = hub()
  if not (H and isFn(H.setTab)) then return false end
  said(o, "tab " .. key)
  dropEvery("a tab")                                     -- switching tab gives either field's keyboard back
  -- (M1-238) a shelf put away has no tab to press; it comes back by its switch on the top bar alone (or lent to a
  -- giver's quests): a tab chosen by code while it is away changes the tab and leaves it away
  local was = isFn(H.tab) and H.tab() or nil
  -- the data is told which tab the player chose (S26: a dungeon's Bosses tab is picked on entering, and the tab
  -- the player had comes back on leaving)
  do local D = NS.HubShelfData if isTable(D) and isFn(D.chose) then pcall(D.chose, key) end end
  H.setTab(key)
  -- the hub marks the shelf dirty through the window's host; with no host handed to the hub, paint here
  local hh = isFn(H.host) and H.host() or nil
  if (was ~= key or (o.model and o.model.tab ~= key)) and not (isTable(hh) and isFn(hh.dirty)) then
    HubShelf.paint(frame)
  elseif was == key and o.model and o.model.tab ~= key and isTable(hh) and isFn(hh.dirty) then
    hh.dirty("shelf")
  end
  return true
end

-- (S11 review SF2) The tab strip is ONE line, always (hub-a-spec line 23; the owner's wider face wrapped it at the
-- mock-up's own size, and a narrow shelf lost a row of the list to a second line). Each tab's text is the client's
-- measure; the gaps narrow from SIZE.padX down to SIZE.padMin first; what still does not fit goes behind the strip's
-- own "More" button at its right end (a popup through NS.Window.popup listing those tabs, each its own box). The tab
-- chosen is always on the strip: it takes the place of the last one that fits.
HubShelf.MORE = "More"
-- the small down arrow after "More": three rects 5, 3 and 1 long, anchored to the word's own right end (no sign a
-- font may lack: neither the small face nor Arial Narrow's twin has the triangle U+25BE that was written here)
HubShelf.MORE_ARROW = { gap = 4, w = 5 }
local function moreWidth(more, pad)
  local A = HubShelf.MORE_ARROW
  return floor(K().textWidth(more.fs, HubShelf.ROLE.tab) + 0.5) + A.gap + A.w + 2 * pad
end
local function moreWidget(o)
  if o.more then return o.more end
  local Sk, C = K(), K().C
  local b = make(o, "Button", o.strip)
  local m = { b = b }
  m.fs = Sk.text(b, HubShelf.ROLE.tab, C.hubDim)
  Sk.font(m.fs, HubShelf.ROLE.tab, HubShelf.TAB_SIZE)
  call(m.fs, "SetText", HubShelf.MORE)
  m.arrow = {}
  for i = 1, 3 do
    local t = Sk.rect(b, C.hubDim, "ARTWORK")
    call(t, "SetSize", HubShelf.MORE_ARROW.w - 2 * (i - 1), 1)
    call(t, "SetPoint", "TOPLEFT", m.fs, "RIGHT", HubShelf.MORE_ARROW.gap + (i - 1), 2 - i)
    m.arrow[i] = t
  end
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function()
      local ok, err = pcall(HubShelf.pressMore, o.frame)
      if not ok then caught("the shelf's More", err) end
    end)
  end
  o.more = m
  return m
end

local function paintTabs(o, m, findOnStrip)
  local Sk, Z, C = K(), HubShelf.SIZE, K().C
  local tabs = isTable(m.tabs) and m.tabs or {}
  local right = o.w - HubShelf.STRIP_R                     -- to the strip's right end (M1-238: no fold arrows there)
  if findOnStrip then right = right - o.findW end
  local avail = max(1, right - Z.startX)
  local rec = {}
  -- each tab's text and its measure
  local sum = 0
  for i, td in ipairs(tabs) do
    local t = tabWidget(o, i)
    t.key = td.key
    local text = tostring(td.label or td.key or "")
    -- the count: the tab's own body's when it gives one (Bodies), else the data's
    local n = td.n
    -- (M1-088) the shown tab's search, for its body's count: "matches / total" while one is on
    o.ctx.find = (td.key == m.tab) and HubShelf.findOf(td.key) or nil
    local bn, bof, ownMessage = HubShelf.bodyCountOf(o, td.key)
    if bn ~= nil or ownMessage then n = bn end
    if o.bodies[td.key] then o.bodies[td.key].n, o.bodies[td.key].of = bn, bof end
    if type(bn) == "number" and type(bof) == "number" then text = text .. " " .. tostring(bn) .. "/" .. tostring(bof)
    elseif bn == nil and isTable(td.found) then text = text .. " " .. tostring(td.found.n) .. "/" .. tostring(td.found.of)
    elseif td.key ~= "take" and type(n) == "number" then text = text .. " " .. tostring(n) end
    call(t.fs, "SetText", text)
    local tw, how = Sk.textWidth(t.fs, HubShelf.ROLE.tab)
    t.text, t.tw, t.how = text, floor(tw + 0.5), how
    sum = sum + t.tw
  end
  o.ctx.find = HubShelf.findOf(m.tab)
  local n = #tabs
  local pad = Z.padX
  -- Keep a clear gap between All quests and neighbouring tab counts. Overflow goes under More.
  -- (M1-236: the least gaps are one less a side than under Arial Narrow, 8 for 9 and 4 for 5: the small face is
  -- wider in its lowercase and its digits, and at 940 x 560 a tab went behind More that had its place before.)
  local padMin = m.views and max(Z.viewsPadMin, Z.padMin) or Z.padMin
  if n > 0 and sum + 2 * pad * n > avail then pad = max(padMin, floor((avail - sum) / (2 * n))) end
  local function wOf(i) return o.tabs[i].tw + 2 * pad end
  -- which tabs show: all when they fit, else the first that fit beside "More", the chosen one always among them
  local shownIdx, hidden = {}, {}
  local total = 0
  for i = 1, n do total = total + wOf(i) end
  local more = nil
  if total <= avail then
    for i = 1, n do shownIdx[#shownIdx + 1] = i end
  else
    more = moreWidget(o)
    local mw = moreWidth(more, pad)
    local room = avail - mw
    local chosenI = nil
    for i = 1, n do if tabs[i].key == m.tab then chosenI = i end end
    local used = 0
    for i = 1, n do
      if used + wOf(i) <= room then shownIdx[#shownIdx + 1] = i used = used + wOf(i) else break end
    end
    local inStrip = {}
    for _, i in ipairs(shownIdx) do inStrip[i] = true end
    if chosenI and not inStrip[chosenI] then
      while #shownIdx > 0 and used + wOf(chosenI) > room do
        local last = table.remove(shownIdx)
        inStrip[last] = nil
        used = used - wOf(last)
      end
      shownIdx[#shownIdx + 1] = chosenI
      inStrip[chosenI] = true
    end
    for i = 1, n do if not inStrip[i] then hidden[#hidden + 1] = i end end
  end
  local x = Z.startX
  local on = {}
  for _, i in ipairs(shownIdx) do
    local t, td = o.tabs[i], tabs[i]
    local w = wOf(i)
    call(t.fs, "ClearAllPoints")
    call(t.fs, "SetPoint", "LEFT", t.b, "LEFT", pad, 0)
    call(t.b, "ClearAllPoints")
    call(t.b, "SetPoint", "TOPLEFT", o.strip, "TOPLEFT", x, 0)
    call(t.b, "SetSize", w, Z.tabs)
    local chosen = td.key == m.tab
    Sk.ink(t.fs, chosen and C.hubGold or C.hubDim)
    call(t.line, chosen and "Show" or "Hide")
    call(t.b, "Show")
    on[i] = true
    rec[i] = { key = td.key, text = t.text, x = x, y = 0, w = w, h = Z.tabs, line = 1, chosen = chosen or nil,
      textW = t.tw, how = t.how, ready = td.ready, fs = t.fs, shown = true, lineTex = t.line }
    x = x + w
  end
  o.hiddenTabs = {}
  for _, i in ipairs(hidden) do
    local t, td = o.tabs[i], tabs[i]
    call(t.b, "Hide")
    rec[i] = { key = td.key, text = t.text, x = nil, y = 0, w = 0, h = Z.tabs, line = 1, textW = t.tw, how = t.how,
      ready = td.ready, fs = t.fs, shown = false, behindMore = true }
    o.hiddenTabs[#o.hiddenTabs + 1] = { key = td.key, text = t.text }
  end
  if more then
    local mw = moreWidth(more, pad)
    call(more.fs, "ClearAllPoints")
    call(more.fs, "SetPoint", "LEFT", more.b, "LEFT", pad, 0)
    call(more.b, "ClearAllPoints")
    call(more.b, "SetPoint", "TOPLEFT", o.strip, "TOPLEFT", x, 0)
    call(more.b, "SetSize", mw, Z.tabs)
    call(more.b, "Show")
    o.view.more = { x = x, w = mw, n = #hidden, text = HubShelf.MORE }
  else
    if o.more then call(o.more.b, "Hide") end
    o.view.more = nil
    if o.morePop then call(o.morePop.frame, "Hide") end
  end
  for i = #tabs + 1, #o.tabs do call(o.tabs[i].b, "Hide") o.tabs[i].key = nil end
  o.stripH = Z.tabs
  call(o.strip, "SetSize", o.w, o.stripH)
  o.view.tabs, o.view.lines, o.view.stripH, o.view.pad = rec, 1, o.stripH, pad
end

-- (tests) the More popup's record: { frame, rows = { { b, key } } } | nil
function HubShelf._more(frame) local o = objs[frame] return o and o.morePop or nil end
-- "More" itself: { b (its button), fs (the word), arrow (three rects after the word) }, nil before it was needed (tests)
function HubShelf._moreWidget(frame) local o = objs[frame] return o and o.more or nil end

-- "More" pressed: the tabs that did not fit, one box each, in a popup hung under the button (NS.Window.popup; the
-- rows a level above the popup, a HIGHLIGHT each). A row pressed chooses that tab and closes the popup.
HubShelf.MORE_ROW = 26
-- (M1-236) again = true: no press, the OPEN popup's rows laid out again (the small face taken late changed their
-- letters, and the tabs behind More may be others now); nothing when it is shut.
function HubShelf.pressMore(frame, again)
  local o = objs[frame]
  if not (o and o.more and o.hiddenTabs and #o.hiddenTabs > 0) then return false end
  if again then
    local Wn = NS.Window
    if not (o.morePop and isTable(Wn) and isFn(Wn.popupShown) and Wn.popupShown() == o.morePop.frame) then return false end
  else
    dropEvery("More")
  end
  local W = NS.Window
  local Sk, C = K(), K().C
  local p = o.morePop
  if not p then
    local f = make(o, "Frame", o.frame)
    call(f, "Hide")
    p = { frame = f, rows = {} }
    p.bg = Sk.rect(f, C.hubShade, "BACKGROUND")
    call(p.bg, "SetAllPoints", f)
    o.morePop = p
  end
  if not again and isTable(W) and isFn(W.popupShown) and W.popupShown() == p.frame then
    if isFn(W.popupClose) then W.popupClose(p.frame, "asked") end
    return true
  end
  local Z = HubShelf.SIZE
  local wMax = 0
  for i, h in ipairs(o.hiddenTabs) do
    local r = p.rows[i]
    if not r then
      local b = make(o, "Button", p.frame)
      r = { b = b }
      r.fs = Sk.text(b, HubShelf.ROLE.tab, C.hubDim)
      Sk.font(r.fs, HubShelf.ROLE.tab, HubShelf.TAB_SIZE)
      call(r.fs, "SetPoint", "LEFT", b, "LEFT", Z.padX, 0)
      local hl = isFn(b.CreateTexture) and b:CreateTexture(nil, "HIGHLIGHT") or nil
      if hl then call(hl, "SetAllPoints", b) call(hl, "SetColorTexture", 1, 1, 1, 0.08) end
      call(b, "EnableMouse", true)
      if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
      if isFn(b.SetScript) then
        b:SetScript("OnClick", function()
          local key = r.key
          if isTable(W) and isFn(W.popupClose) then W.popupClose(p.frame, "picked") end
          if key then
            local ok, err = pcall(HubShelf.pressTab, o.frame, key)
            if not ok then caught("a shelf tab (More)", err) end
          end
        end)
      end
      p.rows[i] = r
    end
    r.key = h.key
    call(r.fs, "SetText", h.text)
    wMax = max(wMax, floor(Sk.textWidth(r.fs, HubShelf.ROLE.tab) + 0.5) + 2 * Z.padX)
  end
  for i = #o.hiddenTabs + 1, #p.rows do call(p.rows[i].b, "Hide") p.rows[i].key = nil end
  local h = #o.hiddenTabs * HubShelf.MORE_ROW
  local okL, lv = call(p.frame, "GetFrameLevel")
  for i = 1, #o.hiddenTabs do
    local r = p.rows[i]
    call(r.b, "ClearAllPoints")
    call(r.b, "SetPoint", "TOPLEFT", p.frame, "TOPLEFT", 0, -(i - 1) * HubShelf.MORE_ROW)
    call(r.b, "SetSize", wMax, HubShelf.MORE_ROW)
    if okL and type(lv) == "number" then call(r.b, "SetFrameLevel", lv + 1) end
    call(r.b, "Show")
  end
  call(p.frame, "SetSize", wMax, h)
  call(p.frame, "ClearAllPoints")
  call(p.frame, "SetPoint", "TOPRIGHT", o.more.b, "BOTTOMRIGHT", 0, 0)
  if again then return true end                    -- it is the window's popup already: its rows keep their level
  o.view.moreOpen = true
  if isTable(W) and isFn(W.popup) then
    local ok = W.popup(p.frame, function() o.view.moreOpen = false end, "shelfMore")
    -- re-level the rows over the adopted popup
    local okL2, lv2 = call(p.frame, "GetFrameLevel")
    if okL2 and type(lv2) == "number" then for i = 1, #o.hiddenTabs do call(p.rows[i].b, "SetFrameLevel", lv2 + 1) end end
    return ok == true
  end
  call(p.frame, "Show")
  return true
end

-- (M1-088) after a body's paint, with its tab's search on: the label follows the body's own count ("Monsters 5/73";
-- the count asked before the paint was the last paint's), and the "nothing matches" line stands where its list starts
function HubShelf.afterBodyPaint(o, m)
  local key = o.shownBody
  local text = key and HubShelf.findOf(key) or nil
  if not (text and m) then HubShelf.placeNothing(o, nil) return end
  o.ctx.find = text
  local n, of, ownMessage = bodyCount(o, key)
  local r = o.bodies[key]
  if r and (r.n ~= n or r.of ~= of) then paintTabs(o, m) end
  local spot = o.view.find and o.view.find.spot or nil
  if n == 0 and not ownMessage and spot and spot.listY and o.view.bodyShown then HubShelf.placeNothing(o, spot.listY, text)
  else HubShelf.placeNothing(o, nil) end
end

-- A group is one row for sorting. Reattach its captions and lines without changing their order (nearest books first).
local function sortQuests(rows, column, desc)
  local WL = NS.WikiList
  local roots, children
  for i, row in ipairs(rows) do
    if row.wide == "head" then
      if not roots then
        roots, children = {}, {}
        for j = 1, i - 1 do roots[j] = rows[j] end
      end
      children[row] = {}
    end
    if roots then
      local block = children[roots[#roots]]
      if block and row.wide and row.wide ~= "head" then
        block[#block + 1] = row
      else
        roots[#roots + 1] = row
      end
    end
  end
  if not roots then return WL.sorted(rows, column, desc) end
  local ordered = {}
  for _, row in ipairs(WL.sorted(roots, column, desc)) do
    ordered[#ordered + 1] = row
    if children[row] then for _, child in ipairs(children[row]) do ordered[#ordered + 1] = child end end
  end
  return ordered
end

-- (M1-234) A row's box is filled from the ONE place the cards' boxes are (M1-231): the colours of the map AS SHOWN,
-- which the window keeps on its view on every marks pass (Win.view.cardColours: the marks model's colours; false for
-- a map that draws no quest marks, as the continent's). Read on each paint and never kept here, so nothing can go
-- stale while the shelf is folded or another tab shows. Before, the row asked Panel.trackColour for the ZONE: with the
-- continent shown a tracked row kept its zone colour beside a bronze card. nil (no window, or no marks pass yet)
-- leaves HubCards.paintTrackBox to ask Panel.trackColour, as the cards' column does until it is told.
local function fillTrackBox(o, p, row)
  local view = isTable(NS.Window) and NS.Window.view
  local told
  if isTable(view) and view.cardColours ~= nil then told = view.cardColours and view.cardColours[row.id] or false end
  NS.HubCards.paintTrackBox(p, row.tracked ~= nil and NS.Panel.canTrack(row, o.env), row.tracked, row, o.env, o.host.state,
    nil, told)
end

-- (M1-234) The window paints the shelf BEFORE its marks, so after every marks pass (Win.syncCardMarks) the boxes in
-- view are filled again from what the map shows now: no layout, no row read again, only rows whose box is shown.
function HubShelf.syncTrackBoxes(frame)
  local o = objs[frame]
  local e = o and o.shownList
  if not (e and isTable(e.list) and isTable(e.list.rowPool)) then return end
  for _, p in ipairs(e.list.rowPool) do
    if p.row and p.trackB then
      local asked, shown = call(p.trackB, "IsShown")
      if asked and shown then
        local ok, err = pcall(fillTrackBox, o, p, p.row)
        if not ok then caught("the shelf's track boxes", err) return end
      end
    end
  end
end

-- The last cell is the same button as the card's. Its action never opens the row beneath it.
local function trackCell(o, p, row, box)
  local cards = NS.HubCards
  if not p.trackB then
    cards.newTrackBox(p.b, p, function()
      local env = hostEnv(o)
      if p.row and isTable(env) and NS.Panel.canTrack(p.row, env) then return o.host.state, p.row, env end
    end, function() dirty(o) end)
    call(p.trackFace, "ClearAllPoints")
    call(p.trackFace, "SetPoint", "LEFT", p.trackB, "LEFT", NS.WikiList.SIZE.cellPad, 0)
  end
  local b = p.trackB
  call(b, "ClearAllPoints")
  call(b, "SetWidth", box.w)
  call(b, "SetPoint", "LEFT", p.b, "LEFT", box.x, 0)
  fillTrackBox(o, p, row)
  return b
end

-- Reserve title and giver first. Scale their preferred widths with the
-- measured face, leaving MIN and XP visible on compact normal type.
local function questWidths(col, widths)
  local wide = widths.min > 50
  if col.key == "name" then col.min = wide and 260 or 198
  elseif col.key == "from" then col.min, col.drop = wide and 183 or 130, false
  elseif col.key == "where" then col.min = 250
  elseif col.key == "money" then col.drop = 5.1
  elseif col.key == "xp" then col.drop = 5 end
end

-- A list is kept per tab and quest view, with its sort and scroll position, for the session.
local function listFor(o, m)
  -- (M1-090..092) each status list of the take tab is its own list (its own scroll place)
  local sig = sigOf(tostring(m.tab) .. (m.view and ("/" .. tostring(m.view)) or ""), m.columns)
  local readable = m.tab == "take" and (not m.view or m.view == "take") and NS.CompendiumMap and NS.CompendiumMap.enabled()
  if readable then sig = "compendium/" .. sig end
  -- A short giver result must never clamp the original list’s scroll or inherit its sort.
  if m.showing and m.tab == "take" then sig = "giver/" .. sig end
  local e = o.lists[sig]
  local WL = NS.WikiList
  if e then
    for i, c in ipairs(m.columns or {}) do if isTable(c) then e.holders[i].src = c end end
    -- (M1-236) the small face taken late: the measured columns of a list made before it (LV, MIN, XP, Gold) have the
    -- fall back's widths. They get the widths measured now, and place() lays the list out again (e.w forgotten).
    local ep = K().faceEpoch
    if e.faceEpoch ~= ep then
      e.faceEpoch = ep
      local W = HubShelf.levelWidths(o)
      for col, key in pairs(e.measured) do col.width = W[key] end
      if readable then for _, col in ipairs(e.opts.columns) do questWidths(col, W) end end
      e.w = nil
    end
    return e
  end
  if not (isTable(WL) and isFn(WL.create)) then return nil end
  local holders, cols = {}, {}
  local measured = {}                               -- (M1-236) column -> which of levelWidths' widths it was given
  for i, c in ipairs(m.columns or {}) do
    if isTable(c) then
      holders[i] = {}
      local col = copyColumn(holders[i], c, m.tab, m.view)
      if readable then
        questWidths(col, HubShelf.levelWidths(o))
        if c.key == "rep" or c.key == "from" or c.key == "where" then col.kind = "link" end
      end
      if m.view == "elsewhere" then
        -- Keep the next stop, progress and checkbox even on the smallest shelf.
        if c.key == "tracked" then col.control = function(p, r, box) return trackCell(o, p, r, box) end
        elseif c.key == "name" then col.min, col.flex = 102, 1
        elseif c.key == "zoneName" then col.min, col.flex = 80, 0.45
        elseif c.key == "needs" then col.min, col.flex = 86, 0.15
        elseif c.key == "next" then col.min, col.flex, col.drop = 110, 1, false end
      end
      if c.key == "money" and HubShelf.QUEST_TABS[m.tab] then col.width = HubShelf.levelWidths(o).money measured[col] = "money" end
      if c.key == "xp" and HubShelf.QUEST_TABS[m.tab] then col.width = HubShelf.levelWidths(o).xp measured[col] = "xp" end
      cols[#cols + 1] = col
      -- (M1-087) the levels' two fixed columns right after a quest list's name
      if c.key == "name" and HubShelf.QUEST_TABS[m.tab] then
        local lv, mn = levelColumns(o)
        cols[#cols + 1] = lv
        if m.view == "elsewhere" then mn.drop = 10
        elseif readable then mn.drop = 4 end
        cols[#cols + 1] = mn
        measured[lv], measured[mn] = "lv", "min"
      end
    end
  end
  e = { sig = sig, holders = holders, measured = measured, faceEpoch = K().faceEpoch }
  e.opts = {
    look = "hub", rowH = HubShelf.SIZE.row, headH = HubShelf.SIZE.head, footer = false, columns = cols, flush = true,
    oneLine = true,                 -- (M1-227) every row one line: several reputations are one text and "..."
    header = m.view ~= "special",  -- each group has its own headings
    sortRows = HubShelf.QUEST_TABS[m.tab] and sortQuests or nil,
    onSort = function() dropEvery("a column title") end,
    -- WHOLE rows only (no `partial`: the owner saw a row cut in half by the window's foot, 2026-12-14): what is left
    -- under the last whole row is bottom padding; a thin rule under each row; the mark and the chain box at the
    -- smaller row's size
    empty = HubShelf.EMPTY, rowRule = true, markSize = HubShelf.SIZE.mark, chipH = HubShelf.SIZE.chip,
    picked = function(r) return HubShelf.isPicked(o, r) end,
    -- (M1-087, M1-089) a quest row's tooltip: its levels in words, why (a status list), every reputation it gives
    tip = HubShelf.tipOf,
    tipHead = function(r) return isTable(r) and type(r.name) == "string" and r.name or nil end,
    -- (M1-094) a quest group's head, caption and lines are drawn across the row by HubShelf.paintGroupRow
    wide = function(r) if isTable(r) and r.wide ~= nil then return HubShelf.groupPainter(o) end return nil end,
    -- (M1-096) a right press opens the wiki menu for the row (WikiList registers both buttons on rows and link cells)
    onRow = function(r, _, button)
      if button == "RightButton" then
        local WM = NS.WikiMenu
        if type(WM) == "table" and type(WM.openForRow) == "function" then pcall(WM.openForRow, o.model and o.model.tab, HubShelf.menuRow(r)) end
        return
      end
      if button ~= nil and button ~= "LeftButton" then return end
      pressRow(o, r, "row")
    end,
    onCell = function(r, key, button)
      if button == "RightButton" then
        local WM = NS.WikiMenu
        if type(WM) == "table" and type(WM.openForRow) == "function" then pcall(WM.openForRow, o.model and o.model.tab, HubShelf.menuRow(r)) end
        return
      end
      if button ~= nil and button ~= "LeftButton" then return end
      pressRow(o, r, (key == "name" or (readable and (key == "rep" or key == "from" or key == "where"))) and key or "row")
    end,
  }
  e.list = WL.create(o.frame, e.opts)
  o.lists[sig] = e
  return e
end

local function place(o)
  local m = o.model
  if not m then return end
  local e = o.shownList
  local Z = HubShelf.SIZE
  -- (review S13 SF2) the "Showing" line has a band of its own above the table's head: the table moves down by that
  -- band while something is shown (honest), and its column titles stay
  local showH = (o.showing and o.show) and HubShelf.SHOW_H or 0
  showH = showH + HubShelf.placePins(o, showH)
  local listH = o.h - Z.tabs - showH
  local roomy = not HubShelf.shut() and listH >= Z.head + Z.row
  local chipsH = 0
  if e and roomy and ((isTable(m.views) and #m.views > 0) or o.pin) and listH - HubShelf.CHIPS_H >= Z.head + Z.row then
    chipsH = HubShelf.CHIPS_H
  end
  paintTabs(o, m, e and roomy and o.findW > 0)
  -- (Bodies) a tab's own body instead of the table: the whole box under the strip and the band; every other body away
  local bodyKey = o.shownBody
  for key in pairs(o.bodies) do if key ~= bodyKey then HubShelf.bodyHide(o, key) end end
  o.view.bodyShown = false
  if bodyKey then
    HubShelf.placeChips(o, m, nil)
    for _, other in pairs(o.lists) do call(other.list.frame, "Hide") end
    o.view.listShown, o.view.note = false, nil
    call(o.noteFs, "Hide")
    if not HubShelf.shut() and listH >= Z.row and HubShelf.bodyPlace(o, bodyKey, showH, listH) then
      o.view.bodyShown = true
      HubShelf.placeShowing(o, { frame = o.bodyBox })
      -- (M1-088) the tab's search box in the body's own strip (its bar, or its head: the body's findSpot)
      HubShelf.placeFind(o, HubShelf.hasFind(bodyKey) and HubShelf.bodyFindSpot(o, bodyKey, o.stripH + showH) or nil)
      return
    end
    HubShelf.bodyHide(o, bodyKey)
    if o.bodyBox then call(o.bodyBox, "Hide") end
    HubShelf.placeShowing(o, nil)
    HubShelf.placeFind(o, nil)
    HubShelf.placeNothing(o, nil)
    return
  end
  if o.bodyBox then call(o.bodyBox, "Hide") end
  for _, other in pairs(o.lists) do
    if other ~= e or not roomy then call(other.list.frame, "Hide") end
  end
  o.view.listShown = false
  if not (e and roomy) then HubShelf.placeShowing(o, nil) HubShelf.placeFind(o, nil) HubShelf.placeNothing(o, nil) end
  -- (M1-090..092) the quest-status chips: their own band over the table's head, while a head and a row still fit
  HubShelf.placeChips(o, m, chipsH > 0 and (o.stripH + showH) or nil)
  chipsH = o.view.chipsH
  listH = listH - chipsH
  local note = type(m.note) == "string" and m.note ~= "" and m.note or nil
  local noteH = note and HubShelf.NOTE_H or 0
  if note and roomy and listH - noteH >= Z.head + Z.row then
    call(o.noteFs, "SetText", note)
    call(o.noteFs, "Show")
    o.view.note = note
  else
    call(o.noteFs, "Hide")
    o.view.note, noteH = nil, 0
  end
  listH = listH - noteH
  if not (e and roomy) then return end
  local L = e.list
  call(L.frame, "ClearAllPoints")
  call(L.frame, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -(o.stripH + showH + chipsH))
  call(L.frame, "Show")
  -- the place it had before the paint's new rows (SetRows starts at the top), else where it is
  local keep = e.keep
  if keep == nil then keep = L.view.first or 0 end
  e.keep = nil
  if e.zone ~= m.zone then keep = 0 end             -- another zone: from the top
  e.zone = m.zone
  local lw = max(1, o.w - cornerW())                -- (M1-241) short of the resize corner when it lies here
  if e.w ~= lw or e.h ~= listH then
    e.w, e.h = lw, listH
    L:Layout(lw, listH)
  end
  o.view.listW = lw
  L:ScrollTo(keep)
  o.view.listShown = true
  HubShelf.placeShowing(o, L)
  -- The search box belongs beside the tabs, clear of every heading. "Nothing matches" goes in
  -- the first row's place
  local top = o.stripH + showH
  local spot = nil
  if HubShelf.hasFind(m.tab) then
    spot = { y = 0, h = Z.tabs, x = o.w - HubShelf.STRIP_R - HubShelf.FIND.right - HubShelf.FIND.w,
      listY = top + chipsH + L.headH }
  end
  HubShelf.placeFind(o, spot)
  HubShelf.placeNothing(o, o.nothingText and spot and spot.listY or nil, o.nothingText)
end

function HubShelf.paint(frame, scopes, env)
  local o = objs[frame]
  if not o then return end
  if env == nil and isTable(o.host) and isFn(o.host.env) then
    local ok, v = pcall(o.host.env)
    if ok then env = v end
  end
  HubShelf.groupsHere(env)                         -- (M1-094) where the character stands, for the books' yards
  local m = modelOf(o, env)
  if not m then return end
  o.model = m
  o.env = env
  if m.view == "special" or m.view == "done" then HubShelf.prepareGroups(o, m.rows) end
  -- (review M3) what the shelf folds (published by its data, HubGroups.gen) or the player opened changed: the map's
  -- marks are built again on the next frame (their hover and badge read the same groups)
  do
    local G = NS.HubGroups
    if isTable(G) and isFn(G.gen) then
      local gen = G.gen()
      if o.marksGen ~= nil and o.marksGen ~= gen then o.marksDue = true end
      o.marksGen = gen
    end
  end
  -- (M1-088) the room the tab's search box takes at the right end of its strip (0: this tab has none)
  local FZ = HubShelf.FIND
  o.findW = HubShelf.hasFind(m.tab) and (FZ.w + FZ.right + FZ.gap) or 0
  ctxOf(o, env)
  -- (Bodies) the picked tab's own body, built the first time; none (or one that failed): the table
  local body = bodyReady(o, m.tab) and m.tab or nil
  o.shownBody = body
  if not body then o.bodyBusy = false end
  local e = (not body) and listFor(o, m) or nil
  o.shownList = e
  local rows, message
  if m.ready == false then
    rows, message = {}, type(m.wait) == "string" and m.wait ~= "" and m.wait or HubShelf.WAIT
  else
    rows = isTable(m.rows) and m.rows or {}
    message = type(m.empty) == "string" and m.empty ~= "" and m.empty or HubShelf.EMPTY
  end
  -- (M1-088) nothing matches: the shelf's own line ("... matches" and "clear") stands in the list's place
  o.nothingText = (not body and isTable(m.found) and m.found.n == 0 and #rows == 0) and m.found.text or nil
  if e then
    if o.nothingText then message = "" end
    e.opts.empty = message
    if e.list.laid then e.keep = e.list.view.first or 0 end   -- kept: place() scrolls back to it (clamped)
    if m.showing and m.tab == "take" and e.giver ~= o.host.state.filter then
      e.giver, e.keep = o.host.state.filter, 0
      e.list:Sort(nil)
      e.beforeFind, e.query = nil, nil
    end
    if m.view == "special" then
      local query = m.found and m.found.text
      if e.zone ~= m.zone then e.beforeFind, e.query = nil, nil end
      if query ~= e.query then
        if not e.query then e.beforeFind = e.keep or 0 end
        e.keep, e.query = query and 0 or e.beforeFind, query
        if not query then e.beforeFind = nil end
      end
    end
    e.list:SetRows(rows)
  end
  -- waiting work (a tab still counting): one slice a frame from now on (the stub's step answers false: nothing)
  local waits = m.ready == false
  for _, t in ipairs(isTable(m.tabs) and m.tabs or {}) do if isTable(t) and t.ready == false then waits = true end end
  for _, t in ipairs(isTable(m.views) and m.views or {}) do if isTable(t) and t.ready == false then waits = true end end
  if waits and not o.waiting then
    o.waiting, o.worked, o.since = true, false, 0
    local D = data()
    o.work = D and workKey(D) or nil
    if o.work == false then o.work = nil end
  end
  o.showing = HubShelf.showingOf(o, m)
  place(o)
  if body then
    -- painted on every repaint of the shelf; a body that raised (laid out or painted) leaves the table: paint again
    if o.shownBody ~= body or (o.view.bodyShown and not paintBody(o, body, env, not o.pin and m or nil)) then
      return HubShelf.paint(frame, scopes, env)
    end
    HubShelf.afterBodyPaint(o, m)
  end
  local v = o.view
  v.tab, v.ready, v.list = m.tab, m.ready ~= false, e and e.list or nil
  v.body, v.bodyFrame = o.shownBody, o.shownBody and o.bodies[o.shownBody].frame or nil
  local b = o.restore
  if b and ((v.ready and not o.bodyBusy) or b.tab ~= v.tab) then
    o.restore = nil
    if b.tab == v.tab then
      if v.list then
        v.list:Sort(b.sort, b.desc)
        v.list:ScrollTo(b.off or 0)
      elseif b.columns then
        local P = NS.HubTabProfs
        local cols = P.view(v.bodyFrame).cols
        for key, top in pairs(b.columns) do
          P.wheel(v.bodyFrame, key, (top - cols[key].top) / NS.HubTabProfsData.SIZE.wheel)
        end
      elseif b.first then
        local T = v.body == "mob" and NS.HubTabMonsters or NS.HubTabItems
        T.scroll(v.bodyFrame, b.first - (T.view(v.bodyFrame).first or 0))
      end
    end
  end
  v.message = (not body and #rows == 0) and message or nil
  local n = o.made
  for _, l in pairs(o.lists) do n = n + (l.list.frames or 0) end
  v.frames = n
end

function HubShelf.layout(frame, w, h)
  local o = objs[frame]
  if not o then return end
  o.w, o.h = max(1, tonumber(w) or o.w), max(1, tonumber(h) or o.h)
  call(frame, "SetSize", o.w, o.h)
  if o.model then place(o) settleBody(o) else HubShelf.paint(frame) end
end

function HubShelf.hide(frame)
  local o = objs[frame]
  if not o then return end
  o.waiting, o.work = false, nil
  o.bodyBusy = false
  o.findDue = false
  dropFind(o, "the window hid")                              -- (M1-088) the keyboard back (the window's own close hides the holder first: the box's OnHide gave it back already)
  if o.shownBody then hideBody(o, o.shownBody) end          -- the window closes: the tab's own body is told
  pcall(K().tipHide)
end

-- Store only the active shelf position. The replacement list can arrive
-- later than the map, so apply the offset at the first complete paint.
function HubShelf.bookmark(frame, values)
  local o = objs[frame]
  if not o then return end
  local v, D = o.view, NS.HubTabMonstersData
  local b = { tab = v.tab, chip = data().questView(), finds = values(HubShelf.finds) }
  if o.restore and o.restore.tab == v.tab then return o.restore end
  if v.list then b.sort, b.desc, b.off = v.list.sortKey, v.list.desc, v.list.off end
  if v.body == "mob" then
    b.order, b.desc = D.order(), D.descending()
    b.first = NS.HubTabMonsters.view(v.bodyFrame).first
  elseif v.body == "prof" then
    b.profession, b.columns = NS.HubTabProfsData.picked(), {}
    for key, c in pairs(NS.HubTabProfs.view(v.bodyFrame).cols) do b.columns[key] = c.top end
  elseif v.body == "item" then
    local I = NS.HubTabItemsData
    b.first, b.category, b.on = NS.HubTabItems.view(v.bodyFrame).first, I.chip(), {}
    for _, out in ipairs(I.OUTS) do b.on[out] = I.isOn(out) end
  end
  return b
end

function HubShelf.restore(frame, b)
  local o = objs[frame]
  if not o then return end
  data().setQuestView(b.chip)
  HubShelf.finds = {}                                  -- (M1-226) a copy: typing after Back never edits the history entry
  for k, t in pairs(b.finds or {}) do HubShelf.finds[k] = t end
  if o.find then o.find.tab = nil end
  if b.order then NS.HubTabMonstersData.setOrder(b.order, b.desc) end
  if b.columns then NS.HubTabProfsData.pick(b.profession) end
  if b.category then
    local I = NS.HubTabItemsData
    I.setChip(b.category)
    for key, on in pairs(b.on) do I.toggle(key, on) end
  end
  o.restore = b
end

function HubShelf.view(frame)
  local o = objs[frame]
  return o and o.view or nil
end
-- (M1-238) THE SHELF PUT AWAY. The two small arrows that stood at the right end of the tab line (one folded the shelf
-- to its tab strip, one hid the quest column) are gone: both controls are switches on the top bar (HubMapTools.lua),
-- and a shelf put away leaves nothing behind (the window hides its slot, Hub.rects gives it no height).
-- What is saved is NS.Hub.shelfAway() (settings.hideShelf): the player's own switch. `lent` is the one thing on top of
-- it, for this session only: a giver's mark pressed on the map narrows the quest tab to that giver, so a shelf put
-- away is shown for it and put away again by Back (followGiver below), with nothing saved. The player's own switch
-- ends a lend.
local shutFns = {}
local lent = false
-- (M1-241) a full-screen window keeps every part (NS.Hub.fullScreen): the saved choice waits for the window
local function savedAway()
  local H = hub()
  return H ~= nil and isFn(H.shelfAway) and H.shelfAway() == true and not (isFn(H.fullScreen) and H.fullScreen())
end
function HubShelf.shut() return savedAway() and not lent end
function HubShelf.lent() return lent end
function HubShelf.onShut(fn) if isFn(fn) then shutFns[#shutFns + 1] = fn end end
function HubShelf.setShut(on, lend)
  on = on == true
  local was = HubShelf.shut()
  if lend then
    lent = (not on) and savedAway()
  else
    lent = false
    local H = hub()
    if H and isFn(H.setShelfAway) then H.setShelfAway(on) end
  end
  if HubShelf.shut() == was then return false end
  on = not was
  dropEvery("the shelf put away")
  for _, fn in ipairs(shutFns) do
    local ok, err = pcall(fn, on)
    if not ok then caught("the shelf put away", err) end
  end
  for f, o in pairs(objs) do if o.model then place(o) HubShelf.bodySettle(o) end end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- The quest search is shared across the chips. Suspend it for a giver, leaving the saved
-- searches and scroll positions of all other tabs in place. The window batches the redraw.
local giver
function HubShelf.followGiver(frame, st, env, back)
  local o, D, H = objs[frame], data(), hub()
  local f = st.filter
  if giver and giver.filter == f then return end
  if f and f.before then
    local key = D.giverView(st.zone, env, f.mark, f.ids)
    if not key then return end
    giver = giver or { tab = o and o.model and o.model.tab or H.tab(), chip = D.questView(),
      find = HubShelf.finds.take, pick = H.selected(), pin = o and o.pin }
    giver.filter = f
    if o then o.pin = nil end
    HubShelf.finds.take = nil
    D.chose("take")
    D.setQuestView(key)
    H.setTab("take")
    if H.selected() then H.select(nil) end
    -- a shelf put away is shown for this giver's quests: lent, nothing saved (M1-238)
    HubShelf.setShut(false, true)
  elseif giver then
    local old = giver
    giver = nil
    HubShelf.finds.take = old.find
    if back then
      if o then o.pin = old.pin end
      D.setQuestView(old.chip)
      H.setTab(old.tab)
      H.select(old.pick)
    end
    -- the giver is followed no more (Back, a click off its mark, "show all"): a lent shelf is put away again. The
    -- player's own switch pressed meanwhile ended the lend, and what it chose stands.
    if lent then HubShelf.setShut(true, true) end
  else
    return
  end
  if o and o.find then o.find.tab = nil end  -- refresh the edit box even on the same tab
end

-- "Showing: ... · show all" (slice S13, ticket M1-072; the owner's own ask of 2026-11-19, the hand-over list's row
-- 94): one line over the table that says what the map shows for the shelf and clears it. It names the thing picked
-- (a monster, a herb, "Every herb node" from a page's "Show on map": NS.HubPicks' summary, with its dot's colour and how
-- many places) and the giver whose mark was clicked (the model's `showing`, which narrows the quest tabs). "show all"
-- clears both: NS.Hub.select(nil) and host.state:filterMarker(nil).
-- WHERE (review S13 SF2): a band of its own (SHOW_H) between the tabs and the table's head; while it shows the table
-- moves down by that band, its column titles stay (an overlay over the head hid them). Text beside text is
-- anchored to the other text's own edge: "show all" at the right end, the count to its left edge, the name between
-- "Showing:" (or the dot) and the count, cut by its own box (its two anchors give it its width; no width is guessed).
---------------------------------------------------------------------------------------------------------------
HubShelf.SHOWING = "Showing:"
HubShelf.SHOW_ALL = "show all"
HubShelf.SHOW_DOT = 9
HubShelf.SHOW_H = 20                                  -- the line's own band, above the table's head

-- -> { name, ink (a Skin.C key) | nil, count | nil, pick = bool, filter = bool } | nil
function HubShelf.showingOf(o, m)
  local info = { pick = false, filter = false }
  local giver = (isTable(m) and isTable(m.showing) and m.showing.label ~= nil) and tostring(m.showing.label) or nil
  local H = hub()
  local sel = H and isFn(H.selected) and H.selected() or nil
  local pickName = nil
  if isTable(sel) and sel.kind ~= "spell" then
    local P = NS.HubPicks
    local s = nil
    -- the pick as the map SHOWN gives it (HubPicks.lineOf: a continent says "not on this map", a dungeon's boss its mark)
    local read = isTable(P) and not P.STUB and (isFn(P.lineOf) and P.lineOf or P.of) or nil
    if read then
      local ok, r
      if read == P.lineOf then ok, r = pcall(read, m and m.zone) else ok, r = pcall(read, sel, m and m.zone) end
      if ok and isTable(r) then s = r end
    end
    if s and s.drawn and s.drawn > 0 and isFn(P.pinSpec) then info.pin = P.pinSpec(sel) end
    pickName = tostring(s and s.label or sel.name or sel.label or "one thing")
    info.pick, info.ink, info.count = true, s and s.ink or nil, s and s.words or nil
  end
  if not (pickName or giver) then return nil end
  info.filter = giver ~= nil
  -- (review S13 SF6) a pick and a giver at once: the pick first (the count at the right is the pick's), the giver after
  if pickName and giver then info.name = pickName .. "; quests of " .. giver
  else info.name = pickName or giver end
  return info
end

function HubShelf.showWidget(o)
  local Sk, C = K(), K().C
  local f = make(o, "Frame", o.frame)
  call(f, "EnableMouse", false)                      -- the band takes no mouse; "show all" does
  local s = { frame = f }
  s.bg = Sk.rect(f, C.hubWin, "BACKGROUND")          -- opaque: the head's titles under it do not show through
  call(s.bg, "SetAllPoints", f)
  s.tint = Sk.rect(f, C.hubShade, "BORDER", nil, (Sk.HUB_ALPHA or {}).hubShade)
  call(s.tint, "SetAllPoints", f)
  s.rule = Sk.rect(f, C.hubLine2, "ARTWORK")
  call(s.rule, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(s.rule, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  call(s.rule, "SetHeight", 1)
  s.label = Sk.text(f, HubShelf.ROLE.cell, C.hubDim)
  call(s.label, "SetText", HubShelf.SHOWING)
  call(s.label, "SetPoint", "LEFT", f, "LEFT", HubShelf.SIZE.startX, 0)
  -- the kind's dot (HubPicks' look: our round dot, a dark rim): the line's own legend for the map's dots
  s.rim = f.CreateTexture and f:CreateTexture(nil, "ARTWORK", nil, 0) or nil
  s.disc = f.CreateTexture and f:CreateTexture(nil, "ARTWORK", nil, 1) or nil
  local art = "Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga"
  call(s.rim, "SetTexture", art)
  call(s.rim, "SetSize", HubShelf.SHOW_DOT, HubShelf.SHOW_DOT)
  call(s.rim, "SetVertexColor", 0.06, 0.05, 0.04, 0.95)
  call(s.rim, "SetPoint", "LEFT", s.label, "RIGHT", 6, 0)
  call(s.disc, "SetTexture", art)
  call(s.disc, "SetSize", HubShelf.SHOW_DOT - 2, HubShelf.SHOW_DOT - 2)
  call(s.disc, "SetPoint", "CENTER", s.rim, "CENTER", 0, 0)
  s.all, s.allFs = Sk.link(f, HubShelf.ROLE.cell, C.hubGold, function(_, button)
    if button ~= nil and button ~= "LeftButton" then return end
    HubShelf.pressShowAll(o.frame)
  end)
  s.back, s.backFs = Sk.link(f, HubShelf.ROLE.cell, C.hubGold, function(_, button)
    if button == nil or button == "LeftButton" then hub().back() end
  end)
  call(s.backFs, "SetPoint", "RIGHT", f, "RIGHT", -12, 0)
  o.made = o.made + 2
  call(s.allFs, "SetText", HubShelf.SHOW_ALL)
  call(s.allFs, "SetPoint", "RIGHT", f, "RIGHT", -12, 0)
  s.count = Sk.text(f, HubShelf.ROLE.cell, C.hubDim)
  call(s.count, "SetJustifyH", "RIGHT")
  call(s.count, "SetPoint", "RIGHT", s.allFs, "LEFT", -12, 0)
  s.pin, s.pinFs = Sk.link(f, HubShelf.ROLE.cell, C.hubGold, function()
    if o.showing and o.showing.pin then NS.HubPicks.pinSelected() end
  end)
  call(s.pinFs, "SetPoint", "RIGHT", s.allFs, "LEFT", -12, 0)
  call(s.pin, "Hide")
  s.name = Sk.text(f, HubShelf.ROLE.cell, C.hubText)
  call(f, "Hide")
  return s
end

-- the line placed over the list's head (L: the list shown, or { frame = the body box } for a tab's own body), or hidden
function HubShelf.placeShowing(o, L)
  local s, info = o.show, o.showing
  if not s then return end
  if not (L and info) then
    call(s.frame, "Hide")
    o.view.showing = nil
    return
  end
  local Z = HubShelf.SIZE
  call(s.frame, "ClearAllPoints")
  call(s.frame, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -o.stripH)
  call(s.frame, "SetSize", o.w, HubShelf.SHOW_H)
  local okL, lv = call(L.frame, "GetFrameLevel")
  if okL and type(lv) == "number" then call(s.frame, "SetFrameLevel", lv + 10) end
  local C = K().C
  local ink = info.ink and C[info.ink] or nil
  if ink then
    call(s.disc, "SetVertexColor", ink[1], ink[2], ink[3], 1)
    call(s.rim, "Show") call(s.disc, "Show")
  else
    call(s.rim, "Hide") call(s.disc, "Hide")
  end
  local back = giver and info.filter and not info.pick and giver.filter == o.host.state.filter
  call(s.back, back and "Show" or "Hide")
  call(s.allFs, "ClearAllPoints")
  if back then
    call(s.backFs, "SetText", "Back to " .. (data().LABELS[giver.tab] or "list"))
    call(s.allFs, "SetPoint", "RIGHT", s.backFs, "LEFT", -16, 0)
  else
    call(s.allFs, "SetPoint", "RIGHT", s.frame, "RIGHT", -12, 0)
  end
  call(s.pin, info.pin and "Show" or "Hide")
  call(s.count, "ClearAllPoints")
  call(s.count, "SetPoint", "RIGHT", info.pin and s.pinFs or s.allFs, "LEFT", -12, 0)
  if info.pin then
    local spec = info.pin
    call(s.pinFs, "SetText", #spec.spots < spec.total and ("Pin " .. #spec.spots) or "Pin")
  end
  call(s.count, "SetText", info.count or "")
  call(s.count, (info.count and info.count ~= "") and "Show" or "Hide")
  call(s.name, "SetText", info.name)
  call(s.name, "ClearAllPoints")
  if ink then call(s.name, "SetPoint", "LEFT", s.rim, "RIGHT", 5, 0)
  else call(s.name, "SetPoint", "LEFT", s.label, "RIGHT", 6, 0) end
  if info.count and info.count ~= "" then call(s.name, "SetPoint", "RIGHT", s.count, "LEFT", -10, 0)
  else call(s.name, "SetPoint", "RIGHT", s.allFs, "LEFT", -12, 0) end
  call(s.frame, "Show")
  o.view.showing = { name = info.name, count = info.count, ink = info.ink, pick = info.pick, filter = info.filter,
    y = o.stripH, h = HubShelf.SHOW_H, w = o.w, frame = s.frame, nameFs = s.name, countFs = s.count, allFs = s.allFs, all = s.all,
    back = back and s.back, pin = info.pin and s.pin, pinFs = info.pin and s.pinFs, dot = ink and s.disc or nil }
end

-- Saved pins stay under the map even when a quest replaces the log. Only the
-- visible cells are built. Wheel and end buttons move a single cell at a time.
local function lightPin(id)
  local w = NS.Window and NS.Window.built and NS.Window.built()
  if w and w.map and w.map.pinFocus then w.map:pinFocus(id) end
end

local function pinStrip(o)
  local Sk, C = K(), K().C
  local f = make(o, "Frame", o.frame)
  local r = { frame = f, items = {}, first = 1 }
  local function scroll(delta)
    lightPin(nil)
    Sk.tipHide()
    r.first = r.first + delta
    HubShelf.placePins(o, r.top)
  end
  call(f, "EnableMouseWheel", true)
  call(f, "SetScript", "OnMouseWheel", function(_, delta) scroll(-delta) end)
  call(Sk.rect(f, C.hubWell, "BACKGROUND"), "SetAllPoints", f)
  r.scroll = Sk.rect(f, C.hubGold, "OVERLAY")
  call(r.scroll, "SetHeight", 2)
  r.title = Sk.text(f, "small", C.hubGold)
  call(r.title, "SetPoint", "LEFT", f, "LEFT", 8, 0)
  r.clear, r.clearFs = Sk.link(f, "small", C.hubGold, function() NS.Pins.clear() end)
  call(r.clearFs, "SetText", "Clear all")
  call(r.clearFs, "SetPoint", "RIGHT", f, "RIGHT", -10, 0)
  r.prev, r.prevFs = Sk.link(f, "button", C.hubGold, function() scroll(-1) end)
  r.next, r.nextFs = Sk.link(f, "button", C.hubGold, function() scroll(1) end)
  call(r.prevFs, "SetText", "<")
  call(r.nextFs, "SetText", ">")
  call(r.prevFs, "SetPoint", "LEFT", r.title, "RIGHT", 8, 0)
  call(r.nextFs, "SetPoint", "RIGHT", r.clearFs, "LEFT", -8, 0)
  return r
end

local function pinCell(o, r)
  local Sk, C = K(), K().C
  local b = make(o, "Button", r.frame)
  local c = { frame = b, name = Sk.text(b, "small", C.hubText), label = Sk.text(b, "num", C.hubGold),
    icon = Sk.kind(b) }
  call(c.icon.frame, "SetPoint", "LEFT", b, "LEFT", 2, 0)
  call(c.label, "SetPoint", "LEFT", b, "LEFT", 19, 0)
  c.remove, c.x = Sk.link(b, "button", C.hubDim, function()
    if c.pin then lightPin(nil) Sk.tipHide() NS.Pins.remove(c.pin.id) end
  end)
  call(c.x, "SetPoint", "RIGHT", b, "RIGHT", -7, 0)
  call(c.x, "SetText", "x")
  call(c.name, "SetPoint", "LEFT", c.label, "RIGHT", 5, 0)
  call(c.name, "SetPoint", "RIGHT", c.x, "LEFT", -6, 0)
  call(b, "SetScript", "OnEnter", function()
    if not c.pin then return end
    lightPin(c.pin.id)
    local rows = {}
    for _, text in ipairs(NS.Pins.tip(c.pin)) do rows[#rows + 1] = { text = text } end
    rows[#rows + 1] = { text = "Note · /candle pins note " .. c.pin.label .. " your text", colour = C.hubGold }
    Sk.tipShow(b, rows)
  end)
  call(b, "SetScript", "OnLeave", function() lightPin(nil) Sk.tipHide() end)
  return c
end

function HubShelf.placePins(o, top)
  local P = NS.Pins
  local pins = P and isFn(P.list) and P.list() or {}
  local r = o.pins
  if #pins == 0 or HubShelf.shut() or o.h < HubShelf.SIZE.tabs + top + 22 + HubShelf.SIZE.row then
    if r then call(r.frame, "Hide") end
    o.view.pinRow = nil
    return 0
  end
  r = r or pinStrip(o)
  o.pins, o.view.pinRow, r.top = r, r, top
  call(r.frame, "ClearAllPoints")
  call(r.frame, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -(HubShelf.SIZE.tabs + top))
  call(r.frame, "SetSize", o.w, 22)
  call(r.title, "SetText", "Pins " .. #pins)
  local Sk = K()
  local room = o.w - Sk.textWidth(r.title, "small") - Sk.textWidth(r.clearFs, "small") - 64
  local slots = max(1, floor(room / 126))
  local width = math.min(210, floor(room / math.min(#pins, slots)))
  r.first = math.min(max(1, r.first), max(1, #pins - slots + 1))
  if #pins > slots then
    call(r.scroll, "ClearAllPoints")
    call(r.scroll, "SetPoint", "BOTTOMLEFT", r.frame, "BOTTOMLEFT", o.w * (r.first - 1) / #pins, 0)
    call(r.scroll, "SetWidth", o.w * slots / #pins)
    call(r.scroll, "Show")
  else call(r.scroll, "Hide") end
  call(r.prev, r.first > 1 and "Show" or "Hide")
  call(r.next, r.first + slots <= #pins and "Show" or "Hide")
  for i = 1, max(slots, #r.items) do
    local c, p = r.items[i], i <= slots and pins[r.first + i - 1]
    if p then
      c = c or pinCell(o, r)
      r.items[i], c.pin = c, p
      call(c.frame, "ClearAllPoints")
      call(c.frame, "SetPoint", "LEFT", r.title, "RIGHT", 20 + (i - 1) * width, 0)
      call(c.frame, "SetSize", width, 20)
      local icon = P.symbol(p)
      if icon then c.icon:Set(icon, 15) end
      call(c.icon.frame, icon and "Show" or "Hide")
      P.paper(c.frame, p.note ~= nil, 9)
      call(c.label, "SetText", p.label)
      call(c.name, "SetText", P.title(p))
      call(c.frame, "Show")
    elseif c then c.pin = nil call(c.frame, "Hide") end
  end
  call(r.frame, "Show")
  return 22
end

-- "show all": what the line names is cleared (the pick, the giver's filter); the hub's and the state's news repaint
function HubShelf.pressShowAll(frame)
  local o = objs[frame]
  if not o then return false end
  local did = false
  dropEvery("show all")
  local H = hub()
  if H and isFn(H.selected) and H.selected() ~= nil and isFn(H.select) then H.select(nil) did = true end
  local st = isTable(o.host) and o.host.state or nil
  if isTable(st) and st.filter and isFn(st.filterMarker) then st:filterMarker(nil) did = true end
  said(o, "show all")
  return did
end

---------------------------------------------------------------------------------------------------------------
-- All quests: the lists' chips, ONE row (M1-227; the two-row band with the zone's name and "Your log · N quests"
-- over stretched buttons was seen in game on 2026-12-15 and turned down). Seven small chips of even weight, each as
-- wide as its own measured words plus the same padding, from the left; a thin rule before the log's two lists (Here,
-- Elsewhere); the fold of the Never list and the way back at the right end. Short of room: the short words, then
-- the fold's short words, then tighter padding; only a shelf narrower than all of that puts the chips that are left
-- on a second line. A chip's hover says what its list is. The tab search lives up on the strip.
---------------------------------------------------------------------------------------------------------------
HubShelf.FOLD_WORDS = { hide = "%s %d: hide", show = "%s %d: show" }

local function chipWidget(o, list, i)
  local c = list[i]
  if c then return c end
  local Sk, C = K(), K().C
  local b = make(o, "Button", o.chipBand)
  c = { b = b }
  c.bg = Sk.rect(b, C.hubPanel2 or C.hubShade, "BACKGROUND")
  call(c.bg, "SetAllPoints", b)
  c.line = Sk.rect(b, C.hubGold, "ARTWORK")
  call(c.line, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(c.line, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  call(c.line, "SetHeight", 1)
  c.fs = Sk.text(b, "small", C.hubDim)
  Sk.font(c.fs, "small", HubShelf.CHIP.size)
  call(c.fs, "SetPoint", "CENTER", b, "CENTER", 0, 0)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      if button ~= nil and button ~= "LeftButton" then return end
      dropEvery("a chip")
      local ok, err = pcall(c.press)
      if not ok then caught("a quest chip under the map", err) end
    end)
    b:SetScript("OnEnter", function()
      Sk.ink(c.fs, C.hubGold)
      if c.tip then pcall(Sk.tipShow, b, c.tip) end
    end)
    b:SetScript("OnLeave", function()
      Sk.ink(c.fs, c.rest or C.hubDim)
      if c.tip then pcall(Sk.tipHide) end
    end)
  end
  list[i] = c
  return c
end

local function chipText(v, short)
  local label = tostring((short and v.short) or v.label or v.key)
  -- (M1-088) the list shown narrowed by the tab's search: "Never 3/43"
  if isTable(v.found) then return label .. " " .. tostring(v.found.n) .. "/" .. tostring(v.found.of) end
  if type(v.n) ~= "number" then return label end
  if v.of and not short then return label .. " " .. v.n .. " of " .. v.of end
  return label .. " " .. tostring(v.n)
end

-- the band at y (under the strip and the "Showing" band), or hidden (y nil)
function HubShelf.placeChips(o, m, y)
  if not y then
    if o.chipBand then call(o.chipBand, "Hide") end
    o.view.chips, o.view.chipsH, o.view.theirs, o.view.back = nil, 0, nil, nil
    return
  end
  local Sk, C, Z = K(), K().C, HubShelf.CHIP
  if not o.chipBand then
    o.chipBand = make(o, "Frame", o.frame)
    o.chipRule = Sk.rect(o.chipBand, C.hubLine2, "BORDER")
    call(o.chipRule, "SetPoint", "BOTTOMLEFT", o.chipBand, "BOTTOMLEFT", 0, 0)
    call(o.chipRule, "SetPoint", "BOTTOMRIGHT", o.chipBand, "BOTTOMRIGHT", 0, 0)
    call(o.chipRule, "SetHeight", 1)
    o.chips, o.foldChip, o.backChip = {}, {}, {}
    o.logRule = Sk.rect(o.chipBand, C.hubLine, "BORDER")
  end
  local band = o.chipBand
  call(band, "ClearAllPoints")
  call(band, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -y)
  call(band, "SetWidth", o.w)
  call(band, "Show")
  local views = isTable(m.views) and m.views or {}
  local fold = isTable(m.fold) and m.view == "never" and m.fold or nil
  local D = data() or {}
  local pad, gap = Z.padX, Z.gap
  local function foldText(lead)
    local w = fold.folded and HubShelf.FOLD_WORDS.show or HubShelf.FOLD_WORDS.hide
    local label = lead and tostring(fold.label) or tostring(fold.label):match("^(%S+)") or tostring(fold.label)
    return w:format(label, tonumber(fold.n) or 0)
  end
  -- a chip is its words' own measure and the same padding each side: none is wider than its words need
  local function measure(c, text)
    call(c.fs, "SetText", text)
    local tw = floor(Sk.textWidth(c.fs, "small") + 0.5)
    return tw + 2 * pad, tw
  end
  -- the fold (the Never list's other faction) and the way back keep the band's right end
  local fc, fw, ftext = nil, 0, nil
  if fold then
    fc = chipWidget(o, o.foldChip, 1)
    fc.press = function()
      if isFn(D.setTheirsFolded) then D.setTheirsFolded(not fold.folded) end
      said(o, "fold " .. tostring(fold.label))
      dirty(o)
    end
  elseif o.foldChip[1] then
    call(o.foldChip[1].b, "Hide")
  end
  -- (review H2) "Back to Undercity" after a book's "show": at the right end, one press
  local bc, bw, btext = nil, 0, nil
  if o.pin then
    bc = chipWidget(o, o.backChip, 1)
    btext = HubShelf.BACK_WORDS:format(HubShelf.zoneName(o.pin.zone))
    bc.press = function() HubShelf.back(o.frame) end
  elseif o.backChip[1] then
    call(o.backChip[1].b, "Hide")
  end
  -- the first of the log's lists: the rule stands before it
  local logAt = nil
  for i, v in ipairs(views) do
    if v.log or (D.LOG_VIEW and D.LOG_VIEW[v.key]) then logAt = i break end
  end
  if logAt == 1 then logAt = nil end
  local widths, textW, texts = {}, {}, {}
  local reserve = 0
  -- one way of writing the row: -> true when the chips end before what the right end keeps
  local function try(short, foldLead, tight)
    pad, gap = tight and Z.padMin or Z.padX, tight and Z.gapMin or Z.gap
    local x = Z.startX
    for i, v in ipairs(views) do
      texts[i] = chipText(v, short)
      widths[i], textW[i] = measure(chipWidget(o, o.chips, i), texts[i])
      x = x + widths[i] + (i > 1 and (i == logAt and Z.sep or gap) or 0)
    end
    reserve = 0
    if fc then
      ftext = foldText(foldLead)
      fw = measure(fc, ftext)
      reserve = reserve + fw + gap * 2
    end
    if bc then
      bw = measure(bc, btext)
      reserve = reserve + bw + gap * 2
    end
    return x <= o.w - Z.startX - reserve
  end
  local short, lead, tight = false, true, false
  local fits = try(short, lead, tight)
  if not fits then short = true fits = try(short, lead, tight) end
  if not fits and fc then lead = false fits = try(short, lead, tight) end
  if not fits then tight = true fits = try(short, lead, tight) end
  -- placed from the left; a chip that still does not fit starts another line (a shelf under the window's least width,
  -- or a far wider font: never over the fold, never past the edge)
  local top = -floor((HubShelf.CHIPS_H - Z.h) / 2)
  local lineH = Z.h + Z.lineGap
  local x, line, chipsEnd, ruleX = Z.startX, 0, 0, nil
  o.view.chips = {}
  for i, v in ipairs(views) do
    local c = o.chips[i]
    local before = i > 1 and (i == logAt and Z.sep or gap) or 0
    local limit = o.w - Z.startX - (line == 0 and reserve or 0)
    if i > 1 and x + before + widths[i] > limit then
      line, x, before = line + 1, Z.startX, 0
    end
    if i == logAt and before > 0 then ruleX = x + floor(before / 2) end
    x = x + before
    c.key, c.on = v.key, v.on == true
    c.rest = c.on and C.hubGold or C.hubDim
    c.tip = { chipText(v, false), HubShelf.CHIP_TIPS[v.key] and { text = HubShelf.CHIP_TIPS[v.key], colour = C.hubText } or nil }
    c.press = function()
      if isFn(D.setQuestView) then D.setQuestView(c.key) end
      said(o, "chip " .. tostring(c.key))
      dirty(o)
    end
    local cy = top - line * lineH
    call(c.fs, "SetText", texts[i])
    call(c.b, "ClearAllPoints")
    call(c.b, "SetPoint", "TOPLEFT", band, "TOPLEFT", x, cy)
    call(c.b, "SetSize", widths[i], Z.h)
    Sk.ink(c.fs, c.rest)
    call(c.bg, c.on and "Show" or "Hide")
    call(c.line, c.on and "Show" or "Hide")
    call(c.b, "Show")
    o.view.chips[i] = { key = v.key, text = texts[i], on = c.on, x = x, y = cy, w = widths[i], textW = textW[i],
      line = line + 1, b = c.b, fs = c.fs, tip = c.tip }
    x = x + widths[i]
    chipsEnd = max(chipsEnd, x)
  end
  for i = #views + 1, #o.chips do call(o.chips[i].b, "Hide") end
  local height = HubShelf.CHIPS_H + line * lineH
  call(band, "SetHeight", height)
  call(o.logRule, "ClearAllPoints")
  if ruleX then
    call(o.logRule, "SetPoint", "TOPLEFT", band, "TOPLEFT", ruleX, top - 2)
    call(o.logRule, "SetSize", 1, Z.h - 4)
    call(o.logRule, "Show")
  else
    call(o.logRule, "Hide")
  end
  o.view.theirs = nil
  if fold then
    local fx = o.w - Z.startX - (bc and (bw + gap * 2) or 0) - fw
    call(fc.fs, "SetText", ftext)
    call(fc.b, "ClearAllPoints")
    call(fc.b, "SetPoint", "TOPLEFT", band, "TOPLEFT", fx, top)
    call(fc.b, "SetSize", fw, Z.h)
    fc.on, fc.rest = false, C.hubDim
    Sk.ink(fc.fs, C.hubDim)
    call(fc.bg, "Hide")
    call(fc.line, "Hide")
    call(fc.b, "Show")
    o.view.theirs = { text = ftext, x = fx, w = fw, folded = fold.folded == true, n = fold.n, b = fc.b, fs = fc.fs }
  end
  o.view.back = nil
  if bc then
    local bx = o.w - Z.startX - bw
    call(bc.fs, "SetText", btext)
    call(bc.b, "ClearAllPoints")
    call(bc.b, "SetPoint", "TOPLEFT", band, "TOPLEFT", bx, top)
    call(bc.b, "SetSize", bw, Z.h)
    bc.on, bc.rest = false, C.hubGold
    Sk.ink(bc.fs, C.hubGold)
    call(bc.bg, "Show")
    call(bc.line, "Hide")
    call(bc.b, "Show")
    o.view.back = { text = btext, x = bx, w = bw, zone = o.pin.zone, b = bc.b }
  end
  o.view.chipsH, o.view.chipsShort, o.view.chipsEnd = height, short or nil, chipsEnd
  o.view.chipsLines, o.view.chipsPad, o.view.chipsGap = line + 1, pad, gap
  o.view.logRule = ruleX and { x = ruleX } or nil
end

-- (review H2) the words of the way back, and the press: the map goes back to the books' zone (Hub.showOnMap, the same
-- path as "show"); the shelf was never moved, so the books stay as they were (folded or opened)
HubShelf.BACK_WORDS = "Back to %s"
function HubShelf.zoneName(key)
  local Db = NS.DB
  if isTable(Db) and isFn(Db.zone) then
    local ok, z = pcall(Db.zone, key)
    if ok and isTable(z) and type(z.name) == "string" then return z.name end
  end
  return tostring(key)
end
function HubShelf.back(frame)
  local o = objs[frame]
  if not (o and o.pin) then return false end
  local zone = o.pin.zone
  dropEvery("back")
  said(o, "back to " .. tostring(zone))
  o.pin = nil
  local H = hub()
  local ok = H and isFn(H.showOnMap) and H.showOnMap({ zone = zone }) or false
  dirty(o)
  return ok == true
end

-- (tests, scenes) press a status chip by its key, or the never list's fold ("theirs")
function HubShelf.pressChip(frame, key)
  local o = objs[frame]
  if not (o and o.chips) then return false end
  local list = key == "theirs" and o.foldChip or o.chips
  for _, c in ipairs(list) do
    if (key == "theirs" or c.key == key) and isFn(c.press) then c.press() return true end
  end
  return false
end

---------------------------------------------------------------------------------------------------------------
-- (M1-094, 2026-12-15; notes/hub-groups.md) Crowded quests folded into one row (HubGroups, through the model's rows).
-- The owner picked design B for the books ("Books  7 of 38 handed in [bar] · next reward at 10, Friend of the Library
-- ... 35 more", the three nearest always under it) and design A for the other groups ("Cloth hand-ins (6)", one row
-- that opens into a small table). Each such row is drawn across the row's width (WikiList's opts.wide): the head, a
-- caption, a line. Text beside text is anchored to the other text's own edge or placed in a FIXED column of the row
-- (never by an estimated width); the game cuts what does not fit with its ellipsis and the tooltip says it whole.
-- A press: the head opens or folds its group (kept for the session; nothing opens by itself); a book's line moves the
-- map to that book's zone and marks its spot (NS.Hub.showOnMap, then NS.Hub.select: the shelf's own "show on the
-- map" path, a press of the player's); any other line opens its quest at the side (the quest row's own press).
---------------------------------------------------------------------------------------------------------------
HubShelf.GROUP = { pad = 8, indent = 24, arrow = 7, bar = 64, barH = 4, show = 40, lv = 26, dist = 66, gives = 74,
  nth = 16, gap = 8, wideShow = 640, wideAsks = 560 }
HubShelf.GROUP_WORDS = { done = "%d of %d handed in", next = "next reward at %d, %s", more = "%d more",
  fold = "fold", show = "show", noPlace = "no place known", have = "you have %d", milestone = "hand in %d books",
  ready = "%s ready (%d)" }   -- (review L3) enough books handed in for the next reward: it is ready, not "at 10"

-- (M1-096) the row the wiki menu is opened for: a group's line stands for its quest (the quest's own row); a group's
-- head or caption stands for no one thing: nil (WikiMenu.openForRow then offers nothing)
function HubShelf.menuRow(r)
  if isTable(r) and r.wide ~= nil then
    if r.wide == "line" and isTable(r.row) then return r.row end
    return nil
  end
  return r
end

-- the pick a book's "show" makes (its spot on the map): HubPicks draws row.at on the zone shown
function HubShelf.bookPickId(l) return "book:" .. tostring(isTable(l) and l.quest) end
local function bookPick(l)
  local p = l.place
  return { kind = "book", id = HubShelf.bookPickId(l), name = tostring(l.base or l.name), quest = l.quest,
    at = { zone = p.zone, points = { { p.x, p.y } } } }
end

function HubShelf.pressGroupRow(o, row)
  local G = NS.HubGroups
  if row.page then
    return goLink({ kind = row.page, id = row.item })
  end
  if row.fold then
    if row.reveal then return false end
    G.toggle(row.group.list, row.fold)
    dirty(o)
    return true
  end
  if row.wide == "head" and row.group and row.group.reveal then return false end
  if row.wide == "head" and isTable(row.group) and isTable(G) and isFn(G.toggle) then
    G.toggle(row.list or row.group.list, row.group.key)
    said(o, (G.isOpen(row.list or row.group.list, row.group.key) and "open " or "fold ") .. tostring(row.group.key))
    dirty(o)
    return true
  end
  if row.wide ~= "line" then return false end
  local g = row.group
  local H = hub()
  if isTable(g) and g.style == "books" and isTable(row.place) and H and isFn(H.showOnMap) then
    local p = row.place
    said(o, "show book " .. tostring(row.quest))
    -- (review H2) the shelf stays on the books' zone while the map shows the book's: the zone the shelf showed before
    -- the first "show" is kept (o.pin), and "Back to <zone>" in the chips band takes the map back with one press
    local st0 = isTable(o.host) and o.host.state or nil
    local from = (o.pin and o.pin.zone) or (isTable(st0) and st0.zone) or nil
    local okS, why = H.showOnMap({ zone = p.zone, map = p.map, x = p.x, y = p.y, label = tostring(row.base or row.name) })
    if not okS then
      if type(why) == "string" and isFn(NS.print) then pcall(NS.print, why) end
      return false
    end
    local now = isTable(st0) and st0.zone or nil
    if from and now and now ~= from then o.pin = { zone = from, at = now } else o.pin = nil end
    HubShelf.log.pin = o.pin and (o.pin.zone .. ">" .. o.pin.at) or nil
    -- after the move (a zone change clears the pick): the book's spot is the pick, drawn on the map shown
    if isFn(H.select) then H.select(bookPick(row)) end
    return true
  end
  local st = isTable(o.host) and o.host.state or nil
  local id = tonumber(row.quest)
  if not (id and isTable(st) and isFn(st.openQuest)) then return false end
  said(o, "quest " .. id)
  st:openQuest(id)
  return true
end

-- (review M3) the window's marks model dropped and ONLY the marks painted again (the state's "marks" news: the window
-- paints its marks, hover and key; no slot of the hub, so the shelf is not painted twice in a frame)
HubShelf.log.marksAgain = 0
function HubShelf.marksAgain()
  local W = NS.Window
  if not isTable(W) then return false end
  HubShelf.log.marksAgain = HubShelf.log.marksAgain + 1
  if isFn(W.forgetMarks) then W.forgetMarks() end
  local st = W.state
  if isTable(st) and isFn(st.emit) then st:emit({ marks = true }) end
  return true
end

-- where the character stands (env.spot: the game's map and place, read through the env; nil when it does not answer)
function HubShelf.groupsHere(env)
  local G = NS.HubGroups
  if not (isTable(G) and isFn(G.setHere)) then return end
  local map, x, y
  if isTable(env) and isFn(env.spot) then
    local ok, a, b, c = pcall(env.spot)
    if ok then map, x, y = a, b, c end
  end
  G.setHere(map, x, y)
end

-- the bag count of an item, only when the game answers a number (env.itemCount: Game.lua's probe, not recorded on
-- WoW Forever); nil otherwise: nothing is shown
local function bagCount(o, id)
  local env = o.env
  if not (isTable(env) and isFn(env.itemCount) and tonumber(id)) then return nil end
  local ok, n = pcall(env.itemCount, tonumber(id))
  if ok and type(n) == "number" and n >= 0 then return n end
  return nil
end
HubShelf.bagCount = bagCount

local function groupAsks(o, l)
  local G = NS.HubGroups
  local items = isTable(G) and isFn(G.itemsOfLine) and G.itemsOfLine(l) or {}
  local parts = {}
  for _, it in ipairs(items) do
    if type(it.name) == "string" then
      local n = bagCount(o, it.id)
      parts[#parts + 1] = it.name .. (n and (" \194\183 " .. HubShelf.GROUP_WORDS.have:format(n)) or "")
    end
  end
  return table.concat(parts, ", ")
end

local function placeWords(l)
  local p = l.place
  if not isTable(p) then
    if l.need then return HubShelf.GROUP_WORDS.milestone:format(l.need) end
    return HubShelf.GROUP_WORDS.noPlace
  end
  local s = tostring(p.zoneName or p.zone) .. " " .. string.format("%.1f, %.1f", p.x, p.y)
  if (tonumber(p.more) or 0) > 0 then s = s .. " +" .. p.more end
  return s
end

-- the line's name: the base name, and its tag only when it says something the line does not (the giver is in From)
local function lineName(l)
  local base = tostring(l.base or l.name or "")
  local tag = type(l.tag) == "string" and l.tag or nil
  if tag and tag:find("^from ") then tag = nil end
  return tag and (base .. " (" .. tag .. ")") or base
end

-- the head's summary (design A): who gives the group's quests and where, then what they ask
local function headSummary(g)
  if g.style == "supply" then return g.delivery or "" end
  local seen, parts, givers = {}, {}, {}
  for _, l in ipairs(g.lines or {}) do
    if l.from and not givers[l.from] then givers[l.from] = true givers[#givers + 1] = l.from end
  end
  -- many givers (thirty flowers, each its own): the places alone; a few: who and where
  local many = #givers > 3
  for _, l in ipairs(g.lines or {}) do
    local who = many and l.where or (l.from and (l.from .. (l.where and (", " .. l.where) or ""))) or nil
    if who and not seen[who] then seen[who] = true parts[#parts + 1] = who end
  end
  return table.concat(parts, " \194\183 ")
end

-- the tooltip of a group's row
function HubShelf.groupTip(r)
  local C = K().C
  local lines = {}
  local g = r.group
  if not isTable(g) then return nil end
  local function add(t, c) lines[#lines + 1] = { text = t, colour = c or C.hubDim } end
  if g.style == "supply" and r.wide ~= "line" then
    if r.wide == "caption" then return nil end
    if g.delivery then add("Deliver sealed crates to " .. g.delivery, C.hubText) end
    if r.wide == "supply" and not r.page then return lines end
    if r.wide == "fill" then
      add("Need " .. r.required .. " · In bags " .. (r.carried or "?") .. " · Short " .. (r.short or "?"))
    elseif r.wide == "crate" then
      add(r.tier .. " · " .. r.class .. " · Requires level " .. (r.level or "?"))
      if r.favor then add(r.favor .. " Merchant's Favor") end
      if r.silver then add(NS.WikiList.money(r.silver)) end
    elseif r.wide == "records" then
      add("These are the quests for handing in sealed crates.")
    end
    if r.page then add("Open details.", C.hubGold)
    elseif r.wide ~= "records" then add("Choose one full stack. Each hand-in earns Merchant's Favor and coins.") end
    return lines
  end
  if r.wide == "head" then
    if g.style == "books" then
      add(HubShelf.GROUP_WORDS.done:format(g.done or 0, g.total or 0) .. " (the game's record of your quests)", C.hubText)
      if isTable(g.next) then add("Next reward: " .. tostring(g.next.name) .. ", at " .. g.next.need .. " books") end
      add(g.fromMe and "Nearest from where you stand." or "Nearest from the librarian: where you stand is not known.")
    else
      add(tostring(g.n) .. " quests: " .. headSummary(g), C.hubText)
    end
    if not g.reveal then add(g.open and "Press: fold them into one row." or "Press: list them all here.") end
    return lines
  end
  if r.wide ~= "line" then return nil end
  local base = HubShelf.tipOf(r.row) or {}
  for _, l in ipairs(base) do lines[#lines + 1] = l end
  if g.style == "books" then
    add("Lies at: " .. placeWords(r), C.hubText)
    if r.distText then add(r.distText .. " from where you stand") end
    if isTable(r.place) then add("Press: show it on the map.") else add("Press: open the quest.") end
  else
    if r.asks and r.asks ~= "" then add("Needs " .. r.asks) end
    if r.bags and r.bags ~= "" then add("In bags " .. r.bags) end
    if r.gives and r.gives ~= "" then add("Gives " .. r.gives, C.hubText) end
    if r.from then add("From: " .. r.from .. (r.where and (", " .. r.where) or "")) end
    add("Press: open the quest at the side; its giver shows on the map.")
  end
  return lines
end

-- the painter handed to WikiList (one per shelf)
function HubShelf.groupPainter(o)
  if not o.groupPaint then
    o.groupPaint = function(f, r, w, h, rec) HubShelf.paintGroupRow(o, f, r, w, h, rec) end
  end
  return o.groupPaint
end

-- the row's own widgets, made the first time each is wanted; rec.used says which this paint shows
local function gfs(rec, f, key, role, size)
  local fs = rec[key]
  if not fs then
    fs = K().text(f, role)
    if size then K().font(fs, role, size) end
    call(fs, "SetWordWrap", false)
    rec[key] = fs
  end
  rec.used[key] = true
  call(fs, "ClearAllPoints")
  call(fs, "SetWidth", 0)
  call(fs, "SetJustifyH", "LEFT")
  call(fs, "Show")
  return fs
end
local function gtex(rec, f, key, colour, layer)
  local t = rec[key]
  if not t then t = K().rect(f, colour, layer or "ARTWORK") rec[key] = t end
  rec.used[key] = true
  K().fill(t, colour)
  call(t, "ClearAllPoints")
  call(t, "Show")
  return t
end
-- the fold arrow: three bars (the shelf's own arrow's way, no game glyph): right while folded, down while open
local function arrow(rec, f, x, h, open)
  local widths = { 7, 4, 1 }
  for i = 1, 3 do
    local t = gtex(rec, f, "arrow" .. i, K().C.hubGold)
    local wd = widths[i]
    if open then
      call(t, "SetPoint", "TOPLEFT", f, "TOPLEFT", x + floor((7 - wd) / 2), -(floor((h - 6) / 2) + (i - 1) * 2))
      call(t, "SetSize", wd, 2)
    else
      call(t, "SetPoint", "TOPLEFT", f, "TOPLEFT", x + (i - 1) * 2, -(floor((h - 7) / 2) + floor((7 - wd) / 2)))
      call(t, "SetSize", 2, wd)
    end
  end
end
-- a fixed column at the row's right: [x, x + width], the text justified in it (the game cuts what does not fit)
local function col(rec, f, key, role, text, x, width, justify, colour)
  local fs = gfs(rec, f, key, role)
  call(fs, "SetPoint", "LEFT", f, "LEFT", x, 0)
  call(fs, "SetWidth", max(1, width))
  call(fs, "SetJustifyH", justify or "LEFT")
  call(fs, "SetText", text or "")
  K().ink(fs, colour)
  return fs
end

-- (review M4) an anchor of a head's text, written down (rec.pins) so the tests can hold the rule that no text of the
-- head is placed by a width: each is anchored to the one before it
local function pin(rec, key, fs, point, rel, relPoint, x, y)
  call(fs, "SetPoint", point, rel, relPoint, x, y)
  rec.pins = rec.pins or {}
  rec.pins[key .. "." .. point] = { rel = rel, relPoint = relPoint }
end

-- M1-122. Read each carried count once per paint, only for visible groups. Sort the
-- resulting lines within their group. Book milestones always follow the actual books.
function HubShelf.prepareGroups(o, rows)
  local seen, block, first = {}, nil, nil
  local function finish()
    if not block then return end
    local key = block[1].group.sort.key
    local ordered = NS.WikiList.sorted(block, { key = key == "bags" and "bagValue" or key }, block[1].group.sort.desc)
    for j, line in ipairs(ordered) do rows[first + j - 1] = line end
    block = nil
  end
  for i, l in ipairs(rows or {}) do
    local g = l.group
    if l.wide == "fill" then
      if seen[l.item] == nil then seen[l.item] = bagCount(o, l.item) or false end
      l.carried, l.short = NS.WikiFactionData.fillCounts(l.required, seen[l.item])
    elseif l.wide == "line" and g and g.columns and g.style ~= "supply" and not l.need then
      if g.hasItems then
        local counts = {}
        l.bagValue = nil
        for j, item in ipairs(l.items) do
          if seen[item.id] == nil then seen[item.id] = bagCount(o, item.id) or false end
          local n = seen[item.id]
          counts[j] = n and tostring(n) or (#l.items > 1 and "?" or "")
          if j == 1 and n then l.bagValue = n end
        end
        l.bags = table.concat(counts, ", ")
      end
      if g.sort then
        if not block then block, first = {}, i end
        block[#block + 1] = l
      end
    else finish() end
  end
  finish()
end

-- Use the list's column geometry and heading buttons. Only a header for the current pooled row can take clicks.
local function groupBoxes(g, w)
  if g.width == w then return g.boxes end
  local books = g.style == "books"
  local cols = { { key = "name", title = books and "Book" or "Quest", min = 105, flex = 1.1 } }
  if g.style == "supply" then
    cols = {
      { key = "name", title = "Crate", min = 154, flex = 1.5 },
      { key = "class", title = "Class", min = 74, flex = 0.8 },
      { key = "level", title = "Min level", width = 85, align = "RIGHT" },
      { key = "favor", title = "Favor", width = 70, align = "RIGHT" },
      { key = "silver", title = "Coins", width = 84, align = "RIGHT" },
    }
  elseif books then
    cols[#cols + 1] = { key = "location", title = "Where", min = 130, flex = 1 }
    cols[#cols + 1] = { key = "yards", title = "Distance", width = 84, align = "RIGHT", drop = 1 }
    cols[#cols + 1] = { key = "handed", title = "Handed in", width = 92, align = "RIGHT" }
  else
    if g.hasItems then
      cols[#cols + 1] = { key = "asks", title = "Needs", min = 93, flex = 0.8 }
      cols[#cols + 1] = { key = "bags", title = "Bags", width = 54, align = "RIGHT" }
    end
    if g.contact then
      cols[#cols + 1] = { key = "contact", title = g.key == "flowers" and "Where" or "From", min = 88, flex = 0.5, drop = 1 }
    end
    cols[#cols + 1] = { key = "gives", title = "Gives", min = 128, flex = 1.15 }
  end
  if g.style ~= "supply" and w > 600 then table.insert(cols, #cols, { key = "level", title = "Lv", width = 38, align = "RIGHT" }) end
  g.width, g.boxes = w, NS.WikiList.fit(cols, w)
  return g.boxes
end

local function groupTitles(o, f, g, rec, w, h)
  local header = rec.header
  if not header then
    header = NS.WikiList.headingStrip(f, function()
      dropEvery("a group column title")
      NS.HubGroups.sortBy(header.group.list, header.group.key, header.sortKey, header.desc)
      dirty(o)
    end)
    rec.header = header
  end
  rec.used.header = true
  header.group, header.sortKey, header.desc = g, g.sort and g.sort.key, g.sort and g.sort.desc
  header:Layout(groupBoxes(g, w), 0, h)
end

local function paintSupply(f, r, w, h, rec, view)
  local C, role = K().C, HubShelf.ROLE.cell
  local function cell(key, text, x, width, colour, align)
    col(rec, f, "supply_" .. key, role, text, x, width, align, colour or C.hubText)
    view[key] = text
  end
  if r.wide == "crate" then
    arrow(rec, f, 25, h, r.open)
    for _, box in ipairs(groupBoxes(r.group, w)) do
      local k = box.key
      local x = k == "name" and 39 or 5
      local text = k == "silver" and NS.WikiList.money(r.silver) or tostring(r[k] or "")
      cell(k, text, box.x + x, box.w - x - 5, (k == "favor" or k == "silver") and C.hubGold, box.align)
    end
  elseif r.wide == "fill" then
    cell("orText", r.orText, 28, 24, C.hubGold)
    cell("name", r.name, 54, w - 264, r.matched and C.hubGold)
    cell("required", "Need " .. r.required, w - 208, 65, C.hubDim, "RIGHT")
    cell("carried", "Bags " .. (r.carried or "?"), w - 142, 67, C.hubText, "RIGHT")
    cell("short", "Short " .. (r.short or "?"), w - 74, 69, r.short == 0 and C.hubGold or C.hubText, "RIGHT")
  elseif r.fold then
    arrow(rec, f, 14, h, r.open)
    cell("name", r.name, 28, w - 137, C.hubGold)
    local noun = r.wide == "tier" and " crate" or " quest"
    cell("count", r.n .. noun .. (r.n == 1 and "" or "s"), w - 108, 103, C.hubDim, "RIGHT")
  elseif r.wide == "supply" then
    local x = r.item and 54 or 14
    cell("name", r.name, x, w - x - 5, r.page and C.hubGold or C.hubDim)
  else
    cell("name", r.name, 28, w - 33)
  end
end

function HubShelf.paintGroupRow(o, f, r, w, h, rec)
  rec.used = {}
  local Sk, C, Z, W = K(), K().C, HubShelf.GROUP, HubShelf.GROUP_WORDS
  local cell, name = HubShelf.ROLE.cell, HubShelf.ROLE.name
  local g = r.group or {}
  local view = { kind = r.wide }
  if r.wide == "head" then
    local tint = gtex(rec, f, "tint", C.hubPanel2, "BACKGROUND")
    call(tint, "SetAllPoints", f)
    arrow(rec, f, Z.pad, h, g.open or g.reveal)
    local title = gfs(rec, f, "title", name)
    call(title, "SetPoint", "LEFT", f, "LEFT", Z.pad + Z.arrow + 8, 0)
    local count = tostring(g.n) .. (g.style == "supply" and (g.n == 1 and " quest" or " quests") or "")
    call(title, "SetText", tostring(g.title) .. (g.n == 0 and "" or " (" .. count .. ")"))
    Sk.ink(title, C.hubGold)
    -- the right end first: "35 more" (books, folded) or "fold" (opened); a group of design A says nothing there
    local rightText = g.open and W.fold or ((g.style == "books" and (g.more or 0) > 0) and W.more:format(g.more) or nil)
    if g.reveal or g.style == "supply" or (g.list == "done" and not g.open) then rightText = nil end
    local right = nil
    if rightText then
      right = gfs(rec, f, "right", cell)
      call(right, "SetPoint", "RIGHT", f, "RIGHT", -Z.pad, 0)
      call(right, "SetJustifyH", "RIGHT")
      call(right, "SetText", rightText)
      Sk.ink(right, C.hubGold)
    end

    if g.style == "books" then
      local pr = gfs(rec, f, "progress", cell)
      pin(rec, "progress", pr, "LEFT", title, "RIGHT", Z.gap, 0)
      call(pr, "SetText", W.done:format(g.done or 0, g.total or 0))
      Sk.ink(pr, C.hubText)
      local track = gtex(rec, f, "track", C.hubLine2)
      call(track, "SetPoint", "LEFT", pr, "RIGHT", Z.gap, 0)
      call(track, "SetSize", Z.bar, Z.barH)
      local share = ((g.total or 0) > 0) and ((g.done or 0) / g.total) or 0
      if share > 0 then
        local fill = gtex(rec, f, "fill", C.hubGold)
        call(fill, "SetPoint", "LEFT", track, "LEFT", 0, 0)
        call(fill, "SetSize", max(1, floor(Z.bar * math.min(1, share) + 0.5)), Z.barH)
      end

      if isTable(g.next) then
        local nx = gfs(rec, f, "next", cell)
        call(nx, "SetPoint", "LEFT", track, "RIGHT", Z.gap, 0)
        if right then call(nx, "SetPoint", "RIGHT", right, "LEFT", -Z.gap, 0)
        else call(nx, "SetPoint", "RIGHT", f, "RIGHT", -Z.pad, 0) end
        local nt = ((g.done or 0) >= (tonumber(g.next.need) or math.huge)) and W.ready:format(tostring(g.next.name), g.next.need)
          or W.next:format(g.next.need, tostring(g.next.name))
        call(nx, "SetText", nt)
        Sk.ink(nx, C.hubDim)
        view.next = nt
      end
      view.progress = W.done:format(g.done or 0, g.total or 0)
      local pp = rec.pins and rec.pins["progress.LEFT"]
      view.progressAt = pp and pp.rel == title and pp.relPoint == "RIGHT" or nil   -- (tests: anchored to the title)
    else
      local sm = gfs(rec, f, "summary", cell)
      pin(rec, "summary", sm, "LEFT", title, "RIGHT", Z.gap + 4, 0)
      if right then call(sm, "SetPoint", "RIGHT", right, "LEFT", -Z.gap, 0)
      else call(sm, "SetPoint", "RIGHT", f, "RIGHT", -Z.pad, 0) end
      if g.style == "supply" then call(sm, "SetJustifyH", "RIGHT") end
      call(sm, "SetText", headSummary(g))
      Sk.ink(sm, C.hubDim)
      view.summary = headSummary(g)
      local sp = rec.pins and rec.pins["summary.LEFT"]
      view.summaryAt = sp and sp.rel == title and sp.relPoint == "RIGHT" or nil
    end
    view.title, view.right = tostring(g.title), rightText
  elseif g.columns and r.wide == "caption" and r.text == "" then
    groupTitles(o, f, g, rec, w, h)
    view.heads = rec.header.view.heads
  elseif g.style == "supply" then
    paintSupply(f, r, w, h, rec, view)
  elseif g.columns and r.wide == "line" then
    local cells = { name = g.contact and lineName(r) or r.name, level = r.lvText, location = placeWords(r), yards = r.distText }
    for _, box in ipairs(groupBoxes(g, w)) do
      local k = box.key
      local text = cells[k] or r[k] or ""
      local colour = k == "gives" and C.hubGold or (k == "contact" or k == "location") and C.hubDim or C.hubText
      col(rec, f, "special_" .. k, k == "name" and name or cell, text, box.x + 5, box.w - 10, box.align, colour)
      view[k] = text
    end
  elseif r.wide == "caption" then
    local x = Z.indent
    if g.style ~= "books" then
      -- the small table's titles, in the lines' own columns
      local t = HubShelf.groupCols(w, false)
      local heads = { name = "QUEST", asks = "ASKS", from = "FROM", lv = "LV", gives = "GIVES" }
      for _, key in ipairs({ "name", "asks", "from", "lv", "gives" }) do
        local c = t[key]
        if c then col(rec, f, "h_" .. key, "small", heads[key], c.x, c.w, c.j, C.hubDim) end
      end
      view.text = "QUEST ASKS FROM LV GIVES"
    else
      local cap = gfs(rec, f, "caption", "small")
      call(cap, "SetPoint", "LEFT", f, "LEFT", x, 0)
      call(cap, "SetPoint", "RIGHT", f, "RIGHT", -Z.pad, 0)
      call(cap, "SetText", tostring(r.text or ""):upper())
      Sk.ink(cap, C.hubDim)
      view.text = tostring(r.text or ""):upper()
    end
  elseif r.wide == "line" then
    local books = g.style == "books"
    local t = HubShelf.groupCols(w, books)
    local lvColour = type(r.levelColour or r.colour) == "string" and Sk.questLevelColour(HubShelf.levelKey(r.levelColour or r.colour)) or C.hubText
    if books then
      if r.nth then col(rec, f, "nth", cell, tostring(r.nth), Z.indent, Z.nth, "LEFT", C.hubDim) end
      col(rec, f, "name", name, lineName(r), t.name.x, t.name.w, "LEFT", C.hubText)
      col(rec, f, "where", cell, placeWords(r), t.where.x, t.where.w, "LEFT", C.hubDim)
      col(rec, f, "lv", cell, tostring(r.lvText or ""), t.lv.x, t.lv.w, "RIGHT", lvColour)
      col(rec, f, "dist", cell, r.distText or "", t.dist.x, t.dist.w, "RIGHT", C.hubDim)
      view.where, view.dist = placeWords(r), r.distText
    else
      col(rec, f, "name", name, lineName(r), t.name.x, t.name.w, "LEFT", C.hubText)
      if t.asks then col(rec, f, "asks", cell, groupAsks(o, r), t.asks.x, t.asks.w, "LEFT", C.hubText) view.asks = groupAsks(o, r) end
      local fw = tostring(r.from or "") .. (r.where and (" \194\183 " .. r.where) or "")
      col(rec, f, "from", cell, fw, t.from.x, t.from.w, "LEFT", C.hubDim)
      col(rec, f, "lv", cell, tostring(r.lvText or ""), t.lv.x, t.lv.w, "RIGHT", lvColour)
      -- what it gives: the XP as the data writes it, else the reputation (the cards' words), else nothing
      local xp = type(r.xpText) == "string" and r.xpText or ""
      local gives = xp
      if xp == "" or xp == (NS.HubShelfData or {}).REPUTATION then gives = (isTable(r.rep) and r.rep.text) or xp end
      col(rec, f, "gives", "body", gives, t.gives.x, t.gives.w, "RIGHT", gives == xp and C.hubXp or K().rewardColour("rep"))
      view.from, view.gives = fw, gives
    end
    -- "show": a small framed word at the right end (the whole line is the press); a book with no place has none
    if t.show and (not books or isTable(r.place)) then
      local sfs = col(rec, f, "show", cell, W.show, t.show.x, t.show.w, "CENTER", C.hubGold)
      if not rec.showEdge then rec.showEdge = Sk.edge(f, C.hubLine2, "BORDER") end
      for side, tx in pairs(rec.showEdge) do
        call(tx, "ClearAllPoints")
        if side == "top" or side == "bottom" then
          call(tx, "SetPoint", side == "top" and "TOPLEFT" or "BOTTOMLEFT", f, "TOPLEFT", t.show.x, side == "top" and -3 or -(h - 3))
          call(tx, "SetSize", t.show.w, 1)
        else
          call(tx, "SetPoint", "TOPLEFT", f, "TOPLEFT", side == "left" and t.show.x or (t.show.x + t.show.w - 1), -3)
          call(tx, "SetSize", 1, h - 6)
        end
        call(tx, "Show")
      end
      rec.edgeOn = true
      view.show = true
    end
    view.name = lineName(r)
  end
  if rec.header and not rec.used.header then
    rec.header:Layout({}, 0, 0)
    rec.used.header = true
  end
  -- what this paint did not use is hidden
  for key, v in pairs(rec) do
    if key ~= "used" and key ~= "showEdge" and key ~= "edgeOn" and key ~= "view" and key ~= "pins" and not rec.used[key] and isTable(v) then
      call(v, "Hide")
    end
  end
  if rec.showEdge and not rec.used.show then
    for _, tx in pairs(rec.showEdge) do call(tx, "Hide") end
  end
  rec.view = view
end

-- the columns of a group's line at width w: { key = { x, w, j } }, fixed widths from the right, the name the rest.
-- Narrow rows drop "show" first (under GROUP.wideShow), then a table's "asks" (under GROUP.wideAsks)
function HubShelf.groupCols(w, books)
  local Z = HubShelf.GROUP
  local out = {}
  local right = w - Z.pad
  if w >= Z.wideShow then
    out.show = { x = right - Z.show, w = Z.show, j = "CENTER" }
    right = right - Z.show - Z.gap
  end
  if books then
    out.dist = { x = right - Z.dist, w = Z.dist, j = "RIGHT" }
    right = right - Z.dist - Z.gap
    out.lv = { x = right - Z.lv, w = Z.lv, j = "RIGHT" }
    right = right - Z.lv - Z.gap
    local ww = floor(w * 0.30)
    out.where = { x = right - ww, w = ww, j = "LEFT" }
    right = right - ww - Z.gap
    local x0 = Z.indent + Z.nth
    out.name = { x = x0, w = max(1, right - x0), j = "LEFT" }
  else
    out.gives = { x = right - Z.gives, w = Z.gives, j = "RIGHT" }
    right = right - Z.gives - Z.gap
    out.lv = { x = right - Z.lv, w = Z.lv, j = "RIGHT" }
    right = right - Z.lv - Z.gap
    local fw = floor(w * 0.24)
    out.from = { x = right - fw, w = fw, j = "LEFT" }
    right = right - fw - Z.gap
    if w >= Z.wideAsks then
      local aw = floor(w * 0.20)
      out.asks = { x = right - aw, w = aw, j = "LEFT" }
      right = right - aw - Z.gap
    end
    out.name = { x = Z.indent, w = max(1, right - Z.indent), j = "LEFT" }
  end
  return out
end

-- the slot, registered at load (a table and functions only: no frame is made before the window asks)
if isTable(NS.Hub) and isFn(NS.Hub.slot) then
  NS.Hub.slot{ key = "shelf", build = HubShelf.build, layout = HubShelf.layout, paint = HubShelf.paint,
    hide = HubShelf.hide }
end
