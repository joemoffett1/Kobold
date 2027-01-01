-- Kobold's Candle: the quest sheet painter (notes/window.md section 11). The quest box's blocks (Box.boxBlocks'
-- contract) drawn on a content frame of the host's: pooled font strings, textures, marks, ticks, click areas, links
-- and item buttons, the objective lines, the coin text. Moved out of Window.lua on 2026-11-19 (W1) so the panel
-- (Panel.lua) can draw a quest in any host; the drawing is unchanged.
--
--   QuestSheet.create(content, host) -> sheet       host = { view = table, sel = fn() -> quest id,
--                                                     open = fn(id), toggleChain = fn(), changed = fn(),
--                                                     palette = nil | a table read in place of Skin.C (the one
--                                                     window's dark page, S15; nil: Skin.C, as before) }
--   sheet:paint(blocks, W, env) -> height            lays the blocks out in a column W wide from the content's top
--   QuestSheet.markWords(mark)                       "Can take", "Not yet: Needs level 22" ...
--   QuestSheet.objectives(q, env)                    View.objectives through pcall (empty list when it fails)
--   QuestSheet.quest(id, env), QuestSheet.paraHeight(fs, role, width, text), QuestSheet.coinText(copper, plain)
--
-- What it draws is written into host.view: steps (each chain step's mark), boxMark (the quest's mark and words),
-- objectives (one entry per objective line), qitems (each quest of a list drawn, CHAIN2), qfolds, lists ({ quest,
-- open = { [list key] = true } }: the lists the player unfolded, kept for the open quest only), lit (the quest of
-- the item under the mouse, or false). The sheet itself never acts on a quest.
--
-- A list of quests (Box.questItems: "qitem" and "qfold" blocks, CHAIN2, notes/window.md 13) is drawn one item per
-- quest: its mark, its name (wrapping inside the item), and under the name, small and dim, where it is from. The
-- whole item is one button of ours with its own highlight texture, lit on enter and put out on leave (no paint);
-- a click opens the quest (host.open, as a chain step's click), its tooltip is the list row's (Panel.questTip when
-- it exists). Items Box marks hidden show only while host.view.lists says the list is unfolded; "Show all N" /
-- "Show fewer" flips that and asks the host to paint again (host.changed, else the sheet paints its last blocks).
--
--   QuestSheet.actions(parent, host) -> bar          the row of buttons at the foot of a held quest's page
--                                                    (notes/own-window-plan.md 4.1): Abandon, Share, Track / Stop
--                                                    tracking. bar.frame (ours, under parent), bar:paint(questId, env,
--                                                    width) -> height (0 and hidden for a quest not held),
--                                                    bar.view (what it shows, for tests and pictures). Each button
--                                                    calls NS.Game from its click handler only; host.changed() after.
--
-- SHEET (wave C, 2026-11-21; notes/actions.md section 7):
--   The "controls" block under the title (Box.pageControls): Set as goal / Remove goal, Hide this quest / Show this
--   quest again, Mark done / Not done, as the kit's chips, well away from the Abandon / Share / Track row at the foot.
--   They change only Candle's own saved data (NS.Goals.add / remove, NS.Model.setMark), never the game:
--     QuestSheet.applyControl(key, questId, env) -> ok, why      what a chip's click does ("goal" | "hide" | "done")
--   Every change reaches the pages through the change signals (Goals.onChange, Model.onMarkChange), heard here once:
--   each quest page's foot bar asks its host to repaint the box, the list and the maps (QuestSheet.refreshAll()).
--   QuestSheet.changed()                             a block's height changed by itself: every page re-lays, asking
--                                                    every block's height again (one repaint a frame)
--   "Pin on map" / "Remove pin" under a place is a chip too (review U16).
--   QuestSheet.block(name, { order, title, paint(parent, id, env, w) -> height }) -> ok, why
--                                                    a block of the quest page drawn by another file (wave C plan
--                                                    3.1): placed by `order` among the page's own blocks
--                                                    (QuestSheet.ORDER), under a head of its own that folds it (a
--                                                    click on the head; QuestSheet.folded[name], this session),
--                                                    asked for its height on every paint; a paint that raises is left
--                                                    out and its error kept through NS.caught. block(name, nil)
--                                                    takes it away. host.view.blocks says what was drawn.
--   QuestSheet.blockList()                           the registered blocks, in page order
--
-- The giver's picture (ticket P2-037, notes/faces.md; seen in game 2026-11-26 through the probe):
--   one PlayerModel frame of ours per page, a child of the page's content, QuestSheet.PIC.w x PIC.h at the right
--   edge under the title, for the first giver the page names when that giver is a person. The calls and their order
--   are the probe's: ClearAllPoints, SetPoint, ClearModel, Show, SetCreature(npc id), and PIC.wait seconds later
--   GetModelFileID(): a number means the game drew that person, and only then is the box (a tint and an edge) shown;
--   nothing back means the frame is hidden and the page is as it was. No text is ever moved for it: it is asked for
--   only when the game's own measure of the head's lines leaves that corner free. Nothing runs between: one timer
--   per ask, dead as soon as the giver changes, the page hides or scrolls past it.
--   QuestSheet.pictureOn() / QuestSheet.setPicture(on)   the switch (settings.giverPicture, on when not saved)
--   sheet:scrolled(offset)                               the host says how far the page is scrolled
--   host.view.picture = { state = "none" | "asked" | "shown" | "absent", npc, why, box, file, x, y, w, h }

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Sheet = NS.QuestSheet or {}
NS.QuestSheet = Sheet

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, ceil, max = math.floor, math.ceil, math.max

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end

Sheet.MARK_WORD = { take = "Can take", turnin = "Ready to turn in", progress = "In your log", lock = "Not yet",
  done = "Done", never = "Not for you" }
-- One line per objective (the owner: "Can the Objectives be pushed to the left too"): the count column is as wide as
-- the widest count the GAME measures (GetStringWidth after SetText), OBJ_COUNT_W when it gives none.
Sheet.OBJ_COUNT_W, Sheet.OBJ_GAP, Sheet.OBJ_TICK = 58, 8, 13

function Sheet.markWords(m)
  if not isTable(m) then return "" end
  if m.mark == "lock" then return "Not yet" .. (m.why and (": " .. m.why) or "") end
  return Sheet.MARK_WORD[m.mark] or tostring(m.mark)
end

function Sheet.quest(id, env)
  local d = NS.DB
  if not (isTable(d) and isFn(d.quest)) then return nil end
  local ok, q = pcall(d.quest, id, env and env.side)
  return ok and q or nil
end

-- A quest's mark for the box: View.mark when the data has the quest, else the block's own state (Box.lua's icon:
-- "turnin", "log", "take", "done"): a log quest Candle's data lacks is "In your log" or "Ready to turn in", never
-- "can take" (review WN6).
Sheet.ICON_MARK = { turnin = "turnin", log = "progress", take = "take", done = "done" }
function Sheet.markOf(q, env, icon)
  if q then
    local V = NS.View
    local okM, m = false, nil
    if isTable(V) and isFn(V.mark) then okM, m = pcall(V.mark, q, env) end
    if okM and isTable(m) then return m end
  end
  local mk = Sheet.ICON_MARK[icon]
  if mk then return { mark = mk, colour = mk == "done" and "done" or "yellow" } end
  return { mark = "take", colour = "yellow" }
end

function Sheet.objectives(q, env)
  local V = NS.View
  if not (isTable(V) and isFn(V.objectives)) then return {} end
  local ok, o = pcall(V.objectives, q, env)
  return ok and isTable(o) and o or {}
end

-- A wrapped paragraph's height: the game's own reading when it gives one, else lines x line height (fallback for
-- stacking only; nothing is ever placed beside a text by it).
function Sheet.paraHeight(fs, role, width, text)
  call(fs, "SetWidth", width)
  call(fs, "SetWordWrap", true)
  call(fs, "SetText", text)
  local ok, h = call(fs, "GetStringHeight")
  if ok and type(h) == "number" and h > 0 then return ceil(h) end
  local f = Skin().FACES[role] or Skin().FACES.body
  local per = max(1, floor(width / (f[2] * 0.52)))
  local n = 0
  for part in (tostring(text) .. "\n"):gmatch("(.-)\n") do n = n + max(1, ceil(#part / per)) end
  return ceil(n * f[2] * 1.25)
end
local paraHeight = Sheet.paraHeight

function Sheet.coinText(copper, plain)
  return copper and Skin().coins(copper) or plain
end

local function tip(owner, lines) pcall(Skin().tipShow, owner, lines) end
local function untip() pcall(Skin().tipHide) end
local function say(text)
  if type(text) == "string" and text ~= "" and isFn(NS.print) then pcall(NS.print, text) end
end

-- One pooled coin on either kind of objective row. Only a hover asks for auction prices.
-- A press uses the seller just shown, even if the player moved while reading the tooltip.
Sheet.COIN, Sheet.COIN_GAP = 14, 4
local function vendorTip(v, item)
  local rows = { { text = "Sold by " .. v.name, colour = Skin().C.hubGold } }
  local function line(s) rows[#rows + 1] = { text = s } end
  if v.side == "A" then line("Alliance vendor") elseif v.side == "H" then line("Horde vendor") end
  if v.at then
    line(string.format("%s  %.1f, %.1f", v.zone or v.at.zone, v.at.x, v.at.y))
  elseif v.zone then line(v.zone .. " (exact location unknown)")
  else line("Location unknown") end
  if v.price then
    line("Vendor  " .. NS.Model.money(v.price) .. (v.count > 1 and (" for " .. v.count) or " each"))
  end
  if v.sale and (v.sale.limited or (tonumber(v.sale.stock) or 0) > 0) then line("Limited stock") end
  if isTable(NS.Game) and isFn(NS.Game.auctionPrice) then
    local ok, p = pcall(NS.Game.auctionPrice, item)
    if ok and p then line("Auction  " .. NS.Model.money(p) .. " each") end
  end
  if v.at then line("Click to show this vendor on the map.")
  elseif v.area then line("Click to open the zone map.") end
  return rows
end

-- No vendor sells it: players do. The price only when a scan has one.
local function auctionTip(item)
  local rows = { { text = "Buy from other players", colour = Skin().C.hubGold }, { text = "Sold on the auction house" } }
  if isTable(NS.Game) and isFn(NS.Game.auctionPrice) then
    local ok, p = pcall(NS.Game.auctionPrice, item)
    if ok and p then rows[#rows + 1] = { text = "Auction  " .. NS.Model.money(p) .. " each" } end
  end
  return rows
end

function Sheet.buyButton(parent, b, item, env, x, y)
  if not b then
    if not isFn(CreateFrame) then return nil end
    local ok, button = pcall(CreateFrame, "Button", nil, parent)
    if not (ok and button) then return nil end
    b = button
    local s = {}
    Skin().state[b] = s
    call(b, "SetSize", Sheet.COIN, Sheet.COIN)
    local _, icon = call(b, "CreateTexture", nil, "ARTWORK")
    call(icon, "SetAllPoints", b)
    call(icon, "SetTexture", "Interface\\MoneyFrame\\UI-GoldIcon")
    call(b, "SetScript", "OnEnter", function(me)
      s.vendor = NS.Where.vendor(s.item, s.env)
      if s.vendor then tip(me, vendorTip(s.vendor, s.item)) s.tip = true
      elseif isFn(NS.Where.auctionItem) and NS.Where.auctionItem(s.item) then
        tip(me, auctionTip(s.item)) s.tip = true
      end
    end)
    local function leave()
      if s.tip then untip() end
      s.vendor, s.tip = nil, nil
    end
    call(b, "SetScript", "OnLeave", leave)
    call(b, "SetScript", "OnHide", leave)
    call(b, "SetScript", "OnClick", function()
      local v = s.vendor or NS.Where.vendor(s.item, s.env)
      local target = v and (v.at or v.area)
      if target and isTable(NS.WikiMap) and isFn(NS.WikiMap.show) then
        leave()
        local ok, err = pcall(NS.WikiMap.show, target)
        if not ok and isFn(NS.caught) then NS.caught("Show vendor", err) end
      end
    end)
  end
  local s = Skin().state[b]
  if s.tip and s.item ~= item then untip() s.vendor, s.tip = nil, nil end
  s.item, s.env = item, env
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x, -y)
  call(b, "Show")
  return b
end

-- The game's own tooltip of an item, with Candle's lines under it (where it is got). -> true when the game drew it;
-- false: the caller shows Candle's own lines instead. Not confirmed on Forever that lines may be added after
-- SetItemByID.
function Sheet.itemTip(owner, itemId, rows, variant)
  local T = rawget(_G, "GameTooltip")
  if not (type(itemId) == "number" and isTable(T) and isFn(T.SetOwner)) then return false end
  local show = T.SetItemByID
  if variant then show = T.SetHyperlink end
  if not isFn(show) then return false end
  if not pcall(T.SetOwner, T, owner, "ANCHOR_RIGHT") then return false end
  local ok, drew = pcall(show, T, variant or itemId)
  if not ok or drew == false then call(T, "Hide") return false end
  Skin().parts.tooltip = "GameTooltip"
  if isFn(T.AddLine) then
    local any = false
    for i, r in ipairs(rows or {}) do
      if i > 1 and isTable(r) and type(r.text) == "string" then          -- row 1 is the item's name: the game has it
        if not any then pcall(T.AddLine, T, " ") any = true end
        local c = isTable(r.colour) and r.colour or { 1, 0.82, 0 }
        pcall(T.AddLine, T, r.text, c[1], c[2], c[3], true)
      end
    end
  end
  call(T, "Show")
  Sheet.tipItem = itemId
  return true
end

-- A button dedicated to one item (a reward or a mouse area over existing text/art).
-- Keep the current ID on our own record, including when a stationary pointer sees a repaint.
function Sheet.itemTarget(parent, p, region, id, name, questReward, variant)
  if not p and not id then return end
  p = p or {}
  if not p.b then
    if not isFn(CreateFrame) then return end
    local ok, b = pcall(CreateFrame, "Button", nil, parent)
    if not (ok and isTable(b)) then return end
    p.b = b
  end
  if not p.enter then
    p.enter = function()
      if not p.id then return end
      p.over = true
      if not Sheet.itemTip(p.b, p.id, nil, p.variant) then tip(p.b, { p.label or ("Item " .. p.id) }) end
    end
    local function leave()
      if p.over then untip() end
      p.over = nil
    end
    call(p.b, "SetScript", "OnEnter", p.enter)
    call(p.b, "SetScript", "OnLeave", leave)
    call(p.b, "SetScript", "OnHide", leave)
    call(p.b, "SetScript", "OnClick", function(_, button) Skin().itemPress(button, p.id, p.questReward, p.variant) end)
  end
  local changed = p.id ~= id or p.variant ~= variant
  p.id, p.label, p.questReward, p.variant = id, name, questReward, variant
  if region then
    call(p.b, "ClearAllPoints")
    call(p.b, "SetAllPoints", region)
  end
  if changed and p.over then
    untip()
    if id then p.enter() else p.over = nil end
  end
  call(p.b, id and "Show" or "Hide")
  return p
end

---------------------------------------------------------------------------------------------------------------
-- Blocks of the quest page drawn by other files (wave C plan 3.1: QuestSheet.block)
---------------------------------------------------------------------------------------------------------------
-- The page's own blocks in order (a block of another file with order o is drawn after every section whose order is
-- o or less, before the next). Box.boxBlocks gives the blocks; their order is read from their kind and their head.
Sheet.ORDER = { title = 10, controls = 12, state = 15, Objective = 20, Description = 25, ["Starts at"] = 30,
  ["Turn in"] = 40, ["Quest chain"] = 50, Rewards = 60, ["Before this"] = 110, Opens = 120, Requirements = 130,
  ["Keep in mind"] = 140, ["XP by your level"] = 150, ["Where to find"] = 160, Labels = 170, default = 55 }
Sheet.registry = Sheet.registry or {}      -- name -> { name, order, title, paint }
Sheet.folded = Sheet.folded or {}          -- name -> true: folded by the player (this session, every quest)
Sheet.blockErr = Sheet.blockErr or {}      -- name -> the last error its paint raised (kept once a text)
Sheet.EXT_HEAD = 30                         -- a block's head: as the page's own heads (8 above, 22 the line)

function Sheet.block(name, spec)
  if type(name) ~= "string" or name == "" then return false, "a block needs a name" end
  if spec == nil then Sheet.registry[name] = nil return true end
  if not (isTable(spec) and isFn(spec.paint)) then return false, "a block needs paint(parent, id, env, w) -> height" end
  Sheet.registry[name] = { name = name, order = tonumber(spec.order) or Sheet.ORDER.default,
    title = (type(spec.title) == "string" and spec.title ~= "") and spec.title or name, paint = spec.paint }
  Sheet.blockErr[name] = nil
  return true
end

function Sheet.blockList()
  local out = {}
  for _, b in pairs(Sheet.registry) do out[#out + 1] = b end
  table.sort(out, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.name < b.name
  end)
  return out
end

-- The order of one of the page's own blocks: from its kind (title, controls, the state line) or its head's text;
-- every other block belongs to the section above it (cur).
local function ownOrder(b, cur)
  local O = Sheet.ORDER
  if b.kind == "title" then return O.title end
  if b.kind == "controls" then return O.controls end
  if b.kind == "sub" then return O.state end
  if b.kind == "head" and O[b.text] then return O[b.text] end
  return cur
end
Sheet.ownOrder = ownOrder

---------------------------------------------------------------------------------------------------------------
-- The change signals: a goal or a mark changed (here or by /candle goal ...): every quest page's host repaints
---------------------------------------------------------------------------------------------------------------
Sheet.sheets = Sheet.sheets or setmetatable({}, { __mode = "k" })   -- every painter made (Sheet.create)
Sheet.bars = Sheet.bars or setmetatable({}, { __mode = "k" })       -- every foot bar made (Sheet.actions)
Sheet.repaints = Sheet.repaints or 0
local hearing = { goals = false, marks = false }
Sheet.hearing = hearing

-- A goal or a mark changed: at once (the click that made it reads Sheet.repaints). -> how many hosts were asked.
-- A foot bar's host repaints the box, the list and the maps (Panel.lua); the painter's own host only the box, so
-- painters are asked only when no bar is there.
function Sheet.refreshAll()
  local n = 0
  for bar in pairs(Sheet.bars) do
    local h = isTable(bar.host) and bar.host.changed
    if isFn(h) then pcall(h) n = n + 1 end
  end
  if n == 0 then
    for sh in pairs(Sheet.sheets) do
      local h = isTable(sh.host) and sh.host.changed
      if isFn(h) then pcall(h) n = n + 1 end
    end
  end
  if n > 0 then Sheet.repaints = Sheet.repaints + 1 end
  return n
end

-- QuestSheet.changed(): a block's height changed by itself (GRAPH's "Show the whole chain"): every painter's host
-- re-lays its page (box scope: every block's height asked again), ONE repaint a frame however many calls came.
-- Coalesced by a frame of ours whose OnUpdate runs once and clears itself; without frames, at once. -> true
-- A block that calls QuestSheet.changed() from inside its own paint (review L7) would re-arm the repaint every frame:
-- such a call is counted (relay.fromPaint); it may cause ONE more repaint (Sheet.PAINT_RELAYS), then the next one
-- from inside the repaint it caused is refused (false) and kept once through NS.caught. A page paint that the relay
-- did not cause (the player opened a quest, a game event) starts the count again.
Sheet.PAINT_RELAYS = 1
local relay = { pending = false, frame = nil, done = 0, inPaint = 0, relaying = false, loop = 0, fromPaint = 0,
  refused = 0, painting = nil }
Sheet.relay = relay
local function relayNow()
  relay.pending = false
  relay.done = relay.done + 1
  relay.relaying = true
  for sh in pairs(Sheet.sheets) do
    local h = isTable(sh.host) and sh.host.changed
    if isFn(h) then pcall(h)
    elseif sh.last then local l = sh.last pcall(sh.paint, sh, l.blocks, l.W, l.env) end
  end
  relay.relaying = false
end
function Sheet.changed()
  if relay.inPaint > 0 then
    relay.fromPaint = relay.fromPaint + 1
    if relay.relaying and relay.loop >= Sheet.PAINT_RELAYS then
      relay.refused = relay.refused + 1
      if relay.refused == 1 and isFn(NS.caught) then
        NS.caught("the quest page block " .. tostring(relay.painting), "QuestSheet.changed() called from inside its own paint "
          .. "again after the repaint it asked for: refused (it would repaint every frame)")
      end
      return false
    end
    if not relay.pending then relay.loop = relay.loop + 1 end
  else
    relay.loop, relay.refused = 0, 0                     -- asked from outside a paint: a fresh count
  end
  if relay.pending then return true end
  relay.pending = true
  if not relay.frame and type(CreateFrame) == "function" then
    local ok, f = pcall(CreateFrame, "Frame", nil, rawget(_G, "UIParent"))
    if ok and isTable(f) and isFn(f.SetScript) then relay.frame = f end
  end
  local f = relay.frame
  if f and pcall(f.SetScript, f, "OnUpdate", function(me)
      pcall(me.SetScript, me, "OnUpdate", nil)
      local ok, err = pcall(relayNow)
      if not ok and isFn(NS.caught) then NS.caught("re-laying the quest page", err) end
    end) then
    call(f, "Show")
    return true
  end
  relayNow()
  return true
end

-- Listen once to each signal that exists (asked again by every new painter or bar until both are heard).
function Sheet.hear()
  local G, M = NS.Goals, NS.Model
  if not hearing.goals and isTable(G) and isFn(G.onChange) then
    hearing.goals = pcall(G.onChange, function() Sheet.refreshAll() end) == true
  end
  if not hearing.marks and isTable(M) and isFn(M.onMarkChange) then
    hearing.marks = pcall(M.onMarkChange, function() Sheet.refreshAll() end) == true
  end
end

local P = {}
P.__index = P

function Sheet.create(content, host)
  local o = setmetatable({ content = content, host = isTable(host) and host or {},
    fs = {}, tex = {}, hit = {}, mark = {}, item = {}, link = {}, tick = {}, buy = {}, qi = {}, chip = {}, ext = {}, n = {},
    itemTpl = nil, pic = { run = 0, state = "none" } }, P)
  o.C = isTable(o.host.palette) and o.host.palette or nil   -- the colours this page reads (nil: Skin.C)
  Sheet.sheets[o] = true
  Sheet.hear()
  -- the page hidden (the window closed, Back to the list, the interface hidden): the giver's picture goes and its
  -- pending check dies; the next paint asks again. content is the host's frame, one of ours.
  if isTable(content) and isFn(content.HookScript) then
    pcall(content.HookScript, content, "OnHide", function() o:pictureOff("the page is hidden") end)
  end
  return o
end

function P:view() return isTable(self.host.view) and self.host.view or {} end
function P:sel() return isFn(self.host.sel) and self.host.sel() or nil end
function P:open(id) if isFn(self.host.open) then self.host.open(id) end end

function P:fsOf(role, colour)
  self.n.fs = self.n.fs + 1
  local fs = self.fs[self.n.fs]
  if not fs then
    fs = self.content:CreateFontString(nil, "OVERLAY")
    self.fs[self.n.fs] = fs
  end
  Skin().font(fs, role)
  call(fs, "ClearAllPoints")
  call(fs, "SetJustifyH", "LEFT")
  call(fs, "SetJustifyV", "TOP")
  call(fs, "SetWordWrap", false)
  call(fs, "SetWidth", 0)
  local c = colour or (self.C or Skin().C).ink
  call(fs, "SetTextColor", c[1], c[2], c[3], 1)
  call(fs, "Show")
  return fs
end

-- A pooled texture keeps nothing of its last use: its picture is cleared (review R24: with SetAtlas missing, a reused
-- texture kept the XP icon or a rule).
function P:texOf(layer)
  self.n.tex = self.n.tex + 1
  local t = self.tex[self.n.tex]
  if not t then t = self.content:CreateTexture(nil, layer or "ARTWORK") self.tex[self.n.tex] = t end
  call(t, "ClearAllPoints")
  call(t, "SetTexture", nil)
  call(t, "SetTexCoord", 0, 1, 0, 1)
  call(t, "SetVertexColor", 1, 1, 1, 1)
  call(t, "Show")
  return t
end

function P:markOf()
  self.n.mark = self.n.mark + 1
  local m = self.mark[self.n.mark]
  if not m then m = Skin().mark(self.content) self.mark[self.n.mark] = m end
  call(m.frame, "ClearAllPoints")
  call(m.frame, "Show")
  m:SetCount(nil)
  return m
end

-- an invisible click area over a line (the line's own text is the label)
function P:hitOf(x, y, wd, h, onClick, tipLines, tipItem)
  self.n.hit = self.n.hit + 1
  local b = self.hit[self.n.hit]
  if not b then
    b = CreateFrame("Button", nil, self.content)
    self.hit[self.n.hit] = b
    Skin().state[b] = {}
    -- (M1-096) the right button too: on a line of an item (a reward, an item to collect) it opens the wiki menu (its
    -- page, its name to copy); on any other line it does nothing. The left button is unchanged.
    if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
    if isFn(b.SetScript) then
      b:SetScript("OnClick", function(me, button)
        local s = Skin().state[me]
        if s and Skin().itemPress(button, s.item) then return end
        if button == "RightButton" then
          local WM = NS.WikiMenu
          if s and s.item and isTable(WM) and isFn(WM.open) and isFn(WM.subject) then
            local ok, err = pcall(WM.open, WM.subject("item", s.item), me)
            if not ok and isFn(NS.caught) then NS.caught("a quest page line's menu", err) end
          end
          return
        end
        if not (s and s.fn) then return end
        local ok, err = pcall(s.fn)                 -- a failing click is kept and said, never lost (NS.caught)
        if not ok and isFn(NS.caught) then NS.caught("a quest page line's click", err) end
      end)
      b:SetScript("OnEnter", function(me)
        local s = Skin().state[me]
        if not s then return end
        s.over = true
        if s.item and Sheet.itemTip(me, s.item, s.tip) then return end
        if s.tip then tip(me, s.tip) end
      end)
      b:SetScript("OnHide", function()
        local s = Skin().state[b]
        if s.over then s.over = nil untip() end
      end)
      b:SetScript("OnLeave", function()
        Skin().state[b].over = nil
        untip()
        if Sheet.tipItem then Sheet.tipItem = false call(rawget(_G, "GameTooltip"), "Hide") end
      end)
    end
  end
  local s = Skin().state[b]
  if s.over and s.item ~= tipItem then
    untip()
    if not (tipItem and Sheet.itemTip(b, tipItem, tipLines)) and tipLines then tip(b, tipLines) end
  end
  s.fn, s.tip, s.item = onClick, tipLines, tipItem
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(b, "SetSize", wd, h)
  call(b, "Show")
  return b
end

function P:linkOf(text, x, y, onClick)
  self.n.link = self.n.link + 1
  local p = self.link[self.n.link]
  if not p then
    p = {}
    p.b, p.fs = Skin().link(self.content, "sheetSmall", (self.C or Skin().C).link, function() if p.fn then p.fn() end end)
    p.u = self.content:CreateTexture(nil, "ARTWORK")
    Skin().fill(p.u, (self.C or Skin().C).link, 0.7)
    call(p.u, "SetPoint", "TOPLEFT", p.fs, "BOTTOMLEFT", 0, -1)
    call(p.u, "SetPoint", "TOPRIGHT", p.fs, "BOTTOMRIGHT", 0, -1)
    call(p.u, "SetHeight", 1)
    self.link[self.n.link] = p
  end
  p.fn = onClick
  call(p.fs, "ClearAllPoints")
  call(p.fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(p.fs, "SetText", text)
  call(p.b, "Show"); call(p.fs, "Show"); call(p.u, "Show")
  return p
end

-- A pooled chip of the kit (Skin.chip: its click is wrapped by NS.caught): its label, on state, tooltip and what a
-- click does are kept in our own table, so a reuse needs no new script. -> p = { b, fs, fn, tip, key }
function P:chipOf(text, on, onClick, tipLines)
  self.n.chip = self.n.chip + 1
  local p = self.chip[self.n.chip]
  local K = Skin()
  if not p then
    p = {}
    p.b = K.chip(self.content, "", function() if p.fn then p.fn() end end)
    local s = K.state[p.b]
    p.fs = isTable(s) and s.fs or nil
    if isFn(p.b.HookScript) then
      pcall(p.b.HookScript, p.b, "OnEnter", function(me) if p.tip then tip(me, p.tip) end end)
      pcall(p.b.HookScript, p.b, "OnLeave", function() untip() end)
    end
    self.chip[self.n.chip] = p
  end
  p.fn, p.tip = onClick, tipLines
  K.setLabel(p.b, text)
  K.setOn(p.b, on == true)
  call(p.b, "Show")
  call(p.fs, "Show")
  return p
end

-- A chip's size from the game's own reading of its label (the kit pads a chip's label by 9 and 4); nil, h when the
-- game gives no width (the caller then keeps chips on one row: nothing is placed by an estimated width).
Sheet.CHIP_PAD_X, Sheet.CHIP_PAD_Y, Sheet.CHIP_GAP = 9, 4, 6
local function chipSize(p)
  local okW, w = call(p.fs, "GetStringWidth")
  local okH, h = call(p.fs, "GetStringHeight")
  if not (okH and type(h) == "number" and h > 0) then h = ceil((Skin().FACES.chip or Skin().FACES.body)[2] * 1.25) end
  h = ceil(h) + 2 * Sheet.CHIP_PAD_Y
  if okW and type(w) == "number" and w > 0 then return ceil(w) + 2 * Sheet.CHIP_PAD_X, h end
  return nil, h
end

-- A row of chips from (x, y), each anchored to the one before it; a chip that would pass the column's width W (by
-- the game's own reading of the labels) starts a new row. items: { { text, on, fn, tip, key } } -> height, drawn
function P:chipRow(items, x, y, W)
  local K = Skin()
  local drawn, prev, rowX, rowY, rowH = {}, nil, x, y, 0
  local far, measured = x, true      -- how far right the widest row reaches (3rd result; nil: a chip not measured)
  for _, it in ipairs(items) do
    local p = self:chipOf(it.text, it.on, it.fn, it.tip)
    local cw, ch = chipSize(p)
    if not cw then measured = false end
    if prev and cw and rowX + Sheet.CHIP_GAP + cw > W then        -- a new row
      prev, rowX, rowY, rowH = nil, x, rowY + rowH + Sheet.CHIP_GAP, 0
    end
    if prev then
      K.place(p.b, "TOPLEFT", prev.b, "TOPRIGHT", Sheet.CHIP_GAP, 0)
      rowX = rowX + Sheet.CHIP_GAP + (cw or 0)
    else
      K.place(p.b, "TOPLEFT", self.content, "TOPLEFT", x, -rowY)
      rowX = x + (cw or 0)
    end
    if rowX > far then far = rowX end
    rowH = max(rowH, ch)
    prev = p
    drawn[#drawn + 1] = { key = it.key, text = it.text, on = it.on == true, button = p.b, row = (rowY - y) }
  end
  return (rowY - y) + rowH, drawn, measured and far or nil
end

function P:tickOf()
  self.n.tick = self.n.tick + 1
  local t = self.tick[self.n.tick]
  if not t then t = Skin().tick(self.content, 13) self.tick[self.n.tick] = t end
  call(t.frame, "ClearAllPoints")
  call(t.frame, "Show")
  return t
end

function P:itemOf(i)
  local p = self.item[i]
  if p then return p end
  local K, C = Skin(), (self.C or Skin().C)
  p = {}
  if self.itemTpl ~= false and Skin().template("LargeItemButtonTemplate", "Button") then
    local ok, f = pcall(CreateFrame, "Button", nil, self.content, "LargeItemButtonTemplate")
    if ok and isTable(f) and isTable(f.Icon) and isTable(f.Name) then
      self.itemTpl = true
      p.b, p.icon, p.name, p.count = f, f.Icon, f.Name, isTable(f.Count) and f.Count or nil
      K.font(p.name, "sheetSmall")
    else
      if ok and isTable(f) then call(f, "Hide") end
      self.itemTpl = false
    end
  else
    self.itemTpl = false
  end
  if not p.b then
    local b = CreateFrame("Button", nil, self.content)
    p.b = b
    call(K.rect(b, { 0.16, 0.12, 0.08 }, "BACKGROUND"), "SetAllPoints", b)
    K.edge(b, { 0.45, 0.36, 0.22 })
    p.icon = b:CreateTexture(nil, "ARTWORK")
    call(p.icon, "SetPoint", "TOPLEFT", b, "TOPLEFT", 3, -3)
    call(p.icon, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 3, 3)
    call(p.icon, "SetWidth", 34)
    p.name = K.text(b, "sheetSmall", C.text)
    call(p.name, "SetPoint", "LEFT", p.icon, "RIGHT", 6, 0)
    call(p.name, "SetPoint", "RIGHT", b, "RIGHT", -6, 0)
    call(p.name, "SetWordWrap", true)
    call(p.name, "SetMaxLines", 2)
  end
  self.item[i] = p
  return p
end

-- The tooltip of a quest in a list: the list row's own (Panel.questTip; its shift-click line is left out, a click here
-- only opens), then where it is from and what a click does. Built when the mouse arrives, never at paint.
Sheet.LIST_HL = 0.32          -- the highlight's strength (C.inkRule over the parchment)
function Sheet.questTipLines(b, env)
  local K, C = Skin(), Skin().C
  local q = Sheet.quest(b.quest, env)
  local m = Sheet.markOf(q, env, b.icon)
  local lines
  local Pn = NS.Panel
  if isTable(Pn) and isFn(Pn.questTip) then
    local ok, l = pcall(Pn.questTip, { id = b.quest, name = b.text, level = q and q.level or nil, mark = m, kinds = {} }, env)
    if ok and isTable(l) then
      lines = {}
      for _, x in ipairs(l) do
        if not (isTable(x) and type(x.text) == "string" and x.text:find("^Shift%-click")) then lines[#lines + 1] = x end
      end
    end
  end
  if not lines then
    local col = C.gold
    local okC, c = pcall(K.colour, m.colour or "yellow")
    if okC and isTable(c) then col = c end
    lines = { { text = tostring(b.text), colour = col }, { text = Sheet.markWords(m), colour = { 1, 1, 1 } } }
  end
  if type(b.from) == "string" and b.from ~= "" then lines[#lines + 1] = { text = "From: " .. b.from, colour = C.dim } end
  lines[#lines + 1] = { text = b.here and "This quest" or "Click to open this quest", colour = C.dim }
  return lines
end

-- One pooled item of a list: a button of ours over the whole item, with its own highlight texture (hidden until the
-- mouse is on it). Its scripts read the item's state from our own table, so a reuse needs no new script.
function P:qiOf()
  self.n.qi = self.n.qi + 1
  local p = self.qi[self.n.qi]
  if not p then
    local K, C = Skin(), (self.C or Skin().C)
    p = { b = CreateFrame("Button", nil, self.content) }
    p.hl = p.b:CreateTexture(nil, "BACKGROUND")
    call(p.hl, "SetAllPoints", p.b)
    K.fill(p.hl, C.inkRule, Sheet.LIST_HL)
    call(p.hl, "Hide")
    local sheet = self
    if isFn(p.b.SetScript) then
      p.b:SetScript("OnClick", function()
        if not (p.click and p.quest) then return end
        local ok, err = pcall(sheet.open, sheet, p.quest)
        if not ok and isFn(NS.caught) then NS.caught("a quest list item's click", err) end
      end)
      p.b:SetScript("OnEnter", function(me)
        if p.click then call(p.hl, "Show") end
        local v = sheet:view()
        v.lit = p.quest or false
        if p.block then
          local okT, lines = pcall(Sheet.questTipLines, p.block, p.env)
          if okT and isTable(lines) then tip(me, lines) end
        end
      end)
      p.b:SetScript("OnLeave", function()
        call(p.hl, "Hide")
        local v = sheet:view()
        if v.lit == p.quest then v.lit = false end
        untip()
      end)
    end
    self.qi[self.n.qi] = p
  end
  call(p.hl, "Hide")
  call(p.b, "ClearAllPoints")
  call(p.b, "Show")
  return p
end

-- Is this list unfolded by the player (host.view.lists, for the open quest only)?
function P:listOpen(key)
  local l = self:view().lists
  return isTable(l) and isTable(l.open) and key ~= nil and l.open[key] == true
end

function P:toggleList(key)
  if key == nil then return end
  local v = self:view()
  if not (isTable(v.lists) and v.lists.quest == self:sel()) then v.lists = { quest = self:sel(), open = {} } end
  if v.lists.open[key] then v.lists.open[key] = nil else v.lists.open[key] = true end
  if isFn(self.host.changed) then self.host.changed()
  elseif self.last then
    local l = self.last
    self:paint(l.blocks, l.W, l.env)
  end
end

---------------------------------------------------------------------------------------------------------------
-- The giver's picture (P2-037): see the head of this file
---------------------------------------------------------------------------------------------------------------
-- w, h: the box; gap: the least free space left of it; wait: seconds between SetCreature and the question "did a
-- model load" (the probe asked after 1 second, and that answer told the drawn boxes from the empty one).
Sheet.PIC = { w = 64, h = 72, gap = 8, wait = 1 }
local memPicture = nil          -- the switch when there are no saved settings (a host without Core)

local function pictureSettings()
  if not isFn(NS.settings) then return nil end
  local ok, s = pcall(NS.settings)
  return ok and isTable(s) and s or nil
end

function Sheet.pictureOn()
  local s = pictureSettings()
  if s then
    local v = s.giverPicture
    if type(v) == "boolean" then return v end
    if v ~= nil then s.giverPicture = nil end        -- not true or false: dropped
    return true
  end
  if memPicture ~= nil then return memPicture end
  return true
end

-- Saves the switch and has every quest page paint again. -> true
function Sheet.setPicture(on)
  on = on == true
  local s = pictureSettings()
  if s then s.giverPicture = on else memPicture = on end
  for sh in pairs(Sheet.sheets) do
    local h = isTable(sh.host) and sh.host.changed
    if isFn(h) then pcall(h)
    elseif sh.last then local l = sh.last pcall(sh.paint, sh, l.blocks, l.W, l.env) end
  end
  return true
end

-- The giver the page names first, when that giver is a person: its number, else nil (an object or an item gives the
-- quest, or nobody is known).
function Sheet.giverOf(blocks)
  for _, b in ipairs(blocks or {}) do
    if isTable(b) and b.kind == "where" and b.role == "start" then
      if type(b.npc) == "number" and b.npc > 0 then return b.npc end
      return nil
    end
  end
  return nil
end

-- A line of the head that stands beside the picture's place says how far right it reaches (the game's own measure of
-- its text, or `w` given by the caller; w = false: not measured). Called by the block kinds that can stand there; a
-- block there that does not call it leaves the place "not known", and then no picture is asked for.
function P:reach(x, fs, w)
  local r = self.reachT
  if not r then return end
  r.hit = true
  if w == nil then
    local ok, sw = call(fs, "GetStringWidth")
    w = (ok and type(sw) == "number") and sw or false
  else
    w = type(w) == "number" and (w - x) or false
  end
  if not w then r.unknown = true return end
  if x + w > r.right then r.right = x + w end
end

local function pictureBox(pic, on)
  pic.box = on == true
  for _, tx in ipairs(pic.parts or {}) do call(tx, on and "Show" or "Hide") end
end

-- The one model frame of this page, made at the first ask. nil when the client cannot make one (kept, not retried).
function P:pictureFrame()
  local pic = self.pic
  if pic.frame or pic.failed then return pic.frame end
  if type(CreateFrame) ~= "function" then pic.failed = "no CreateFrame" return nil end
  local ok, f = pcall(CreateFrame, "PlayerModel", nil, self.content)
  if not ok or not isTable(f) then pic.failed = tostring(f) return nil end
  pic.frame = f
  call(f, "SetSize", Sheet.PIC.w, Sheet.PIC.h)
  call(f, "EnableMouse", false)
  -- the box: a tint behind the figure and a 1 px edge, textures of the model frame itself (as the probe's), hidden
  -- until the game says a model is there
  pic.parts = {}
  local K, C = Skin(), (self.C or Skin().C)
  local okB, bg = pcall(K.rect, f, { 0.16, 0.12, 0.08 }, "BACKGROUND", nil, 0.28)
  if okB and isTable(bg) then
    call(bg, "SetAllPoints", f)
    pic.parts[#pic.parts + 1] = bg
  end
  local okE, e = pcall(K.edge, f, C.inkRule, "BORDER")
  if okE and isTable(e) then
    for _, tx in pairs(e) do pic.parts[#pic.parts + 1] = tx end
  end
  pictureBox(pic, false)
  return f
end

local function pictureView(self, why)
  local pic = self.pic
  local P0 = Sheet.PIC
  self:view().picture = { state = pic.state, npc = pic.npc, why = why, box = pic.box == true, file = pic.file,
    x = pic.x, y = pic.y, w = P0.w, h = P0.h }
end

-- No picture: the pending check dies (its run number is old), the box and the frame are hidden.
function P:pictureOff(why)
  local pic = self.pic
  pic.run = pic.run + 1
  pic.npc, pic.state, pic.file = nil, "none", nil
  if pic.frame then
    pictureBox(pic, false)
    call(pic.frame, "Hide")
  end
  pictureView(self, why)
end

-- One second after the ask: did the game load a model? A number: the box shows. Nothing: the frame is hidden.
function P:pictureCheck()
  local pic = self.pic
  local f = pic.frame
  local file = nil
  if f and isFn(f.GetModelFileID) then
    local ok, v = pcall(f.GetModelFileID, f)
    if ok and type(v) == "number" and v > 0 then file = v end
  end
  if file then
    pic.state, pic.file = "shown", file
    pictureBox(pic, true)
    pictureView(self, nil)
  else
    pic.state = "absent"
    pictureBox(pic, false)
    call(f, "Hide")
    pictureView(self, "the game has no model of this person loaded")
  end
end

-- The end of a page paint: npc = the giver to draw (nil: none), top = the y under the title, why = the reason there
-- is to be no picture (nil: there is room). The same giver again is only placed again, never asked for twice.
function P:picture(npc, top, W, why)
  local pic = self.pic
  local P0 = Sheet.PIC
  self.picWant = npc and { npc = npc, top = top, W = W, why = why } or nil
  if npc and not why and (self.picOff or 0) > top then why = "the page is scrolled past it" end
  if not npc or why then return self:pictureOff(why or "no person gives this quest") end
  local f = self:pictureFrame()
  if not f then return self:pictureOff("this client makes no model frame") end
  pic.x, pic.y = W - P0.w, top
  if pic.npc == npc and pic.state ~= "none" then
    if pic.state ~= "absent" then
      call(f, "ClearAllPoints")
      call(f, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", W, -top)
    end
    return pictureView(self, nil)
  end
  pic.run = pic.run + 1
  local run = pic.run
  pictureBox(pic, false)
  pic.npc, pic.state, pic.file = npc, "asked", nil
  -- the probe's calls, in the probe's order
  call(f, "ClearAllPoints")
  call(f, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", W, -top)
  if isFn(f.ClearModel) then pcall(f.ClearModel, f) end
  call(f, "Show")
  local asked = isFn(f.SetCreature) and pcall(f.SetCreature, f, npc)
  local timed = asked and isFn(NS.after) and NS.after(P0.wait, function()
    if pic.run ~= run then return end
    local ok, err = pcall(self.pictureCheck, self)
    if not ok and isFn(NS.caught) then NS.caught("the giver's picture", err) end
  end)
  if not timed then
    pic.state = "absent"
    call(f, "Hide")
    return pictureView(self, asked and "this client has no timer" or "this client's model frame took no person")
  end
  pictureView(self, nil)
end

-- The host scrolled the page (Panel.scrollSheet): past the picture's top it goes (a model frame is not known to be
-- cut at the page's edge as text is); back at the top it is asked for again.
function P:scrolled(off)
  self.picOff = tonumber(off) or 0
  local w = self.picWant
  if not w or w.why then return end
  if self.picOff > w.top then
    if self.pic.state ~= "none" then self:pictureOff("the page is scrolled past it") end
  elseif self.pic.state == "none" then
    self:picture(w.npc, w.top, w.W, nil)
  end
end

-- The sheet content and each pooled card own their scripts. Never repaint the page or log for a tick.
-- Their parent clips children. IsVisible alone still includes a line scrolled entirely out of sight.
local function timerVisible(fs, clip)
  local _, visible = call(fs, "IsVisible")
  if visible == false then return false end
  local _, onScreen = call(clip, "IsVisible")
  if onScreen == false then return false end
  local _, top = call(fs, "GetTop")
  local _, bottom = call(fs, "GetBottom")
  local _, high = call(clip, "GetTop")
  local _, low = call(clip, "GetBottom")
  if type(top) == "number" and type(bottom) == "number" and type(high) == "number" and type(low) == "number" then
    return top > low and bottom < high
  end
  return true
end

function Sheet.stopTimer(owner)
  call(owner, "SetScript", "OnUpdate", nil)
  call(owner, "SetScript", "OnShow", nil)
end

function Sheet.watchTimer(owner, fs, id, env, compact)
  local _, clip = call(owner, "GetParent")
  local age, last = 0, nil
  local function sync()
    age = 0
    local secs = NS.Box.timerSeconds(id, env)
    if secs ~= last or not secs then call(fs, "SetText", NS.Box.timerText(secs, compact)) end
    last = secs
    if not secs then Sheet.stopTimer(owner) end
  end
  call(owner, "SetScript", "OnShow", sync)
  call(owner, "SetScript", "OnUpdate", function(_, dt)
    age = age + dt
    if age >= 1 then
      age = 0
      if timerVisible(fs, clip) then sync() end
    end
  end)
  sync() -- a pooled card or reused page block may have spent minutes offscreen
end

-- One block at y in a column W wide; -> its height. (Kinds: Box.boxBlocks' contract.)
-- A plain click follows the identified target. The existing hit area still
-- owns the native tooltip, item modifiers and the right-click item menu.
function P:detailLink(fs, item, npc)
  if not self.host.links or not (item or npc) then return end
  local kind, id = item and "item" or "creature", item or npc
  if NS.Wiki.hidden(kind, id) then return end
  Skin().ink(fs, Skin().MIDNIGHT.pgLink)
  return function() NS.Hub.go(kind, id) end
end

function P:block(b, y, W, env)
  local K, C = Skin(), (self.C or Skin().C)
  local content = self.content
  local k = b.kind
  local ink = b.tone == "dim" and C.inkDim or (b.tone == "warn" and (C.inkWarn or { 0.6, 0.15, 0.05 }) or C.ink)
  local ind = (b.indent or 0) * 14
  local view = self:view()
  if k == "title" then
    local fs = self:fsOf("sheetTitle", C.inkTitle)
    call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -y)
    local h = paraHeight(fs, "sheetTitle", W, b.text)
    if b.tag then
      local t = self:fsOf("sheetSmall", C.inkDim)
      call(t, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -(y + h + 1))
      call(t, "SetText", "(" .. b.tag .. ")")
      h = h + 17
    end
    return h + 3
  elseif k == "sub" then
    local fs = self:fsOf("sheetSmall", C.inkDim)
    call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -y)
    call(fs, "SetText", K.questLevelLine(b.text, b.levelColour, not self.C))
    self:reach(0, fs)
    local q = Sheet.quest(self:sel(), env)
    -- the game wins over an overruled done mark (review L4, Model.gameWins), as the state line itself does
    local Mo = NS.Model
    local envM = isTable(Mo) and isFn(Mo.gameWins) and Mo.gameWins(self:sel(), env) or env
    local m = Sheet.markOf(q, envM, b.icon)
    local mk = self:markOf()
    mk:Set(m.mark == "progress" and "take" or m.mark, K.heldColour(m.mark, m.colour), 18)   -- held, not finished: "!" (the grey "?" is the map's)
    call(mk.frame, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -(y + 20))
    local s = self:fsOf("sheetBody", C.ink)
    call(s, "SetPoint", "TOPLEFT", content, "TOPLEFT", 26, -(y + 21))
    local words = m.mark == "lock" and Sheet.markWords(m) or (b.state or Sheet.markWords(m))
    local h = paraHeight(s, "sheetBody", W - 26, words)
    self:reach(26, s)
    view.boxMark = { mark = m.mark, colour = m.colour, words = words }
    return 21 + max(20, h) + 4
  elseif k == "head" then
    local top = 8
    if b.rule then
      local t = self:texOf("ARTWORK")
      K.fill(t, C.inkRule, 0.8)
      call(t, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -(y + 6))
      call(t, "SetSize", W, 1)
      top = 14
    end
    local fs = self:fsOf("sheetHead", C.inkTitle)
    call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -(y + top))
    call(fs, "SetText", b.text)
    self:reach(0, fs)
    return top + 22
  elseif b.rep and b.change then
    local label = self:fsOf("line", C.ink)
    call(label, "SetText", b.factionName)
    local width = math.min(W, max(80, ceil(Skin().textWidth(label, "line") * 1.15) + 10))
    Skin().factionPair(content, self:fsOf("body"), label, (b.change > 0 and "+" or "") .. b.change,
      b.factionName, 0, y, width, not self.C)
    return Skin().rewardHeight + 2
  elseif k == "para" or k == "line" or k == "note" then
    local role = k == "note" and "sheetSmall" or "sheetBody"
    local fs = self:fsOf(role, k == "note" and C.inkDim or ink)
    call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", ind, -y)
    local h = paraHeight(fs, role, W - ind, b.text)
    if b.timerId then
      Sheet.watchTimer(content, fs, b.timerId, env)
      self.timed = true
    end
    self:reach(ind, fs)
    if type(b.quest) == "number" and b.quest ~= self:sel() then
      local id = b.quest
      self:hitOf(ind, y, W - ind, h, function() self:open(id) end)
    end
    return h + 4
  elseif k == "where" then
    local fs = self:fsOf("sheetBody", ink)
    call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -y)
    local h = paraHeight(fs, "sheetBody", W, b.name)
    local pl = self:fsOf("sheetSmall", C.inkDim)
    call(pl, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -(y + h + 1))
    local h2 = paraHeight(pl, "sheetSmall", W, b.place)
    h = h + h2 + 3
    local follow = self:detailLink(fs, b.item, b.npc)
    if b.item or follow then self:hitOf(0, y, W, h, follow, { { text = b.name }, { text = b.place } }, b.item) end
    if b.pin and isTable(NS.Pins) then
      local pin = b.pin
      local Pn = NS.Pins
      local okF, has = false, nil
      if isFn(Pn.find) then okF, has = pcall(Pn.find, pin.key, pin.quest) end
      local pinned = (okF and has) and true or false
      -- a chip of the kit, as the page's other controls (review U16: it was a red underlined link)
      local ch = self:chipRow({ { key = "pin", text = pinned and "Remove pin" or "Pin on map", on = pinned,
        tip = { { text = pinned and "Remove pin" or "Pin on map", colour = C.gold },
          { text = pinned and "Take this place's pin off Candle's map." or "Put a pin on Candle's map at this place.",
            colour = C.text } },
        fn = function()
          local okH, got = false, nil
          if isFn(Pn.find) then okH, got = pcall(Pn.find, pin.key, pin.quest) end
          if okH and got and isFn(Pn.remove) then pcall(Pn.remove, got)
          elseif isFn(Pn.add) then pcall(Pn.add, { kind = pin.kind, map = pin.map, x = pin.x, y = pin.y, text = pin.text,
            quest = pin.quest, key = pin.key }) end
          if isFn(self.host.changed) then self.host.changed() end
        end } }, 0, y + h + 3, W)
      view.pins = view.pins or {}
      view.pins[#view.pins + 1] = { key = pin.key, pinned = pinned, text = pinned and "Remove pin" or "Pin on map" }
      h = h + 3 + ch
    end
    return h + 6
  elseif k == "chain" then
    local r = self:fsOf("sheetSmall", C.inkDim)
    call(r, "SetPoint", "TOPRIGHT", content, "TOPLEFT", W, -y)
    call(r, "SetJustifyH", "RIGHT")
    call(r, "SetText", b.count or "")
    if b.text and b.text ~= "" then
      local l = self:fsOf("sheetBody", C.ink)
      call(l, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -y)
      call(l, "SetPoint", "TOPRIGHT", r, "TOPLEFT", -8, 0)
      call(l, "SetText", b.text)
    end
    return 20
  elseif k == "step" then
    local q = Sheet.quest(b.quest, env)
    local m = Sheet.markOf(q, env, b.icon)
    local mk = self:markOf()
    mk:Set(m.mark == "progress" and "take" or m.mark, K.heldColour(m.mark, m.colour), 15)
    call(mk.frame, "SetPoint", "TOPLEFT", content, "TOPLEFT", 4, -(y + 1))
    local fs = self:fsOf("sheetBody", (b.here or b.front) and C.inkTitle or C.ink)
    call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 26, -y)
    local suffix = b.here and "  (this quest)" or (b.front and "  (you are here)" or "")
    local h = paraHeight(fs, "sheetBody", W - 26, (b.num and (b.num .. ". ") or "") .. tostring(b.text) .. suffix)
    if not b.here and type(b.quest) == "number" then
      local id = b.quest
      self:hitOf(0, y, W, h, function() self:open(id) end)
    end
    view.steps = view.steps or {}
    view.steps[#view.steps + 1] = { quest = b.quest, mark = m.mark, colour = m.colour, here = b.here == true,
      front = b.front == true, num = b.num }
    return max(20, h + 3)
  elseif k == "gap" then
    -- steps of a long chain left out: one dim line where they stand ("Show all N steps" under the chain unfolds)
    local fs = self:fsOf("sheetSmall", C.inkDim)
    call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 26, -(y + 2))
    local h = paraHeight(fs, "sheetSmall", W - 26, tostring(b.text))
    view.gaps = view.gaps or {}
    view.gaps[#view.gaps + 1] = { text = b.text, n = b.n }
    return max(18, h + 5)
  elseif k == "controls" then
    -- Set as goal, Hide this quest, Mark done (Box.pageControls): chips under the title; a click changes Candle's
    -- own saved data only (QuestSheet.applyControl)
    local items = {}
    local id = b.quest
    for _, c in ipairs(b.items or {}) do
      local key = c.key
      items[#items + 1] = { key = key, text = c.label, on = c.on,
        tip = { { text = c.label, colour = C.gold }, { text = tostring(c.tip or ""), colour = C.text } },
        fn = function() self:control(key, id) end }
    end
    -- the game overrules a done mark (Box.overruledNote, review L4): one line above the chips says so
    local noteH = 0
    if type(b.note) == "string" and b.note ~= "" then
      local fs = self:fsOf("sheetSmall", C.inkDim)
      call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", 0, -(y + 2))
      noteH = paraHeight(fs, "sheetSmall", W, b.note) + 4
      self:reach(0, fs)
    end
    local h, drawn, far = self:chipRow(items, 0, y + 2 + noteH, W)
    self:reach(0, nil, far or false)
    view.controls = { quest = id, items = drawn, note = b.note }
    return h + 8 + noteH
  elseif k == "fold" then
    local link = self:linkOf(b.text, 22, y + 1, function() if isFn(self.host.toggleChain) then self.host.toggleChain() end end)
    view.chainFold = { text = b.text, open = b.open == true, button = link.b }
    return 20
  elseif k == "group" then
    -- a chain step that is a set of alternatives: its number and how many, where a step's name goes; its quests follow
    local fs = self:fsOf("sheetBody", C.ink)
    call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 26, -y)
    local h = paraHeight(fs, "sheetBody", W - 26, (b.num and (b.num .. ". ") or "") .. tostring(b.text))
    return max(20, h + 3)
  elseif k == "qitem" then
    if b.hidden and not self:listOpen(b.list) then return 0 end
    local x0 = ind
    local q = Sheet.quest(b.quest, env)
    local m = Sheet.markOf(q, env, b.icon)
    local mk = self:markOf()
    mk:Set(m.mark == "progress" and "take" or m.mark, K.heldColour(m.mark, m.colour), 14)
    call(mk.frame, "SetPoint", "TOPLEFT", content, "TOPLEFT", x0 + 3, -(y + 3))
    local nx = x0 + 22
    local name = self:fsOf("sheetBody", b.here and C.inkTitle or C.ink)
    call(name, "SetPoint", "TOPLEFT", content, "TOPLEFT", nx, -(y + 2))
    local hN = paraHeight(name, "sheetBody", W - nx - 4, tostring(b.text) .. (b.here and "  (this quest)" or ""))
    -- where it is from: under the name, anchored to the name's own text (no width estimated), wrapping in the item
    local from = self:fsOf("sheetSmall", C.inkDim)
    call(from, "SetPoint", "TOPLEFT", name, "BOTTOMLEFT", 0, -1)
    local hF = paraHeight(from, "sheetSmall", W - nx - 4, tostring(b.from or "giver not known"))
    local h = 2 + hN + 1 + hF + 3
    local p = self:qiOf()
    call(p.b, "SetPoint", "TOPLEFT", content, "TOPLEFT", x0, -y)
    call(p.b, "SetSize", W - x0, h)
    p.quest, p.block, p.env = b.quest, b, env
    p.click = (not b.here) and type(b.quest) == "number" and b.quest ~= self:sel()
    view.qitems = view.qitems or {}
    view.qitems[#view.qitems + 1] = { quest = b.quest, list = b.list, here = b.here == true, text = b.text, from = b.from,
      mark = m.mark, colour = m.colour, y = y, h = h, x = x0, button = p.b, hl = p.hl, click = p.click == true,
      hidden = b.hidden == true }
    return h + 1
  elseif k == "qfold" then
    local open = b.open == true or self:listOpen(b.list)
    local text = open and "Show fewer" or ("Show all " .. tostring(b.n))
    local link = self:linkOf(text, ind + 22, y + 3, function() self:toggleList(b.list) end)
    view.qfolds = view.qfolds or {}
    view.qfolds[#view.qfolds + 1] = { list = b.list, text = text, open = open, n = b.n, button = link.b }
    return 22
  elseif k == "items" then
    local cols, bw, bh = 2, floor((W - 6) / 2), 40
    for i, it in ipairs(b.items or {}) do
      self.n.item = self.n.item + 1
      local p = self:itemOf(self.n.item)
      local col, row = (i - 1) % cols, floor((i - 1) / cols)
      local info = K.item(it.id)
      local r, g, bl = 1, 1, 1
      if info.quality then r, g, bl = K.qualityColour(info.quality) end
      Sheet.itemTarget(content, p, nil, it.id, info.name or it.name, it.variant == nil)
      call(p.b, "ClearAllPoints")
      call(p.b, "SetPoint", "TOPLEFT", content, "TOPLEFT", col * (bw + 6), -(y + row * (bh + 4)))
      call(p.b, "SetSize", bw, bh)
      call(p.b, "Show")
      if info.icon ~= nil then call(p.icon, "SetTexture", info.icon) else call(p.icon, "SetTexture", "Interface\\Icons\\INV_Misc_QuestionMark") end
      call(p.name, "SetText", (info.name or it.name) .. ((it.n or 1) > 1 and (" x" .. it.n) or ""))
      call(p.name, "SetTextColor", r, g, bl, 1)
      if p.count then call(p.count, "SetText", "") end
    end
    return ceil(#(b.items or {}) / cols) * (bh + 4) + 4
  elseif k == "gains" then
    local t = self:texOf("ARTWORK")
    call(t, "SetTexture", "Interface\\Icons\\XP_Icon")
    call(t, "SetSize", 18, 18)
    call(t, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -y)
    local fs = self:fsOf("sheetBody", K.rewardColour("xp", not self.C))
    call(fs, "SetPoint", "LEFT", t, "RIGHT", 5, 0)
    call(fs, "SetText", tostring(b.xp or ""))
    if b.copper then
      local mf = self:fsOf("sheetBody", C.ink)
      call(mf, "SetPoint", "LEFT", fs, "RIGHT", 16, 0)
      call(mf, "SetText", Sheet.coinText(b.copper, b.money or ""))
    end
    return 24
  elseif k == "check" then
    local atlas = K.markAtlas(b.mark == "check" and "check" or "cross")
    if b.mark == "unknown" then atlas = nil end
    if atlas then
      local t = self:texOf("ARTWORK")
      if isFn(t.SetAtlas) then pcall(t.SetAtlas, t, atlas) end
      call(t, "SetSize", 14, 14)
      call(t, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -(y + 1))
    else
      local g = self:fsOf("sheetSmall", b.ok == true and (C.inkOk or { 0.1, 0.4, 0.1 }) or (b.ok == false and (C.inkBad or { 0.6, 0.12, 0.05 }) or C.inkDim))
      call(g, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -(y + 1))
      call(g, "SetText", b.ok == true and "+" or (b.ok == false and "x" or "?"))
    end
    local fs = self:fsOf("sheetBody", ink)
    call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 20, -y)
    local h = paraHeight(fs, "sheetBody", W - 20, tostring(b.text))
    return h + 4
  elseif k == "money" then
    -- "Requires" then the coins, the coins anchored to the label's right edge (no width is estimated)
    local l = self:fsOf("sheetBody", C.ink)
    call(l, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -y)
    call(l, "SetText", tostring(b.text or "Requires"))
    local mf = self:fsOf("sheetBody", C.ink)
    call(mf, "SetPoint", "TOPLEFT", l, "TOPRIGHT", 6, 0)
    call(mf, "SetText", Sheet.coinText(b.copper, b.money or ""))
    return 20
  elseif k == "pair" then
    local r = self:fsOf("sheetBody", b.xp and K.rewardColour("xp", not self.C) or b.you and C.inkTitle or C.ink)
    call(r, "SetPoint", "TOPRIGHT", content, "TOPLEFT", W, -y)
    call(r, "SetJustifyH", "RIGHT")
    call(r, "SetText", b.right or "")
    local l = self:fsOf("sheetBody", b.you and C.inkTitle or ink)
    call(l, "SetPoint", "TOPLEFT", content, "TOPLEFT", ind, -y)
    call(l, "SetPoint", "TOPRIGHT", r, "TOPLEFT", -10, 0)
    call(l, "SetText", b.left or "")
    return 19
  end
  local fs = self:fsOf("sheetBody", ink)
  call(fs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -y)
  call(fs, "SetText", tostring(b.text or k))
  return 18
end

-- One line per objective under the Objective sentence, from the sheet's left edge: the count ("3 / 10"), a tick for a
-- finished one, the name. The tick's place is kept only when a line is finished, so the names of one quest line up.
-- Under the name of an objective not finished yet: where it is got, small and dim (Box.objectiveWhere; the owner,
-- 2026-11-19: always, not only under More details). Hovering the two lines shows the item's own tooltip (an item
-- objective) with every source under it, else Candle's lines.
function P:objectiveLines(y, W, env)
  local C = (self.C or Skin().C)
  local content = self.content
  local view = self:view()
  local q = Sheet.quest(self:sel(), env)
  local objs = {}
  if q and self.host.links then
    local counts = NS.WikiQuest.counts(q.id)
    objs = NS.WikiQuest.guideProgress(q, env, counts)
    for _, o in ipairs(objs) do
      -- A creature id can also be a conversation, rescue or other event.
      -- Leave the verb to the quest sentence instead of assuming a kill.
      local person = o.kind == "kill" and o.id and NS.DB.npc(o.id, env.side)
      if person and not o.game then o.name = person.name or o.name end
      local key = o.item and "item" or person and "npc" or o.kind == "useobject" and "object"
      local row = counts and key and counts.kind[key .. ":" .. tostring(o.id)]
      if row and not o.text and tonumber(row.amount) and tonumber(row.amount) > 1 then
        o.text = row.amount .. " x"
      end
    end
  elseif q then
    objs = Sheet.objectives(q, env)
  end
  local wheres = {}
  if q and isTable(NS.Box) and isFn(NS.Box.objectiveWhere) then
    local okW, list = pcall(NS.Box.objectiveWhere, q.id, env)
    if okW and isTable(list) then wheres = list end
  end
  local function whereOf(o)
    if type(o.id) ~= "number" then return nil end
    for _, w in ipairs(wheres) do
      if w.id == o.id and ((w.kind == "item") == (o.item ~= nil)) then return w end
    end
    return nil
  end
  local drawn = {}
  view.objectives = drawn
  if #objs == 0 then return 0 end
  local h0 = y + 2
  local counts, cw, measured, anyCount, anyDone = {}, 0, true, false, false
  for i, o in ipairs(objs) do
    if o.done then anyDone = true end
    if o.text then
      anyCount = true
      local cfs = self:fsOf("sheetSmall", o.done and C.inkDim or C.ink)
      call(cfs, "SetText", o.text)
      local okW, sw = call(cfs, "GetStringWidth")
      if okW and type(sw) == "number" and sw > 0 then cw = max(cw, ceil(sw)) else measured = false end
      counts[i] = cfs
    end
  end
  if not anyCount then cw = 0 elseif not measured or cw <= 0 then cw = Sheet.OBJ_COUNT_W end
  local tickX = anyCount and (cw + Sheet.OBJ_GAP) or 0
  local left = tickX + (anyDone and (Sheet.OBJ_TICK + 5) or 0)
  for i, o in ipairs(objs) do
    local ink = o.done and C.inkDim or C.ink
    local nameX = left
    if o.item and NS.Where and isFn(NS.Where.buyItem) and NS.Where.buyItem(o.item, env) then
      local j = self.n.buy + 1
      self.n.buy = j
      self.buy[j] = Sheet.buyButton(content, self.buy[j], o.item, env, left, h0 + 1)
      nameX = left + Sheet.COIN + Sheet.COIN_GAP
    end
    local tick
    if o.done then
      tick = self:tickOf()
      call(tick.frame, "SetPoint", "TOPLEFT", content, "TOPLEFT", tickX, -(h0 + 1))
    end
    local cfs = counts[i]
    if cfs then
      call(cfs, "SetPoint", "TOPLEFT", content, "TOPLEFT", 0, -(h0 + 1))
      call(cfs, "SetWidth", cw)
    end
    local nfs = self:fsOf("sheetBody", ink)
    call(nfs, "SetPoint", "TOPLEFT", content, "TOPLEFT", nameX, -h0)
    local h = max(18, paraHeight(nfs, "sheetBody", W - nameX, o.name))
    local follow = self:detailLink(nfs, o.item, o.kind == "kill" and o.id)
    local button
    local w = (not o.done) and whereOf(o) or nil
    if w then
      local wfs = self:fsOf("sheetSmall", C.inkDim)
      call(wfs, "SetPoint", "TOPLEFT", content, "TOPLEFT", nameX, -(h0 + h))
      local wh = paraHeight(wfs, "sheetSmall", W - nameX, w.text)
      button = self:hitOf(nameX, h0, W - nameX, h + wh, follow, w.tip, o.item or (w.kind == "item" and w.id or nil))
      h = h + wh + 2
    elseif o.item or follow then
      button = self:hitOf(nameX, h0, W - nameX, h, follow, { { text = o.name } }, o.item)
    end
    drawn[#drawn + 1] = { button = follow and button, name = o.name, text = o.text, done = o.done == true, source = o.source,
      tick = tick and tick.how or nil, countX = cfs and 0 or nil, nameX = nameX,
      where = w and w.text or nil, tipItem = w and w.kind == "item" and w.id or nil, tip = w and w.tip or nil }
    h0 = h0 + h + 2
  end
  return h0 - y + 4
end

-- A chip of the controls row was clicked: the change (Candle's own saved data), then the pages repaint through the
-- change signals; when nothing heard them, this sheet's host (or the sheet itself) paints again.
function P:control(key, id)
  local before = Sheet.repaints
  local env = self.last and self.last.env or nil
  local ok, why = Sheet.applyControl(key, id, env)
  if not ok and type(why) == "string" then say(why) end
  self:view().lastControl = { key = key, quest = id, ok = ok == true, why = why }
  if Sheet.repaints == before then
    if isFn(self.host.changed) then pcall(self.host.changed)
    elseif self.last then
      local l = self.last
      self:paint(l.blocks, l.W, l.env)
    end
  end
end

-- One block of another file at y (QuestSheet.block): its head (a click folds it), then its own frame, asked for its
-- height. -> the height used (0: left out; a paint that raised, or nothing to show)
function P:extBlock(spec, y, W, env, drawnList)
  local K, C = Skin(), (self.C or Skin().C)
  local name = spec.name
  local id = self:sel()
  local fr = self.ext[name]
  if not fr then
    fr = CreateFrame("Frame", nil, self.content)
    self.ext[name] = fr
  end
  local folded = Sheet.folded[name] == true
  local HEAD = Sheet.EXT_HEAD
  local entry = { name = name, title = spec.title, order = spec.order, y = y, folded = folded, h = 0 }
  drawnList[#drawnList + 1] = entry
  local bodyH = 0
  if not folded then
    call(fr, "ClearAllPoints")
    call(fr, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", 0, -(y + HEAD))
    call(fr, "SetSize", W, 1)
    call(fr, "Show")
    Sheet.relay.inPaint = Sheet.relay.inPaint + 1          -- a QuestSheet.changed() from here is counted (review L7)
    Sheet.relay.painting = name
    local ok, h = pcall(spec.paint, fr, id, env, W)
    Sheet.relay.inPaint = max(0, Sheet.relay.inPaint - 1)
    if not ok then
      call(fr, "Hide")
      local text = tostring(h)
      entry.error = text
      if Sheet.blockErr[name] ~= text then
        Sheet.blockErr[name] = text
        if isFn(NS.caught) then NS.caught("the quest page block " .. name, text) end
      end
      return 0
    end
    h = tonumber(h) or 0
    if h <= 0 then call(fr, "Hide") entry.empty = true return 0 end
    bodyH = ceil(h)
    call(fr, "SetHeight", bodyH)
  else
    call(fr, "Hide")
  end
  -- the head: the block's title as the page's heads, and at the right "Hide" / "Show" (anchored to the right edge)
  local fs = self:fsOf("sheetHead", C.inkTitle)
  call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", 0, -(y + 8))
  call(fs, "SetText", spec.title)
  local r = self:fsOf("sheetSmall", C.inkDim)
  call(r, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", W, -(y + 11))
  call(r, "SetJustifyH", "RIGHT")
  call(r, "SetText", folded and "Show" or "Hide")
  self:hitOf(0, y, W, HEAD, function()
    Sheet.folded[name] = (not folded) or nil
    if isFn(self.host.changed) then self.host.changed()
    elseif self.last then local l = self.last self:paint(l.blocks, l.W, l.env) end
  end, { { text = spec.title, colour = C.gold }, { text = folded and "Click to show this part." or "Click to fold this part.", colour = C.text } })
  entry.h = HEAD + bodyH + (bodyH > 0 and 4 or 0)
  entry.shown = not folded
  return entry.h
end

-- Every block from the content's top; the objective lines after the "Objective" head's sentence; the blocks of other
-- files (QuestSheet.block) between them by order, on a quest's page only (it starts with a title); what is left of
-- the pools is hidden. -> the column's height
function P:paint(blocks, W, env)
  if self.timed then Sheet.stopTimer(self.content) self.timed = nil end
  if not relay.relaying and relay.inPaint == 0 then relay.loop, relay.refused = 0, 0 end   -- not caused by the relay (L7)
  self.n = { fs = 0, tex = 0, hit = 0, mark = 0, item = 0, link = 0, tick = 0, buy = 0, qi = 0, chip = 0 }
  self.last = { blocks = blocks, W = W, env = env }
  local view = self:view()
  view.steps = {}
  view.questLinks, view.rewards = nil, nil
  if self.questLinks then NS.GraphBox.hideLinks(self) end
  view.objectives = nil
  view.qitems, view.qfolds, view.lit = {}, {}, false
  view.controls, view.pins, view.gaps, view.chainFold = nil, nil, nil, nil
  if isTable(view.lists) and view.lists.quest ~= self:sel() then view.lists = nil end   -- another quest: folded again
  local exts = {}
  if isTable(blocks) and isTable(blocks[1]) and blocks[1].kind == "title" and type(self:sel()) == "number" then
    for _, spec in ipairs(Sheet.blockList()) do
      -- The hub uses the two compact sections after rewards instead of the legacy diagram.
      if spec.name ~= "graph" or not self.host.links then exts[#exts + 1] = spec end
    end
  end
  local extDrawn, used, layout = {}, {}, {}
  view.layout = layout                       -- the page's heads and the other files' blocks, top to bottom, with y
  -- the giver's picture (P2-037): wanted on a quest's page whose first giver is a person, with the switch on. It
  -- sits under the title at the right; every line that stands beside that place says how far right it reaches
  -- (P:reach), and the picture is asked for only when all of them end left of it. No line is ever moved for it.
  local PIC = Sheet.PIC
  local want, picWhy, picTop = nil, nil, nil
  local beside = { right = 0, unknown = false, hit = false }
  if #exts > 0 or (isTable(blocks) and isTable(blocks[1]) and blocks[1].kind == "title") then
    if Sheet.pictureOn() then want = Sheet.giverOf(blocks) else picWhy = "switched off" end
  end
  local function isBeside(y0) return want ~= nil and picTop ~= nil and y0 < picTop + PIC.h end
  local nextExt = 1
  local function extsBefore(order)
    while exts[nextExt] and (order == nil or exts[nextExt].order < order) do
      local spec = exts[nextExt]
      nextExt = nextExt + 1
      used[spec.name] = true
      local y0 = self.extY
      local hE = self:extBlock(spec, y0, W, env, extDrawn)
      if hE > 0 then layout[#layout + 1] = { kind = "block", name = spec.name, y = y0, h = hE } end
      if hE > 0 and isBeside(y0) then beside.unknown = true end     -- another file's block: its reach is not known
      self.extY = y0 + hE
    end
  end
  local y, afterObjective, cur = 0, false, 0
  for _, b in ipairs(blocks or {}) do
    local o = ownOrder(b, cur)
    if o > cur then
      self.extY = y
      extsBefore(o)
      y = self.extY
    end
    cur = o
    if b.kind == "head" or b.kind == "title" or b.kind == "controls" then
      layout[#layout + 1] = { kind = b.kind, text = b.text, y = y }
    end
    local besideIt = isBeside(y)
    beside.hit = false
    self.reachT = besideIt and beside or nil
    local hB = 0
    if b.kind == "fieldGuide" then
      hB = NS.WikiPage.sheetRewards(self, b.facts, y, W)
      view.rewards = self.guide.view
    elseif b.kind == "questLinks" then
      for _, section in ipairs(b.sections) do
        local link = NS.GraphBox.compact(self, section, 0, y + hB, W, self.host.links)
        local entry = { kind = "block", name = section.questFold.key, title = section.title,
          folded = link.folded, y = link.y, h = link.h }
        extDrawn[#extDrawn + 1] = entry
        layout[#layout + 1] = entry
        hB = hB + link.h
      end
      view.questLinks = self.questLinks
    else
      hB = self:block(b, y, W, env)
    end
    self.reachT = nil
    if besideIt and hB > 0 and not beside.hit then beside.unknown = true end   -- a kind that does not say its reach
    y = y + hB
    if b.kind == "title" and picTop == nil then picTop = y end
    if afterObjective and b.kind == "para" then
      local y0 = y
      local hO = self:objectiveLines(y, W, env)
      if hO > 0 and isBeside(y0) then beside.unknown = true end
      y = y + hO
      afterObjective = false
    end
    afterObjective = b.kind == "head" and b.text == "Objective"
  end
  if self.guide and not view.rewards then NS.WikiPage.sheetRewards(self) end
  self.extY = y
  extsBefore(nil)
  y = self.extY
  if want and not picTop then want = nil end
  if want then
    if beside.unknown then picWhy = "no room beside the page's head (a line there could not be measured)"
    elseif beside.right + PIC.gap > W - PIC.w then picWhy = "no room beside the page's head" end
  end
  self:picture(want, picTop or 0, W, picWhy)
  view.blocks = extDrawn
  for name, fr in pairs(self.ext) do
    if not used[name] then call(fr, "Hide") end
  end
  for _, kind in ipairs({ "fs", "tex", "hit", "buy" }) do
    local pool = self[kind]
    for i = self.n[kind] + 1, #pool do call(pool[i], "Hide") end
  end
  for i = self.n.chip + 1, #self.chip do local p = self.chip[i] call(p.b, "Hide"); call(p.fs, "Hide"); p.fn, p.tip = nil, nil end
  for i = self.n.mark + 1, #self.mark do call(self.mark[i].frame, "Hide") end
  for i = self.n.tick + 1, #self.tick do call(self.tick[i].frame, "Hide") end
  for i = self.n.item + 1, #self.item do Sheet.itemTarget(self.content, self.item[i]) end
  for i = self.n.hit + 1, #self.hit do
    local s = Skin().state[self.hit[i]]
    if s.over then untip() end
    s.item, s.over, s.tip, s.fn = nil, nil, nil, nil
  end
  for i = self.n.qi + 1, #self.qi do local p = self.qi[i] call(p.b, "Hide"); call(p.hl, "Hide"); p.click, p.block = false, nil end
  for i = self.n.link + 1, #self.link do local p = self.link[i] call(p.b, "Hide"); call(p.fs, "Hide"); call(p.u, "Hide") end
  return y
end

---------------------------------------------------------------------------------------------------------------
-- The foot of a held quest's page: Abandon, Share, Track / Stop tracking (the QUEST item, notes/actions.md)
---------------------------------------------------------------------------------------------------------------
-- In the order of the game's own quest page as read from Blizzard's UI source (`forever` branch): abandon at the left,
-- track at the right, share between them. PLAN.md 7 records only that the page's three buttons call the game's three
-- functions, NOT their order; not seen in game. The game's red button look is Skin.button, as everywhere in Candle. A
-- button the player cannot use now is greyed and its tooltip says why; a click on it does nothing. Nothing here runs
-- except from a click: paint only reads (NS.Game.canShare reads the game's answers). The three actions are named
-- ONLY in A:click, as calls (tests/lua/noauto_test.lua); elsewhere only whether they exist is asked.

Sheet.ACTION_PAD = 6
Sheet.ACTION_KEYS = { "abandon", "share", "track" }

local A = {}
A.__index = A

local function gameOk() return isTable(NS.Game) end
local function canShareFn() return gameOk() and isFn(NS.Game.canShare) and NS.Game.canShare or nil end

function Sheet.actions(parent, host)
  local K = Skin()
  local bar = setmetatable({ host = isTable(host) and host or {}, view = { shown = false }, quest = nil, width = nil,
    st = {}, btn = {} }, A)
  bar.frame = CreateFrame("Frame", nil, parent)
  call(bar.frame, "Hide")
  local LABEL = { abandon = "Abandon", share = "Share", track = "Track" }
  for _, key in ipairs(Sheet.ACTION_KEYS) do
    bar.st[key] = { enabled = false, why = nil, label = LABEL[key] }
    local b = K.button(bar.frame, LABEL[key], function(_, button)
      if button == nil or button == "LeftButton" then bar:click(key) end
    end)
    bar.btn[key] = b
    if bar.host.menu then
      call(K.rect(b, K.C.hubGold, "HIGHLIGHT", nil, 0.12), "SetAllPoints", b)
    end
    -- greyed: the kit's paint, with our own state first (kept in our table, never on the frame)
    local s = K.state[b]
    if isTable(s) and isFn(s.paint) then
      local base = s.paint
      s.paint = function()
        if bar.st[key].enabled then
          K.edgeColour(s.edge, K.C.btnEdge)
          base()
        else
          K.fill(s.bg, K.C.chip)
          K.ink(s.fs, K.C.faint)
          K.edgeColour(s.edge, K.C.chipEdge)
        end
      end
    end
    if isFn(b.HookScript) then
      pcall(b.HookScript, b, "OnEnter", function(me) bar:tip(key, me) end)
      pcall(b.HookScript, b, "OnLeave", function() untip() end)
    end
  end
  -- The transient menu shares these buttons but is not a quest page or a repaint listener.
  if bar.host.menu then return bar end
  -- the page's host repaints the box, the list and the maps when a goal or a mark changes (QuestSheet.refreshAll)
  Sheet.bars[bar] = true
  Sheet.hear()
  return bar
end

-- The tooltip of one button: what it does, or why it is greyed (share's reason is read again: combat may have
-- started since the paint).
function A:tip(key, owner)
  local s = self.st[key]
  if key == "share" and type(self.quest) == "number" then
    local can = canShareFn()
    if can then
      local ok, yes, why = pcall(can, self.quest)
      if ok then
        local was = s.enabled
        s.enabled = yes == true
        s.why = why or (s.enabled and "Share this quest with your party." or "Not available.")
        -- the button is drawn again when it changed (review QA15): never grey and usable, or the reverse
        if was ~= s.enabled then
          local ks = Skin().state[self.btn[key]]
          if isTable(ks) and isFn(ks.paint) then pcall(ks.paint) end
          if isTable(self.view) and isTable(self.view.buttons) and isTable(self.view.buttons[key]) then
            self.view.buttons[key].enabled, self.view.buttons[key].why = s.enabled, s.why
          end
        end
      end
    end
  end
  local C = Skin().C
  local lines = { { text = s.label, colour = C.gold } }
  if s.why then lines[#lines + 1] = { text = s.why, colour = s.enabled and C.text or C.dim } end
  tip(owner, lines)
end

-- A click: the only way any of the three reaches the game.
function A:click(key)
  local s = self.st[key]
  local id = self.quest
  if not (s and s.enabled) or type(id) ~= "number" then return end
  if self.host.menu and not self.host.dismiss(id) then return end
  local ok, done, why
  if not gameOk() then return end
  if key == "abandon" then
    if isFn(NS.Game.abandon) then ok, done, why = pcall(NS.Game.abandon, id) end
  elseif key == "share" then
    if isFn(NS.Game.share) then ok, done, why = pcall(NS.Game.share, id) end
  elseif key == "track" then
    if isFn(NS.Game.track) then ok, done, why = pcall(NS.Game.track, id, not s.on) end
  end
  if ok == false then say("that did not work: " .. tostring(done))
  elseif why then say(why) end
  self.view.last = { key = key, quest = id, ok = ok == true and done == true, why = why }
  if isFn(self.host.changed) then pcall(self.host.changed) end
  -- the button's own label follows at once (Track <-> Stop tracking)
  if self.quest == id then self:paint(id, nil, self.width) end
end

local function envNow(env)
  if isTable(env) then return env end
  local B = NS.Box
  if isTable(B) and isFn(B.env) then
    local ok, e = pcall(B.env)
    if ok and isTable(e) then return e end
  end
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then return e end
  end
  return {}
end

-- What a chip of the controls row does (Box.pageControls' keys). Candle's own saved data only: a goal
-- (NS.Goals.add / remove, the character playing) or the quest's saved mark (NS.Model.setMark: "ignore" for Hide,
-- "done" for Mark done, nil to take either off). Nothing here reaches the game. -> ok, why
function Sheet.applyControl(key, id, env)
  env = envNow(env)
  if type(id) ~= "number" then return false, "no quest" end
  if env.mine == false then return false, "only the character playing can change its goals and marks" end
  local M = NS.Model
  local charKey = type(env.key) == "string" and env.key or (isFn(NS.charKey) and NS.charKey()) or nil
  if key == "goal" then
    local G = NS.Goals
    if not (isTable(G) and isFn(G.has) and isFn(G.add) and isFn(G.remove)) then return false, "goals are not available" end
    local okH, has = pcall(G.has, id)
    local okC, done, why
    if okH and has then okC, done, why = pcall(G.remove, id) else okC, done, why = pcall(G.add, id) end
    if not okC then return false, tostring(done) end
    return done == true, why
  end
  if not (isTable(M) and isFn(M.setMark) and isFn(M.markOf)) then return false, "marks are not available" end
  local mark = M.markOf(id, env)
  local okC, done, why
  if key == "hide" then
    if mark == "done" then return false, "marked done: take the mark off first" end
    okC, done, why = pcall(M.setMark, id, (mark ~= "ignore") and "ignore" or nil, charKey)
  elseif key == "done" then
    if mark == "done" then
      okC, done, why = pcall(M.setMark, id, nil, charKey)
    else
      local B = NS.Box
      local can, whyNot = true, nil
      if isTable(B) and isFn(B.canMarkDone) then can, whyNot = B.canMarkDone(id, env) end
      if not can then return false, "not marked: " .. tostring(whyNot) end
      okC, done, why = pcall(M.setMark, id, "done", charKey)
    end
  else
    return false, "not a control: " .. tostring(key)
  end
  if not okC then return false, tostring(done) end
  return done == true, why
end

-- -> height (0 and hidden when there is nothing to show: a quest not held, another character's view)
function A:paint(questId, env, width)
  env = envNow(env)
  local held = type(questId) == "number" and env.mine ~= false and isTable(env.log) and env.log[questId] ~= nil
  self.width = tonumber(width) or self.width
  if not held then
    self.quest = nil
    call(self.frame, "Hide")
    self.view = { shown = false }
    return 0
  end
  self.quest = questId
  local K, C = Skin(), Skin().C
  local st = self.st
  -- Abandon
  st.abandon.enabled = gameOk() and isFn(NS.Game.abandon)
  st.abandon.why = st.abandon.enabled and "Abandon this quest. The game asks you to confirm first." or "Not available."
  -- Share
  local can = canShareFn()
  if can and isFn(NS.Game.share) then
    local ok, yes, why = pcall(can, questId)
    st.share.enabled = ok and yes == true
    st.share.why = (ok and why) or (st.share.enabled and "Share this quest with your party." or "Not available.")
  else
    st.share.enabled, st.share.why = false, "Not available."
  end
  -- Track / Stop tracking
  local on = isTable(env.tracked) and env.tracked[questId] == true
  st.track.on = on
  st.track.label = on and "Stop tracking" or "Track"
  st.track.enabled = gameOk() and isFn(NS.Game.track)
  if not st.track.enabled then st.track.why = "Not available."
  elseif env.trackSrc == "own" then
    st.track.why = "Candle's own list: shows this quest's places on Candle's map; the game's tracker is not changed."
  else
    st.track.why = on and "Stop showing this quest's places on the map and in the game's tracker."
      or "Show this quest's places on the map and in the game's tracker."
  end
  -- place: abandon at the left, share in the middle, track at the right (anchors only, no width estimated)
  local pad = Sheet.ACTION_PAD
  local f = self.frame
  for _, key in ipairs(Sheet.ACTION_KEYS) do
    local b = self.btn[key]
    K.setLabel(b, st[key].label)
    local s = K.state[b]
    if isTable(s) and isFn(s.paint) then s.paint() end
    call(b, "Show")
  end
  -- the height: the label's own height when the game gives it (the kit pads a label by 6 above and below)
  local s = K.state[self.btn.abandon]
  local okH, lh = false, nil
  if isTable(s) then okH, lh = call(s.fs, "GetStringHeight") end
  if not (okH and type(lh) == "number" and lh > 0) then lh = ceil((K.FACES.button[2] or 13) * 1.25) end
  local h = ceil(lh) + 12 + 2 * pad
  local order = Sheet.ACTION_KEYS
  if self.host.menu then
    order = { "track", "share", "abandon" }
    local row = ceil(lh) + 12
    for i, key in ipairs(order) do
      local b = self.btn[key]
      local fs = K.state[b].fs
      call(b, "ClearAllPoints")
      call(b, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, -(i - 1) * (row + 3))
      call(b, "SetSize", self.width, row)
      call(fs, "ClearAllPoints")
      call(fs, "SetPoint", "LEFT", b, "LEFT", 10, 0)
    end
    h = #order * (row + 3) - 3
  else
    K.place(self.btn.abandon, "TOPLEFT", f, "TOPLEFT", 0, -pad)
    K.place(self.btn.share, "TOP", f, "TOP", 0, -pad)
    K.place(self.btn.track, "TOPRIGHT", f, "TOPRIGHT", 0, -pad)
  end
  call(f, "SetHeight", h)
  call(f, "Show")
  local v = { shown = true, quest = questId, height = h, order = order, buttons = {},
    last = self.view and self.view.last or nil }
  for _, key in ipairs(Sheet.ACTION_KEYS) do
    v.buttons[key] = { label = st[key].label, enabled = st[key].enabled == true, why = st[key].why }
  end
  v.trackSrc = env.trackSrc
  self.view = v
  return h
end

-- (M1-236) the small face taken late. A page stacks its blocks by the heights of its wrapped texts and a foot bar is
-- as high as its label: both were read in the fall back's letters. So each lays itself out again with what it was
-- last given, when it is on the screen:
--   a page whose host hears nothing (no host.changed) paints again; one in a panel is the panel's to paint (it
--     needs the new height for its scroll bar: Panel.lua's own listener, or the window's full paint);
--   a foot bar that shows a quest paints again (it reads the game's answers, as every paint of it does). The
--     transient menu's bar (host.menu) is painted by its host each time the menu opens.
-- A page or bar never painted, or hidden, does nothing: its next paint measures everything anew.
do
  local K = Skin()
  local function onScreen(frame)
    local ok, vis = call(frame, "IsVisible")
    return not (ok and vis == false)
  end
  if isTable(K) and isFn(K.onSmallFace) then
    K.onSmallFace(function()
      for sh in pairs(Sheet.sheets) do
        local l = sh.last
        if l and not isFn(sh.host.changed) and onScreen(sh.content) then
          local ok, err = pcall(sh.paint, sh, l.blocks, l.W, l.env)
          if not ok and isFn(NS.caught) then NS.caught("the quest page (the small face taken late)", err) end
        end
      end
      for bar in pairs(Sheet.bars) do
        if type(bar.quest) == "number" and onScreen(bar.frame) then
          local ok, err = pcall(bar.paint, bar, bar.quest, nil, bar.width)
          if not ok and isFn(NS.caught) then NS.caught("the quest page's foot (the small face taken late)", err) end
        end
      end
    end)
  end
end
