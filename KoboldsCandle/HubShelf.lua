-- Kobold's Candle: the hub's shelf under the map: a strip of tabs, each with its count ("You can take 7"), and one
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
--   HubShelf.view(frame) -> what the last paint drew (tests and scenes read it): tabs { key, text, x, y, w, h, line,
--                                     chosen, how, shown }, lines, stripH, tab, list (the WikiList), listShown,
--                                     message, note, ready, frames (every frame this shelf and its lists made),
--                                     repaints (the waiting work's own repaints), fold { x, w, shut }
--   HubShelf.shut() / HubShelf.setShut(on)  the shelf folded to its tab strip (the window reads it for Hub.rects'
--                                     opts.shelfShut and lays the hub out again on HubShelf.onShut(fn)). The control is
--                                     the small arrow at the right end of the first tab line (plan item B11). Folded,
--                                     the first tab line alone shows (Hub.rects gives the shelf one strip's height);
--                                     a tab's click unfolds it.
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
local floor, max = math.floor, math.max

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
HubShelf.SIZE = { tabs = 28, startX = 10, padX = 11, padMin = 5, line = 2, head = 20, row = 22, mark = 15, chip = 15 }
HubShelf.ROLE = { tab = "button", name = "body", cell = "pgBody", note = "pgNote" }
HubShelf.TAB_SIZE = 13                           -- the tab face: the button role's own size (the mock-up's was 14)
HubShelf.NOTE_H = 16                             -- the model's note: one quiet line at the foot of the list
HubShelf.FOLD_W = 22                             -- the fold arrow's box at the right end of the first tab line
HubShelf.DIM_KEYS = { where = true, type = true, what = true, friendly = true, next = true }  -- dim cells (part 3)
-- which column goes first when the shelf is too narrow (WikiList's `drop`: the highest first), for a model column that
-- names none; the name, the mark and the money never go. (2026-12-14, review SF2) The chain mark goes BEFORE From /
-- Still needs: at the smallest window (the shelf 528 wide) From then stays, so a quest's tag is its short one and two
-- quests of one name are told apart by who gives them, not by a tag so long that the name was cut to two letters.
HubShelf.DROP = { where = 6, next = 6, friendly = 6, chain = 5.5, rep = 5.2, what = 5, from = 5, needs = 5, source = 5,
  does = 5, type = 4, points = 3, prof = 3, owned = 3, level = 2, xp = 1, quests = 3 }
-- The quest tabs' column widths in this look (2026-12-14, the smaller faces: a quest's name at 13 needs less than it did
-- at 17, and "From" and "Where" were cut at a 738 wide shelf). By the model's column key; `width` fixed, else `min` and
-- `flex` (WikiList.fit). At 738 wide: Quest 199, From 122, Where 123 (232, 134, 107 before); at 978: 307, 170, 207. Only the two quest
-- tabs (QUEST_TABS): every other tab keeps the model's own widths.
-- (2026-12-15) the three status lists (M1-090..092) are quest lists too; the Level column is gone (M1-087: the levels
-- hang after the name), which gave the name its 50; Rep (M1-089) is narrow and goes before From on a narrow shelf
HubShelf.QUEST_TABS = { take = true, have = true, notyet = true, never = true, done = true }
HubShelf.QUEST_COLS = {
  name = { min = 165, flex = 0.5 },   -- (M1-087 fix round) less: the two level columns (76) follow it
  from = { min = 90, flex = 0.2 }, needs = { min = 112, flex = 0.2 },
  where = { min = 86, flex = 0.3 }, next = { min = 105, flex = 0.35 },
  rep = { min = 74, flex = 0.15 }, why = { min = 150, flex = 0.5 }, note = { min = 80, flex = 0.1 },
  -- XP and Gold a little narrower than the model's (72, 64): "2,850 xp" and "3s 50c" need less; Rep gets it
  xp = { width = 62 }, money = { width = 54 },
}
-- (M1-087) the levels after a quest's name: "33 · min 28", in the name's colour (the difficulty colour). In the name's tail (WikiList's `tail`: hung from the name's own right edge, never
-- placed by a width; the name is cut before it). Two spaces after a tag.
-- (M1-090..092) the quest-status chips on the "You can take" tab: a band of their own over the table (as the Items tab
-- has chips); the band is CHIPS_H high. Chip faces: the `small` role at CHIP_SIZE.
HubShelf.CHIPS_H = 20
HubShelf.CHIP = { size = 12, padX = 7, gap = 4, h = 16, startX = 8 }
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
  if not map then personKept[memo] = false return nil end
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

-- (review of M1-097 M1) is the chat-link modifier held now (read only, the same rule as Game.lua's: the game's
-- IsModifiedClick("CHATLINK") first, else IsShiftKeyDown): a body's name box hands a shift-click to its row
function HubShelf.linkHeld()
  local mc = rawget(_G, "IsModifiedClick")
  if isFn(mc) then
    local ok, v = pcall(mc, "CHATLINK")
    if ok and v ~= nil then return v == true or v == 1 end
  end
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

local function pressRow(o, row, part, tabKey)
  if not isTable(row) then return false end
  if HubShelf.dropFind then HubShelf.dropFind(o, "a row") end    -- (M1-088) a press of ours gives the keyboard back
  if row.wide ~= nil then return HubShelf.pressGroupRow(o, row) end      -- (M1-094) a quest group's own row
  if part == "person" then return pressPerson(o, row) end                -- (M1-097) a person's name: on the map
  local st = isTable(o.host) and o.host.state or nil
  local tab = tabKey or (o.model and o.model.tab or nil)     -- tabKey: a body's own tab (HubShelf.pickFromBody)
  local H = hub()
  if row.kind == "quest" then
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
  if tab == "mob" or tab == "boss" then   -- a boss row is picked like a monster's (S26): its mark, its floor, its page at the side
    -- (a creature row on another tab, an Items tab's vendor or a Professions tab's trainer, opens its page below)
    -- a monster: at the side (S25) and on the map (S13); an open quest is closed first (it only closes the quest)
    if isTable(st) and st.open == true and isFn(st.back) then st:back() end
    said(o, "pick " .. tostring(row.kind) .. " " .. tostring(row.id))
    if H and isFn(H.select) then H.select(row) end
    return true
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
HubShelf.LEVEL_COLS = { lv = 30, min = 46 }
-- (review H1, 2026-12-15) the owner's wider font cut every "min NN" at 46 (it needs about 46 for the text alone). The
-- two widths are now MEASURED by the client (Skin.textWidth of the widest words the columns hold, in their own face)
-- plus the cell's padding, never less than LEVEL_COLS; the room comes from the name's column (it is the flexible one).
-- Measured once per shelf frame (the face does not change while the game runs).
HubShelf.LEVEL_SAMPLES = { lv = { "60", "all" }, min = { "min 60" } }
HubShelf.LEVEL_PAD = 10
function HubShelf.levelWidths(o)
  if isTable(o) and isTable(o.levelW) then return o.levelW end
  local out = { lv = HubShelf.LEVEL_COLS.lv, min = HubShelf.LEVEL_COLS.min }
  local f = isTable(o) and o.frame or nil
  if f then
    local Sk = K()
    local fs = o.levelFs
    if not fs then fs = Sk.text(f, HubShelf.ROLE.cell) o.levelFs = fs call(fs, "Hide") end
    for key, words in pairs(HubShelf.LEVEL_SAMPLES) do
      for _, t in ipairs(words) do
        call(fs, "SetText", t)
        local wd = Sk.textWidth(fs, HubShelf.ROLE.cell)
        if type(wd) == "number" then out[key] = max(out[key], math.ceil(wd) + HubShelf.LEVEL_PAD) end
      end
    end
    call(fs, "SetText", "")
    o.levelW = out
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
  local lv = { key = "lv", title = "", kind = "text", sortable = false, width = W.lv, min = false,
    flex = false, role = HubShelf.ROLE.cell }
  lv.text = function(r) local a = HubShelf.levelWords(r) return a or "" end
  lv.colour = function(r)
    if isTable(r) and type(r.colour) == "string" then return K().colour(r.colour) end
    return C.hubText
  end
  local mn = { key = "min", title = "", kind = "text", sortable = false, width = W.min, min = false,
    flex = false, role = HubShelf.ROLE.cell }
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
  if type(r.why) == "string" and r.why ~= "" then lines[#lines + 1] = { text = r.why, colour = C.hubText } end
  if isTable(r.rep) and isTable(r.rep.lines) then
    for _, l in ipairs(r.rep.lines) do lines[#lines + 1] = { text = l, colour = C.hubText } end
  end
  return #lines > 0 and lines or nil
end

local function copyColumn(holder, src, tab)
  holder.src = src
  local C = K().C
  local c = setmetatable({}, { __index = function(_, k) return holder.src[k] end })
  local key = src.key
  -- the quest tabs' own widths in this look (a fixed model column given a min and a share loses its `width`)
  local own = HubShelf.QUEST_TABS[tab] and HubShelf.QUEST_COLS[key] or nil
  if isTable(own) then
    if tonumber(own.width) then c.width, c.min, c.flex = own.width, false, false
    else c.width, c.min, c.flex = false, tonumber(own.min) or false, tonumber(own.flex) or false end
  end
  c.title = tostring(src.title or ""):upper()        -- the mock-up's small capitals
  c.sortable = false                                  -- the mock-up sorts nothing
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
      if isTable(r) and type(r.colour) == "string" then return K().colour(r.colour) end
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
  local ok, n, of = pcall(B.count, o.ctx)
  if not ok then bodyFail(o, key, "count", n) return nil end
  -- (M1-088) with ctx.find on: n matches of `of` (the list's whole); a body that gives one number keeps its label
  if type(n) ~= "number" then return nil end
  return n, type(of) == "number" and of or nil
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

-- the shown body in its box: under the strip and the "Showing" band, w x h; laid out when that changed. -> shown
local function placeBody(o, key, showH, h)
  local B, r = HubShelf.bodyOf(key), o.bodies[key]
  if not (B and r and r.frame) or r.failed then return false end
  local box = o.bodyBox
  call(box, "ClearAllPoints")
  call(box, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -(o.stripH + showH))
  call(box, "SetSize", o.w, h)
  call(box, "Show")
  if r.w ~= o.w or r.h ~= h then
    call(r.frame, "ClearAllPoints")
    call(r.frame, "SetPoint", "TOPLEFT", box, "TOPLEFT", 0, 0)
    call(r.frame, "SetSize", o.w, h)
    if isFn(B.layout) then
      local ok, err = pcall(B.layout, r.frame, o.w, h)
      if not ok then bodyFail(o, key, "layout", err) return false end
    end
    r.w, r.h, r.fresh = o.w, h, true
    o.view.bodyLayouts = (o.view.bodyLayouts or 0) + 1
  end
  if not r.shown then r.shown, r.fresh = true, true end
  call(r.frame, "Show")
  o.view.bodyBox = { y = o.stripH + showH, w = o.w, h = h }
  return true
end

-- one paint of the shown body, and whether its sliced job still runs (busy). -> painted
local function paintBody(o, key, env)
  local B, r = HubShelf.bodyOf(key), o.bodies[key]
  if not (B and r and r.frame and r.shown) then return false end
  local ctx = ctxOf(o, env)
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
function HubShelf.bodyChanged(frame)
  local own = bodyOwner[frame]
  if not (own and own.o.shownBody == own.key) then return false end
  repaint(own.o)
  return true
end

HubShelf.bodyTick, HubShelf.bodyCountOf, HubShelf.bodyHide, HubShelf.bodyPlace, HubShelf.bodySettle = bodyTick, bodyCount, hideBody, placeBody, settleBody

---------------------------------------------------------------------------------------------------------------
-- (M1-088, 2026-12-15; notes/hub-tab-search.md) A search box of each tab's own. The owner in game: "Search bar is
-- needed for monsters tab as well as any tab it would be useful. Not connected to the main search bar". ONE small edit
-- box of the shelf's (one per shelf frame, made the first time a tab that has it shows), in the strip the tab already
-- has, at its right end: the chips band (the take tab's status chips), the column head (a plain table), a body's own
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
local function dropEvery(why)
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
    for _, k in ipairs({ "cards", "bar", "side", "mapTools" }) do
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

local function findWidget(o)
  if o.find then return o.find end
  if not isFn(CreateFrame) then return nil end
  local okB, b = pcall(CreateFrame, "EditBox", nil, o.frame)
  if not okB or not isTable(b) then return nil end
  o.made = o.made + 1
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
      local ok, err = pcall(HubShelf.clearFind, o.frame)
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
      if user == false or not fd.tab then return end   -- our own SetText (the tab changed): nothing to narrow
      HubShelf.finds[fd.tab] = t
      HubShelf.findLog.keys = HubShelf.findLog.keys + 1
      fd.idle = 0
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
      Sk.edgeColour(fd.edge, C.hubGold)
      fd.idle = 0
      listenMouse(fd, true)
      pcall(HubShelf.hookClicks)
    end)
    b:SetScript("OnEditFocusLost", function()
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
  fd = fd or findWidget(o)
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
  dropFind(o, "cleared")
  local had = HubShelf.finds[tab] ~= nil and HubShelf.finds[tab] ~= ""
  HubShelf.finds[tab] = nil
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
  o.fold = HubShelf.foldWidget(o)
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
  dropFind(o, "a tab")                                   -- (M1-088) switching tab gives the keyboard back
  if HubShelf.shutOn then HubShelf.setShut(false) end   -- a tab chosen on the folded shelf: the list it asked for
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
local function moreWidget(o)
  if o.more then return o.more end
  local Sk, C = K(), K().C
  local b = make(o, "Button", o.strip)
  local m = { b = b }
  m.fs = Sk.text(b, HubShelf.ROLE.tab, C.hubDim)
  Sk.font(m.fs, HubShelf.ROLE.tab, HubShelf.TAB_SIZE)
  call(m.fs, "SetText", HubShelf.MORE .. " \226\150\190")   -- "More" and a small down arrow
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

local function paintTabs(o, m)
  local Sk, Z, C = K(), HubShelf.SIZE, K().C
  local tabs = isTable(m.tabs) and m.tabs or {}
  local right = o.w - HubShelf.FOLD_W - 2                  -- the fold arrow keeps the strip's right end (its margin)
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
    local bn, bof = HubShelf.bodyCountOf(o, td.key)
    if bn ~= nil then n = bn end
    if o.bodies[td.key] then o.bodies[td.key].n, o.bodies[td.key].of = bn, bof end
    if type(bn) == "number" and type(bof) == "number" then text = text .. " " .. tostring(bn) .. "/" .. tostring(bof)
    elseif bn == nil and isTable(td.found) then text = text .. " " .. tostring(td.found.n) .. "/" .. tostring(td.found.of)
    elseif type(n) == "number" then text = text .. " " .. tostring(n) end
    call(t.fs, "SetText", text)
    local tw, how = Sk.textWidth(t.fs, HubShelf.ROLE.tab)
    t.text, t.tw, t.how = text, floor(tw + 0.5), how
    sum = sum + t.tw
  end
  o.ctx.find = HubShelf.findOf(m.tab)
  local n = #tabs
  local pad = Z.padX
  if n > 0 and sum + 2 * pad * n > avail then pad = max(Z.padMin, floor((avail - sum) / (2 * n))) end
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
    local mw = floor(Sk.textWidth(more.fs, HubShelf.ROLE.tab) + 0.5) + 2 * pad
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
    local mw = floor(Sk.textWidth(more.fs, HubShelf.ROLE.tab) + 0.5) + 2 * pad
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
  HubShelf.placeFold(o)
  call(o.strip, "SetSize", o.w, o.stripH)
  o.view.tabs, o.view.lines, o.view.stripH, o.view.pad = rec, 1, o.stripH, pad
end

-- (tests) the More popup's record: { frame, rows = { { b, key } } } | nil
function HubShelf._more(frame) local o = objs[frame] return o and o.morePop or nil end

-- "More" pressed: the tabs that did not fit, one box each, in a popup hung under the button (NS.Window.popup; the
-- rows a level above the popup, a HIGHLIGHT each). A row pressed chooses that tab and closes the popup.
HubShelf.MORE_ROW = 26
function HubShelf.pressMore(frame)
  local o = objs[frame]
  if not (o and o.more and o.hiddenTabs and #o.hiddenTabs > 0) then return false end
  dropFind(o, "More")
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
  if isTable(W) and isFn(W.popupShown) and W.popupShown() == p.frame then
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
  local n, of = bodyCount(o, key)
  local r = o.bodies[key]
  if r and (r.n ~= n or r.of ~= of) then paintTabs(o, m) end
  local spot = o.view.find and o.view.find.spot or nil
  if n == 0 and spot and spot.listY and o.view.bodyShown then HubShelf.placeNothing(o, spot.listY, text)
  else HubShelf.placeNothing(o, nil) end
end

-- the list of a tab: made the first time that tab (with those column keys) is shown, then kept with its scroll place
local function listFor(o, m)
  -- (M1-090..092) each status list of the take tab is its own list (its own scroll place)
  local sig = sigOf(tostring(m.tab) .. (m.view and ("/" .. tostring(m.view)) or ""), m.columns)
  local e = o.lists[sig]
  local WL = NS.WikiList
  if e then
    for i, c in ipairs(m.columns or {}) do if isTable(c) then e.holders[i].src = c end end
    return e
  end
  if not (isTable(WL) and isFn(WL.create)) then return nil end
  local holders, cols = {}, {}
  for i, c in ipairs(m.columns or {}) do
    if isTable(c) then
      holders[i] = {}
      cols[#cols + 1] = copyColumn(holders[i], c, m.tab)
      -- (M1-087) the levels' two fixed columns right after a quest list's name
      if c.key == "name" and HubShelf.QUEST_TABS[m.tab] then
        local lv, mn = levelColumns(o)
        cols[#cols + 1] = lv
        cols[#cols + 1] = mn
      end
    end
  end
  e = { sig = sig, holders = holders }
  e.opts = {
    look = "hub", rowH = HubShelf.SIZE.row, headH = HubShelf.SIZE.head, footer = false, columns = cols,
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
      pressRow(o, r, key == "name" and "name" or "row")
    end,
  }
  e.list = WL.create(o.frame, e.opts)
  o.lists[sig] = e
  return e
end

local function place(o)
  local m = o.model
  if not m then return end
  paintTabs(o, m)
  local e = o.shownList
  local Z = HubShelf.SIZE
  -- (review S13 SF2) the "Showing" line has a band of its own above the table's head: the table moves down by that
  -- band while something is shown (honest), and its column titles stay
  local showH = (o.showing and o.show) and HubShelf.SHOW_H or 0
  local listH = o.h - o.stripH - showH
  -- (Bodies) a tab's own body instead of the table: the whole box under the strip and the band; every other body away
  local bodyKey = o.shownBody
  for key in pairs(o.bodies) do if key ~= bodyKey then HubShelf.bodyHide(o, key) end end
  o.view.bodyShown = false
  if bodyKey then
    HubShelf.placeChips(o, m, nil)
    for _, other in pairs(o.lists) do call(other.list.frame, "Hide") end
    o.view.listShown, o.view.note = false, nil
    call(o.noteFs, "Hide")
    if not HubShelf.shutOn and listH >= Z.row and HubShelf.bodyPlace(o, bodyKey, showH, listH) then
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
  local roomy = not HubShelf.shutOn and listH >= Z.head + Z.row
  for _, other in pairs(o.lists) do
    if other ~= e or not roomy then call(other.list.frame, "Hide") end
  end
  o.view.listShown = false
  if not (e and roomy) then HubShelf.placeShowing(o, nil) HubShelf.placeFind(o, nil) HubShelf.placeNothing(o, nil) end
  -- (M1-090..092) the quest-status chips: their own band over the table's head, while a head and a row still fit
  local chipsH = 0
  -- (review H2) the band also holds "Back to <zone>" while the shelf keeps the books' zone
  if e and roomy and ((isTable(m.views) and #m.views > 0) or o.pin) and listH - HubShelf.CHIPS_H >= Z.head + Z.row then
    chipsH = HubShelf.CHIPS_H
  end
  HubShelf.placeChips(o, m, chipsH > 0 and (o.stripH + showH) or nil)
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
  if e.w ~= o.w or e.h ~= listH then
    e.w, e.h = o.w, listH
    L:Layout(o.w, listH)
  end
  L:ScrollTo(keep)
  o.view.listShown = true
  HubShelf.placeShowing(o, L)
  -- (M1-088) the tab's search box: the chips band's right end, else the column head's; the "nothing matches" line in
  -- the first row's place
  local top = o.stripH + showH
  local spot = nil
  if HubShelf.hasFind(m.tab) then
    spot = chipsH > 0 and { y = top, h = chipsH, listY = top + chipsH + Z.head }
      or { y = top, h = Z.head, listY = top + Z.head }
  end
  -- on the head (no chips band): the titles under the box give way (WikiList opts.headClear, read at the head's paint)
  local clear = (spot and chipsH == 0) and o.findW or 0
  if clear ~= (o.findClear or 0) then
    o.findClear = clear
    if isFn(L.paintHead) then pcall(L.paintHead, L) end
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
  o.nothingText = (not body and isTable(m.found) and m.found.n == 0) and m.found.text or nil
  if e then
    -- the box on a plain table's head (no chips band): the head's titles under it give way (WikiList headClear)
    e.opts.headClear = e.opts.headClear or function() return o.findClear or 0 end
    if o.nothingText then message = "" end
    e.opts.empty = message
    if e.list.laid then e.keep = e.list.view.first or 0 end   -- kept: place() scrolls back to it (clamped)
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
    if o.shownBody ~= body or (o.view.bodyShown and not paintBody(o, body, env)) then
      return HubShelf.paint(frame, scopes, env)
    end
    HubShelf.afterBodyPaint(o, m)
  end
  local v = o.view
  v.tab, v.ready, v.list = m.tab, m.ready ~= false, e and e.list or nil
  v.body, v.bodyFrame = o.shownBody, o.shownBody and o.bodies[o.shownBody].frame or nil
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

function HubShelf.view(frame)
  local o = objs[frame]
  return o and o.view or nil
end
-- the fold arrow's button (tests and scenes press it)
function HubShelf.foldButton(frame)
  local o = objs[frame]
  return o and o.fold and o.fold.b or nil
end

-- The fold arrow (plan item B11; the mock-up has none: hub_0 shows the shelf open): a small box at the right end of
-- the first tab line, an arrow of three bars of our own (no game texture named): pointing down while the shelf is
-- open (fold it away), up while it is folded. Its click is HubShelf.setShut.
function HubShelf.foldWidget(o)
  local Sk = K()
  local b = make(o, "Button", o.strip)
  local fd = { b = b, bars = {} }
  for i = 1, 3 do
    local bar = Sk.rect(b, Sk.C.hubDim, "ARTWORK")
    fd.bars[i] = bar
  end
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function()
      local ok, err = pcall(HubShelf.setShut, not HubShelf.shutOn)
      if not ok then caught("the shelf's fold", err) end
    end)
    b:SetScript("OnEnter", function() for _, bar in ipairs(fd.bars) do Sk.fill(bar, Sk.C.hubGold) end end)
    b:SetScript("OnLeave", function() for _, bar in ipairs(fd.bars) do Sk.fill(bar, Sk.C.hubDim) end end)
  end
  return fd
end

function HubShelf.placeFold(o)
  local fd = o.fold
  if not fd then return end
  local Z, W = HubShelf.SIZE, HubShelf.FOLD_W
  local x = o.w - W
  call(fd.b, "ClearAllPoints")
  call(fd.b, "SetPoint", "TOPLEFT", o.strip, "TOPLEFT", x, 0)
  call(fd.b, "SetSize", W, Z.tabs)
  -- three bars 9, 5 and 1 wide, 2 high, centred: a small triangle; the widest at the top points down
  local widths = { 9, 5, 1 }
  local down = not HubShelf.shutOn
  local top = floor((Z.tabs - 6) / 2)
  for i, bar in ipairs(fd.bars) do
    local wd = widths[down and i or (4 - i)]
    call(bar, "ClearAllPoints")
    call(bar, "SetPoint", "TOPLEFT", fd.b, "TOPLEFT", floor((W - wd) / 2), -(top + (i - 1) * 2))
    call(bar, "SetSize", wd, 2)
  end
  call(fd.b, "Show")
  o.view.fold = { x = x, w = W, shut = not down, down = down }
end

-- the shelf folded to its tab strip: kept for the session; the window lays the hub out again on the news
local shutFns = {}
HubShelf.shutOn = false
function HubShelf.shut() return HubShelf.shutOn == true end
function HubShelf.onShut(fn) if isFn(fn) then shutFns[#shutFns + 1] = fn end end
function HubShelf.setShut(on)
  on = on == true
  if on == HubShelf.shutOn then return false end
  HubShelf.shutOn = on
  for _, o in pairs(objs) do dropFind(o, "the fold") end
  for _, fn in ipairs(shutFns) do
    local ok, err = pcall(fn, on)
    if not ok then caught("the shelf folded", err) end
  end
  for f, o in pairs(objs) do if o.model then place(o) HubShelf.bodySettle(o) end end
  return true
end

---------------------------------------------------------------------------------------------------------------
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
  if isTable(sel) then
    local P = NS.HubPicks
    local s = nil
    -- the pick as the map SHOWN gives it (HubPicks.lineOf: a continent says "not on this map", a dungeon's boss its mark)
    local read = isTable(P) and not P.STUB and (isFn(P.lineOf) and P.lineOf or P.of) or nil
    if read then
      local ok, r
      if read == P.lineOf then ok, r = pcall(read, m and m.zone) else ok, r = pcall(read, sel, m and m.zone) end
      if ok and isTable(r) then s = r end
    end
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
  o.made = o.made + 1                                -- Skin.link's button
  call(s.allFs, "SetText", HubShelf.SHOW_ALL)
  call(s.allFs, "SetPoint", "RIGHT", f, "RIGHT", -12, 0)
  s.count = Sk.text(f, HubShelf.ROLE.cell, C.hubDim)
  call(s.count, "SetJustifyH", "RIGHT")
  call(s.count, "SetPoint", "RIGHT", s.allFs, "LEFT", -12, 0)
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
    dot = ink and s.disc or nil }
end

-- "show all": what the line names is cleared (the pick, the giver's filter); the hub's and the state's news repaint
function HubShelf.pressShowAll(frame)
  local o = objs[frame]
  if not o then return false end
  local did = false
  dropFind(o, "show all")
  local H = hub()
  if H and isFn(H.selected) and H.selected() ~= nil and isFn(H.select) then H.select(nil) did = true end
  local st = isTable(o.host) and o.host.state or nil
  if isTable(st) and st.filter and isFn(st.filterMarker) then st:filterMarker(nil) did = true end
  said(o, "show all")
  return did
end

---------------------------------------------------------------------------------------------------------------
-- (M1-090, M1-091, M1-092; 2026-12-15) The quest-status chips on the "You can take" tab: "Can take 41 · Not yet 12 ·
-- Never 30 · Done 8 of 95" (the model's `views`, HubShelfData's verdicts and counts). ONE control in a band of its own
-- over the table's head, as the Items tab has chips; no tab more on the strip. A press picks that list
-- (HubShelfData.setQuestView) and repaints. While "Never" shows and the other faction has quests here, the band's right
-- end has the fold: "Alliance quests 31: hide" / ": show" (HubShelfData.setTheirsFolded), one press.
-- Each chip is placed by its OWN text's measure (the client's GetStringWidth through Skin.textWidth), from the band's
-- left; the fold from the band's right. Too long for the band: the short words ("Take 41"); still too long: the fold's
-- words drop their count's lead ("Alliance 31: hide").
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
  call(c.fs, "SetPoint", "LEFT", b, "LEFT", HubShelf.CHIP.padX, 0)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      if button ~= nil and button ~= "LeftButton" then return end
      dropFind(o, "a chip")
      local ok, err = pcall(c.press)
      if not ok then caught("a quest chip under the map", err) end
    end)
    b:SetScript("OnEnter", function() Sk.ink(c.fs, C.hubGold) end)
    b:SetScript("OnLeave", function() Sk.ink(c.fs, c.on and C.hubGold or C.hubDim) end)
  end
  list[i] = c
  return c
end

local function chipText(v, short)
  local D = data() or {}
  local label = tostring((short and v.short) or v.label or v.key)
  -- (M1-088) the list shown narrowed by the tab's search: "Never 3/43"
  if isTable(v.found) then return label .. " " .. tostring(v.found.n) .. "/" .. tostring(v.found.of) end
  if type(v.n) ~= "number" then return label end
  if v.of then return label .. " " .. (D.DONE_OF or "%d of %d"):format(v.n, v.of) end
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
  end
  local band = o.chipBand
  call(band, "ClearAllPoints")
  call(band, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -y)
  call(band, "SetSize", o.w, HubShelf.CHIPS_H)
  call(band, "Show")
  local views = isTable(m.views) and m.views or {}
  local fold = isTable(m.fold) and m.view == "never" and m.fold or nil
  local D = data() or {}
  -- the fold's text and measure first (it keeps the band's right end)
  local fc, fw, ftext = nil, 0, nil
  local function foldText(lead)
    local w = fold.folded and HubShelf.FOLD_WORDS.show or HubShelf.FOLD_WORDS.hide
    local label = lead and tostring(fold.label) or tostring(fold.label):match("^(%S+)") or tostring(fold.label)
    return w:format(label, tonumber(fold.n) or 0)
  end
  local function measure(c, text)
    call(c.fs, "SetText", text)
    return floor(Sk.textWidth(c.fs, "small") + 0.5) + 2 * Z.padX
  end
  if fold then
    fc = chipWidget(o, o.foldChip, 1)
    ftext = foldText(true)
    fw = measure(fc, ftext)
    fc.press = function()
      if isFn(D.setTheirsFolded) then D.setTheirsFolded(not fold.folded) end
      said(o, "fold " .. tostring(fold.label))
      dirty(o)
    end
  elseif o.foldChip[1] then
    call(o.foldChip[1].b, "Hide")
  end
  -- (M1-088) the tab's search box keeps the band's right end (o.findW); the fold goes left of it
  local reserve = o.findW or 0
  -- (review H2) "Back to Undercity" after a book's "show": left of the box (and of the fold), one press
  local bc, bw, btext = nil, 0, nil
  if o.pin then
    bc = chipWidget(o, o.backChip, 1)
    btext = HubShelf.BACK_WORDS:format(HubShelf.zoneName(o.pin.zone))
    bw = measure(bc, btext)
    bc.press = function() HubShelf.back(o.frame) end
  elseif o.backChip[1] then
    call(o.backChip[1].b, "Hide")
  end
  if bc then reserve = reserve + bw + Z.gap * 2 end
  local right = o.w - Z.startX - reserve - (fold and (fw + Z.gap * 2) or 0)
  local function sum(short)
    local s = Z.startX
    for i, v in ipairs(views) do s = s + measure(chipWidget(o, o.chips, i), chipText(v, short)) + (i > 1 and Z.gap or 0) end
    return s
  end
  local short = sum(false) > right
  if short and fold and sum(true) > right then
    ftext = foldText(false)
    fw = measure(fc, ftext)
    right = o.w - Z.startX - reserve - fw - Z.gap * 2
  end
  o.view.chips = {}
  local x = Z.startX
  local top = -floor((HubShelf.CHIPS_H - Z.h) / 2)
  for i, v in ipairs(views) do
    local c = chipWidget(o, o.chips, i)
    local text = chipText(v, short)
    local w = measure(c, text)
    c.key, c.on = v.key, v.on == true
    c.press = function()
      if isFn(D.setQuestView) then D.setQuestView(c.key) end
      said(o, "chip " .. tostring(c.key))
      dirty(o)
    end
    call(c.b, "ClearAllPoints")
    call(c.b, "SetPoint", "TOPLEFT", band, "TOPLEFT", x, top)
    call(c.b, "SetSize", w, Z.h)
    Sk.ink(c.fs, c.on and C.hubGold or C.hubDim)
    call(c.bg, c.on and "Show" or "Hide")
    call(c.line, c.on and "Show" or "Hide")
    call(c.b, "Show")
    o.view.chips[i] = { key = v.key, text = text, on = c.on, x = x, w = w, b = c.b, fs = c.fs }
    x = x + w + Z.gap
  end
  for i = #views + 1, #o.chips do call(o.chips[i].b, "Hide") end
  o.view.theirs = nil
  if fold then
    local fx = o.w - Z.startX - reserve - fw         -- (reserve: the box, and the back chip when shown)
    call(fc.b, "ClearAllPoints")
    call(fc.b, "SetPoint", "TOPLEFT", band, "TOPLEFT", fx, top)
    call(fc.b, "SetSize", fw, Z.h)
    fc.on = false
    Sk.ink(fc.fs, C.hubDim)
    call(fc.bg, "Hide")
    call(fc.line, "Hide")
    call(fc.b, "Show")
    o.view.theirs = { text = ftext, x = fx, w = fw, folded = fold.folded == true, n = fold.n, b = fc.b, fs = fc.fs }
  end
  o.view.back = nil
  if bc then
    local bx = o.w - Z.startX - (o.findW or 0) - bw
    call(bc.b, "ClearAllPoints")
    call(bc.b, "SetPoint", "TOPLEFT", band, "TOPLEFT", bx, top)
    call(bc.b, "SetSize", bw, Z.h)
    bc.on = false
    Sk.ink(bc.fs, C.hubGold)
    call(bc.bg, "Show")
    call(bc.line, "Hide")
    call(bc.b, "Show")
    o.view.back = { text = btext, x = bx, w = bw, zone = o.pin.zone, b = bc.b }
  end
  o.view.chipsH, o.view.chipsShort, o.view.chipsEnd = HubShelf.CHIPS_H, short or nil, x - Z.gap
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
  dropFind(o, "back")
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
  if r.wide == "head" then
    if g.style == "books" then
      add(HubShelf.GROUP_WORDS.done:format(g.done or 0, g.total or 0) .. " (the game's record of your quests)", C.hubText)
      if isTable(g.next) then add("Next reward: " .. tostring(g.next.name) .. ", at " .. g.next.need .. " books") end
      add(g.fromMe and "Nearest from where you stand." or "Nearest from the librarian: where you stand is not known.")
    else
      add(tostring(g.n) .. " quests: " .. headSummary(g), C.hubText)
    end
    add(g.open and "Press: fold them into one row." or "Press: list them all here.")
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

function HubShelf.paintGroupRow(o, f, r, w, h, rec)
  rec.used = {}
  local Sk, C, Z, W = K(), K().C, HubShelf.GROUP, HubShelf.GROUP_WORDS
  local cell, name = HubShelf.ROLE.cell, HubShelf.ROLE.name
  local g = r.group or {}
  local view = { kind = r.wide }
  if r.wide == "head" then
    local tint = gtex(rec, f, "tint", C.hubPanel2, "BACKGROUND")
    call(tint, "SetAllPoints", f)
    arrow(rec, f, Z.pad, h, g.open)
    local title = gfs(rec, f, "title", name)
    call(title, "SetPoint", "LEFT", f, "LEFT", Z.pad + Z.arrow + 8, 0)
    Sk.ink(title, C.hubGold)
    -- the right end first: "35 more" (books, folded) or "fold" (opened); a group of design A says nothing there
    local rightText = g.open and W.fold or ((g.style == "books" and (g.more or 0) > 0) and W.more:format(g.more) or nil)
    local right = nil
    if rightText then
      right = gfs(rec, f, "right", cell)
      call(right, "SetPoint", "RIGHT", f, "RIGHT", -Z.pad, 0)
      call(right, "SetJustifyH", "RIGHT")
      call(right, "SetText", rightText)
      Sk.ink(right, C.hubGold)
    end

    if g.style == "books" then
      call(title, "SetText", tostring(g.title))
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
      call(title, "SetText", tostring(g.title) .. " (" .. tostring(g.n) .. ")")
      local sm = gfs(rec, f, "summary", cell)
      pin(rec, "summary", sm, "LEFT", title, "RIGHT", Z.gap + 4, 0)
      if right then call(sm, "SetPoint", "RIGHT", right, "LEFT", -Z.gap, 0)
      else call(sm, "SetPoint", "RIGHT", f, "RIGHT", -Z.pad, 0) end
      call(sm, "SetText", headSummary(g))
      Sk.ink(sm, C.hubDim)
      view.summary = headSummary(g)
      local sp = rec.pins and rec.pins["summary.LEFT"]
      view.summaryAt = sp and sp.rel == title and sp.relPoint == "RIGHT" or nil
    end
    view.title, view.right = tostring(g.title), rightText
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
    local lvColour = type(r.colour) == "string" and Sk.colour(r.colour) or C.hubText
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
      col(rec, f, "gives", cell, gives, t.gives.x, t.gives.w, "RIGHT", C.hubXp)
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
