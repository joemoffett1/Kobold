-- Kobold's Candle: suggestions under the hub's search box (slice S14, ticket M1-073, 2026-12-14; notes/hub-suggest.md).
-- DRAWING: the game only through type() checks and pcall, as the kit (Skin.lua) does. NOT SEEN IN GAME: nothing here
-- has been tried in the game.
--
-- While the player types in the hub's search box (on the map only), a small list hangs under the box: a few matches
-- of each kind (NPCs and monsters, Items, Quests, Places), each kind under a small capital label with its count, and
-- a last line "All results for ..." that does what Enter does. A row opens that thing. (hub-a-spec.md part 5,
-- acceptance line 58; the groups follow the Search screen: one kind "NPCs and monsters", 4b line 6.)
--
--   NS.HubSuggest.onText(text, user)   what the box's text became (NS.HubBar.onText hands it in; user = typed)
--   NS.HubSuggest.escape() -> true     the list was open and is now closed (the box keeps the keyboard). The bar's
--                                      Escape asks this first (a line for the merger: notes/hub-suggest.md)
--   NS.HubSuggest.close([why])         closes the list (the window's popup way)
--   NS.HubSuggest.press(line)          a row (or the last line) pressed: the player's act
--   NS.HubSuggest.shown() -> bool      NS.HubSuggest.frame() -> the list's frame | nil (nil until the hub's box is typed in)
--   NS.HubSuggest.lines(res, env, text) -> lines    the list as a model (logic: no game call)
--   NS.HubSuggest.settle([n])          tests and pictures: the search stepped to its end at once
--   NS.HubSuggest.view, .stats         what the last paint drew; the measures (tests, /candle view)
--
-- The rules this file keeps (CLAUDE.md, hard rules; the brief's points):
--   * THE KEYBOARD: the list never takes it. Nothing here calls SetFocus, EnableKeyboard or a key script of its own;
--     a paint never sets the box's text and never clears its focus. Only a row pressed (the player's act) gives the
--     keyboard back to the game. Escape with the list open closes the list first and leaves the box focused (through
--     the bar's own Escape, the merger's line); without that line Escape gives the keyboard back and the list goes with
--     it (the box losing the focus closes it).
--   * A POPUP: the list goes through NS.Window.popup(frame, onClose, "suggest") and nothing else; no strata is set.
--     The window's catcher sits one strata above the window, over the search box. The window's seam keeps the box
--     above it while the list shows (NS.Window.liftSearchBox(box, on), notes/hub.md 3.3.3), so a click in the box is
--     not "outside"; a click into the box with the list closed and 3 letters or more opens it again (its OnMouseDown).
--     Kept only for a window without the seam: the click closes the list as "outside", the close sees the pointer
--     over the box (IsMouseOver) and opens it again. Either way a click into the box keeps the text and the keyboard.
--   * A PRESS opens exactly what the row showed when the button went down, or nothing. A press on the list may
--     take the keyboard from the box on its way down (the likely cause of the dead rows seen in game 2026-12-14; the
--     client's part not confirmed): the list stays through that press (HubSuggest.focusLost). While a newer text's search
--     runs, the older text's rows stay dimmed and dead (they may not match the text typed now).
--   * SPEED: the search is SearchView's own (SV.start's job, its index, its step of SV.STEP_MS ms): one step a frame
--     from the list's OnUpdate, only while the list shows; a new key drops the old job; the rows shown before stay
--     until the new search is whole. The index, when not built yet, is built by SV.step a slice a frame the same way.
--     Nothing runs under SV.MIN letters (a quest's number typed runs at once, as in Search).
--   * ONLY WHAT IS IN FOREVER: the Search view's own rules, by being its search: the hidden lists and the junk rule in
--     its index, the other faction's quests left out and counted (Candle's own Search, not the Compendium's), a quest
--     "not in the game yet" found, greyed and labelled (SV.questRow); quests named Model.taggedName (SV.questRow);
--     a creature told apart by its level and zone.
--   * Never one text beside another by an estimated width: a row's detail is anchored to the row's right edge and the
--     name ends at the detail's own left edge. The matched letters are lit with colour codes in the same text.
--   * With the hub off nothing of this file exists: the box that hands text in is the hub's own, built only with the
--     hub on; the frame is made on the first letter typed there. Name no function `click` (noauto_test rule 6).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubSuggest = NS.HubSuggest or {}
NS.HubSuggest = HubSuggest

local type, ipairs, pairs, pcall, tostring, tonumber = type, ipairs, pairs, pcall, tostring, tonumber
local floor, max, min = math.floor, math.max, math.min
local find, lower, sub, upper = string.find, string.lower, string.sub, string.upper

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end
local function SV() return isTable(NS.SearchView) and NS.SearchView or nil end

-- How many: the plan names no number; these are ours (a few of each kind, as the mock-up's drop-down).
HubSuggest.PER = 3            -- rows of one kind at most
HubSuggest.MAX = 12           -- rows in all at most (the heads, notes and the last line aside)
-- the kinds, in the mock-up's order (KINDS: creatures, items, quests, people, places), creatures and people as one
-- (the Search screen's "NPCs and monsters"); each with the mock-up's dot colour (part 5)
HubSuggest.GROUPS = {
  { key = "people", title = "NPCs and monsters", dot = "hubRed" },
  { key = "items", title = "Items", dot = "hubPurple" },
  { key = "quests", title = "Quests", dot = "hubGold" },
  { key = "zones", title = "Places", dot = "hubBlue" },
}
-- the mock-up's sizes (part 5: 4 px under the box, at most 430 tall, 12 px in from the sides, a 9 px dot)
HubSuggest.SIZE = { gap = 4, maxH = 430, pad = 4, padX = 12, dot = 9, dotGap = 7, row = 24, head = 20, note = 22,
  all = 26, minW = 420, edge = 6 }
HubSuggest.WORDS = {
  searching = "Searching ...",
  building = "Getting the search ready ... %d%%",
  failed = "The search could not be made ready.",
  none = "Nothing called \"%s\"",
  all = "All results for \"%s\"",
  leftOut = "%s of the other faction left out.",
}
HubSuggest.SEP = " \194\183 "                    -- " · ", as the Search view's own lines

HubSuggest.view = { lines = {}, shown = false, text = nil, paints = 0, stale = false }
HubSuggest.stats = { keys = 0, jobs = 0, dropped = 0, slices = 0, indexSlices = 0, worstSlice = 0, worstKey = 0,
  lastRowsMs = nil, lastRowsFrames = nil, reopened = 0, closes = {}, presses = 0 }

local o = nil            -- the list: { frame, lines = pool, box, bar, ... } made on the first letter typed

---------------------------------------------------------------------------------------------------------------
-- The model (logic: no game call; SearchView's own words for each row)
---------------------------------------------------------------------------------------------------------------

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- the matched letters lit in the name (colour codes inside the same text: no width is estimated). Only a plain name
-- (no escape) and a plain text (ASCII), the first place it is found; else the name as it is.
local function hex(c) return string.format("ff%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5)) end
function HubSuggest.lit(name, folded, colour)
  name = tostring(name or "")
  if type(folded) ~= "string" or folded == "" or find(name, "|", 1, true) or find(folded, "[\128-\255]") then return name, false end
  local a, b = find(lower(name), folded, 1, true)
  if not a then return name, false end
  local c = colour or (isTable(K()) and K().C.hubGold) or { 1, 0.8, 0.3 }
  return sub(name, 1, a - 1) .. "|c" .. hex(c) .. sub(name, a, b) .. "|r" .. sub(name, b + 1), true
end

local function levelText(lo, hi)
  if not lo then return nil end
  if hi and hi ~= lo then return "levels " .. lo .. " to " .. hi end
  return "level " .. lo
end

-- one row of group g from a Search row r -> line
local function rowOf(g, r, env, folded)
  local S, SEP = SV(), HubSuggest.SEP
  local l = { kind = "row", group = g }
  if g == "quests" then
    local q = S.questRow(r.id, env)
    l.id, l.name, l.detail = r.id, q.name, q.right
    l.notInGame, l.grey = q.notInGame, q.notInGame ~= nil
  elseif g == "people" then
    l.id, l.name = r.id, r.name
    local parts = {}
    if type(r.rk) == "number" and r.rk > 0 then parts[#parts + 1] = "level " .. floor(r.rk) end
    local okP, pl = pcall(S.placeOf, r.id, env)
    if okP and isTable(pl) and pl.zone then parts[#parts + 1] = tostring(pl.zone) l.zone = pl.zoneKey end
    l.detail = #parts > 0 and table.concat(parts, SEP) or "creature"
  elseif g == "items" then
    l.id, l.name, l.quality = r.id, r.name, r.quality
    l.detail = (isTable(r.quests) and #r.quests > 0) and S.itemText(r, env) or "item"
  else
    local z = S.zoneRow(r, env)
    l.key, l.name = r.key, z.name
    local lv = levelText(z.lo, z.hi)
    l.detail = tostring(z.word or "zone") .. (lv and (SEP .. lv) or "")
  end
  l.text, l.lit = HubSuggest.lit(l.name, folded)
  return l
end

-- The list for a search's result (res, SearchView's), the text typed now and the env -> lines:
--   { kind = "head", group, title, n } | { kind = "row", group, id | key, name, text (lit), detail, grey, quality }
--   | { kind = "note", text, dim } | { kind = "all", text }
-- res nil: still searching (no rows of an older text to show).
function HubSuggest.lines(res, env, text)
  env = isTable(env) and env or {}
  local W = HubSuggest.WORDS
  local out = {}
  local typed = tostring(text or "")
  local allLine = { kind = "all", text = W.all:format(typed) }
  if not isTable(res) then
    out[1] = { kind = "note", text = W.searching, dim = true }
    out[2] = allLine
    return out
  end
  if res.building then
    local S = SV()
    local p = S and S.progress and S.progress[env.side == "H" and "H" or "A"] or 0
    out[1] = { kind = "note", text = W.building:format(floor((tonumber(p) or 0) * 100 + 0.5)), dim = true }
    out[2] = allLine
    return out
  end
  if res.failed then
    out[1] = { kind = "note", text = W.failed, dim = true }
    return out
  end
  local S = SV()
  local total = (S and isFn(S.total)) and S.total(res) or 0
  if total == 0 then
    out[1] = { kind = "note", text = W.none:format(tostring(res.text or typed)) }
    return out
  end
  local shown = 0
  for _, gdef in ipairs(HubSuggest.GROUPS) do
    local g = gdef.key
    local n = isTable(res.found) and tonumber(res.found[g]) or 0
    if n > 0 and shown < HubSuggest.MAX then
      out[#out + 1] = { kind = "head", group = g, title = gdef.title, n = n }
      local rows = S.rows(res, g, HubSuggest.PER)
      for i = 1, min(#rows, HubSuggest.PER) do
        if shown >= HubSuggest.MAX then break end
        local okR, l = pcall(rowOf, g, rows[i], env, res.folded)
        if okR and l then
          out[#out + 1] = l
          shown = shown + 1
        else
          caught("a suggestion row", l)
        end
      end
    end
  end
  if (tonumber(res.hidden) or 0) > 0 then
    out[#out + 1] = { kind = "note", text = W.leftOut:format(plural(res.hidden, "quest", "quests")), dim = true }
  end
  out[#out + 1] = allLine
  return out
end

-- the height of each kind of line
local function heightOf(l)
  local Z = HubSuggest.SIZE
  if l.kind == "head" then return Z.head elseif l.kind == "note" then return Z.note elseif l.kind == "all" then return Z.all end
  return Z.row
end
HubSuggest.heightOf = heightOf

-- the lines cut to a height: rows go from the kind that has the most, a kind's head with its last row; the last
-- line and the notes stay -> lines, height
function HubSuggest.fit(lines, room)
  local Z = HubSuggest.SIZE
  local function total(ls) local h = 2 * Z.pad for _, l in ipairs(ls) do h = h + heightOf(l) end return h end
  local h = total(lines)
  local guard = 0
  while h > room and guard < 64 do
    guard = guard + 1
    local count, lastOf = {}, {}
    for i, l in ipairs(lines) do
      if l.kind == "row" then count[l.group] = (count[l.group] or 0) + 1 lastOf[l.group] = i end
    end
    local best, bn = nil, 0
    for g, n in pairs(count) do if n > bn or (n == bn and best and g > best) then best, bn = g, n end end
    if not best then break end
    local cut = {}
    for i, l in ipairs(lines) do
      local drop = (i == lastOf[best]) or (bn == 1 and l.kind == "head" and l.group == best)
      if not drop then cut[#cut + 1] = l end
    end
    lines = cut
    h = total(lines)
  end
  return lines, h
end

---------------------------------------------------------------------------------------------------------------
-- The search: SearchView's job, a step a frame
---------------------------------------------------------------------------------------------------------------

local function clock()
  local S = SV()
  if S and isFn(S.realClock) then local ok, t = pcall(S.realClock) if ok and type(t) == "number" then return t end end
  return os.clock() * 1000
end

local function hubHost() local H = NS.Hub return isTable(H) and isFn(H.host) and H.host() or nil end
local function envNow()
  local h = hubHost()
  if isTable(h) and isFn(h.env) then local ok, e = pcall(h.env) if ok and isTable(e) then return e end end
  if isFn(NS.env) then local ok, e = pcall(NS.env) if ok and isTable(e) then return e end end
  return {}
end
local function onTheMap()
  local H = NS.Hub
  if not (isTable(H) and isFn(H.on) and H.on()) then return false end
  local ok, w = pcall(H.where)
  return ok and w == "hub"
end
local function boxFocused()
  if not (o and o.box) then return false end
  local ok, has = call(o.box, "HasFocus")
  return ok and has == true
end
local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local paint, showList, tickOn, tickOff

-- a new search for the text typed now (the old one is dropped: never stepped again)
local function startSearch(text)
  local S = SV()
  if o.job and not o.job.done then HubSuggest.stats.dropped = HubSuggest.stats.dropped + 1 end
  o.job, o.building = nil, false
  local env = envNow()
  o.env = env
  local ok, job = pcall(S.start, text, env)
  if not ok or not isTable(job) then caught("the suggestions' search", job) return end
  HubSuggest.stats.jobs = HubSuggest.stats.jobs + 1
  if job.res.building then
    o.building = true
    o.res = job.res
    o.resText = text
    return
  end
  o.job = job
  if job.done then o.res, o.resText = job.res, text end
end

-- one bounded piece of work a frame: the index a slice, else the search a step
local function work()
  if not o then return false end
  local S = SV()
  local t0 = clock()
  local more = false
  if o.building then
    local side = (o.env and o.env.side == "H") and "H" or "A"
    local ok, done, frac = pcall(S.step, side)
    HubSuggest.stats.indexSlices = HubSuggest.stats.indexSlices + 1
    local ims = clock() - t0
    if ims > (HubSuggest.stats.worstIndexSlice or 0) then HubSuggest.stats.worstIndexSlice = ims HubSuggest.stats.worstIndexAt = HubSuggest.stats.indexSlices end
    -- the first slice adopts SearchView's ready-made list whole (SV.adopt, its own one-time work): measured apart
    if HubSuggest.stats.indexSlices > 1 and ims > (HubSuggest.stats.worstIndexLater or 0) then HubSuggest.stats.worstIndexLater = ims end
    if not ok then
      caught("the suggestions' index", done)
      o.building = false
      o.res = { failed = true, text = o.text }
    else
      if isTable(S.progress) then S.progress[side] = frac end
      if done then
        if isTable(S.progress) then S.progress[side] = 1 end
        startSearch(o.text)
      end
      more = true
    end
  elseif o.job and not o.job.done then
    local ok, done = pcall(o.job.step, o.job)
    HubSuggest.stats.slices = HubSuggest.stats.slices + 1
    if not ok then
      caught("the suggestions' search", done)
      o.job = nil
    elseif done then
      o.res, o.resText = o.job.res, o.text
    end
    more = true
  end
  local ms = clock() - t0
  if ms > HubSuggest.stats.worstSlice then HubSuggest.stats.worstSlice = ms end
  o.workMs = (o.workMs or 0) + ms
  return more
end

local function settled() return o and not o.building and (o.job == nil or o.job.done) end

-- the list's OnUpdate: work only while the list shows; a repaint when the search is whole
local function tick()
  if not (o and HubSuggest.shown()) then tickOff() return end
  if o.endOnTick then o.endOnTick = nil HubSuggest.pressEnded() if not HubSuggest.shown() then return end end
  o.frames = (o.frames or 0) + 1
  local wasText = o.resText
  local t0 = clock()
  work()
  local function measure()                     -- the frame's whole share: the work and the paint
    local ms = clock() - t0
    if ms > HubSuggest.stats.worstSlice then HubSuggest.stats.worstSlice = ms end
  end
  if settled() then
    tickOff()
    local tp = clock()
    paint()
    o.workMs = (o.workMs or 0) + (clock() - tp)        -- the paint counts in the key's time too
    measure()
    if o.resText == o.text and o.keyAt then
      HubSuggest.stats.lastRowsMs = o.workMs or 0
      HubSuggest.stats.lastRowsFrames = o.frames
      if (o.workMs or 0) > HubSuggest.stats.worstKey then HubSuggest.stats.worstKey = o.workMs or 0 end
      o.keyAt = nil
    end
  else
    if o.building or wasText ~= o.resText then paint() end
    measure()
  end
end
function tickOn() if o and o.frame then call(o.frame, "SetScript", "OnUpdate", function() tick() end) o.ticking = true end end
function tickOff() if o and o.frame and o.ticking then call(o.frame, "SetScript", "OnUpdate", nil) o.ticking = false end end

---------------------------------------------------------------------------------------------------------------
-- The drawing
---------------------------------------------------------------------------------------------------------------

local function colourOf(key) local C = K().C return C[key] or C.hubText end
HubSuggest.DOT = "Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga"   -- our white disc (Skin's), tinted: the mock-up's round dot

-- a line's own key: the pool is keyed by it (the wave-2 rule), and a press acts only on the line it went down on
local function keyOf(l)
  if not isTable(l) then return nil end
  if l.kind == "row" then return "row:" .. tostring(l.group) .. ":" .. tostring(l.id or l.key) end
  if l.kind == "head" then return "head:" .. tostring(l.group) end
  if l.kind == "all" then return "all" end
  return "note:" .. tostring(l.text)
end
HubSuggest.keyOf = keyOf

local function newLine()
  local Sk, C, Z = K(), K().C, HubSuggest.SIZE
  local b = CreateFrame("Button", nil, o.frame)
  local p = { b = b }
  p.bg = Sk.rect(b, C.hubPanel2, "BACKGROUND")           -- the hover: a BACKGROUND fill shown on enter (not HIGHLIGHT)
  call(p.bg, "SetAllPoints", b)
  call(p.bg, "Hide")
  p.dot = b:CreateTexture(nil, "ARTWORK")
  call(p.dot, "SetTexture", HubSuggest.DOT)
  call(p.dot, "SetSize", Z.dot, Z.dot)
  call(p.dot, "SetPoint", "LEFT", b, "LEFT", Z.padX, 0)
  p.name = Sk.text(b, "body", C.hubText)
  p.detail = Sk.text(b, "pgSub", C.hubDim)
  call(p.detail, "SetJustifyH", "RIGHT")
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  -- a press opens exactly what the row showed when the button went down, or nothing (review S14 MF2: a repaint
  -- between the press and the release must never open another thing)
  call(b, "SetScript", "OnMouseDown", function(_, btn)
    p.down = p.live and keyOf(p.line) or nil
    HubSuggest.seen.down = tostring(btn) .. " on " .. tostring(keyOf(p.line)) .. (p.live and "" or " (dead)")
    HubSuggest.seen.up, HubSuggest.seen.click = "none", "none"
  end)
  -- the release (on this row, wherever the pointer is now): once the click has had its turn, a press that opened
  -- nothing and took the keyboard closes the list (review SS1: a press dragged off a row, a right-button press)
  call(b, "SetScript", "OnMouseUp", function(_, btn)
    HubSuggest.seen.up = tostring(btn)
    HubSuggest.afterPress()
  end)
  call(b, "SetScript", "OnClick", function()
    local down = p.down
    p.down = nil
    if not (down and p.live and p.line and keyOf(p.line) == down) then
      HubSuggest.stats.ignored = (HubSuggest.stats.ignored or 0) + 1
      HubSuggest.seen.click = "ignored (not what went down)"
      HubSuggest.pressEnded()
      return
    end
    HubSuggest.seen.click = "acted on " .. tostring(down)
    HubSuggest.press(p.line)
  end)
  call(b, "SetScript", "OnEnter", function() if p.live then call(p.bg, "Show") end end)
  call(b, "SetScript", "OnLeave", function() call(p.bg, "Hide") end)
  o.pool[#o.pool + 1] = p
  return p
end

-- live: the line can be pressed (a row of the text typed now, or the last line). stale rows (an older text's, while
-- the new search runs) are dimmed and dead: they may not match what is typed now, and a press on them could only open
-- something the player no longer asked for.
local function paintLine(p, l, y, w, live)
  local Sk, C, Z = K(), K().C, HubSuggest.SIZE
  if p.line ~= l and keyOf(p.line) ~= keyOf(l) then p.down = nil end
  p.line, p.key, p.live = l, keyOf(l), live
  local h = heightOf(l)
  call(p.b, "ClearAllPoints")
  call(p.b, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 1, -y)
  call(p.b, "SetPoint", "TOPRIGHT", o.frame, "TOPRIGHT", -1, -y)
  call(p.b, "SetHeight", h)
  call(p.bg, "Hide")
  call(p.name, "ClearAllPoints")
  call(p.detail, "ClearAllPoints")
  call(p.name, "SetWidth", 0)
  call(p.b, "EnableMouse", live)
  call(p.b, "SetAlpha", (l.kind == "row" and not live) and 0.45 or 1)
  if l.kind == "row" then
    local gdef
    for _, g in ipairs(HubSuggest.GROUPS) do if g.key == l.group then gdef = g end end
    local dc = colourOf(gdef and gdef.dot or "hubGold")
    call(p.dot, "SetVertexColor", dc[1], dc[2], dc[3], l.grey and 0.45 or 1)
    call(p.dot, "Show")
    Sk.font(p.name, "body")
    if l.grey then Sk.ink(p.name, C.hubFaint)
    elseif l.group == "items" and type(l.quality) == "number" and isFn(Sk.qualityColour) then
      local r, g, b = Sk.qualityColour(l.quality)
      call(p.name, "SetTextColor", r, g, b, 1)
    else Sk.ink(p.name, C.hubText) end
    call(p.name, "SetText", l.text or l.name or "")
    call(p.detail, "SetText", l.detail or "")
    call(p.detail, "Show")
    call(p.name, "SetPoint", "LEFT", p.dot, "RIGHT", Z.dotGap, 0)
    -- the name keeps its own width (the client's measure), never more than NAME_SHARE of the row; the detail lies
    -- between the name's right edge and the row's right edge, so it is cut, never the name squeezed to nothing
    -- (the client's own measure only: with no measure the name keeps its own size, width 0, never an estimate)
    if type(w) == "number" and w > 0 and isFn(Sk.textWidth) then
      local cap = floor((w - 2 - 2 * Z.padX - Z.dot - Z.dotGap) * HubSuggest.NAME_SHARE)
      local okW, nw, how = pcall(Sk.textWidth, p.name, "body")
      if okW and how == "client" and type(nw) == "number" and nw > cap then call(p.name, "SetWidth", max(1, cap)) end
    end
    call(p.detail, "SetPoint", "LEFT", p.name, "RIGHT", 10, 0)
    call(p.detail, "SetPoint", "RIGHT", p.b, "RIGHT", -Z.padX, 0)
  elseif l.kind == "head" then
    call(p.dot, "Hide")
    call(p.detail, "Hide")
    Sk.font(p.name, "pgLabel", 11)
    Sk.ink(p.name, C.hubDim)
    call(p.name, "SetText", upper(tostring(l.title)) .. "  " .. tostring(l.n))
    call(p.name, "SetPoint", "LEFT", p.b, "LEFT", Z.padX, -2)
    call(p.name, "SetPoint", "RIGHT", p.b, "RIGHT", -Z.padX, -2)
  else
    call(p.dot, "Hide")
    call(p.detail, "Hide")
    Sk.font(p.name, l.kind == "all" and "body" or "pgBody")
    Sk.ink(p.name, l.kind == "all" and C.hubGold or (l.dim and C.hubDim or C.hubText))
    call(p.name, "SetText", l.text or "")
    call(p.name, "SetPoint", "LEFT", p.b, "LEFT", Z.padX, 0)
    call(p.name, "SetPoint", "RIGHT", p.b, "RIGHT", -Z.padX, 0)
  end
  call(p.b, "Show")
  return h
end
HubSuggest.NAME_SHARE = 0.62

-- the room under the box: down to the window's bottom edge (less a margin), never past SIZE.maxH; the width: the
-- box's, at least SIZE.minW, never past the window's right edge
local function room()
  local Z = HubSuggest.SIZE
  local W = NS.Window
  local wf = isTable(W) and isFn(W.frame) and W.frame() or nil
  local h, w = Z.maxH, nil
  local okBW, bw = call(o.box, "GetWidth")
  if okBW and type(bw) == "number" and bw > 0 then w = bw end
  local okB, bb = call(o.box, "GetBottom")
  local okW, wb = call(wf, "GetBottom")
  if okB and okW and type(bb) == "number" and type(wb) == "number" and bb > wb then
    h = min(h, floor(bb - wb - Z.gap - Z.edge))
  else
    local okH, wh = call(wf, "GetHeight")
    local H = NS.Hub
    local bar = isTable(H) and isTable(H.SIZE) and H.SIZE.bar or 52
    if okH and type(wh) == "number" and wh > 0 then h = min(h, floor(wh - bar - Z.gap - Z.edge)) end
  end
  if w then
    w = max(w, Z.minW)
    local okL, bl = call(o.box, "GetLeft")
    local okR, wr = call(wf, "GetRight")
    if okL and okR and type(bl) == "number" and type(wr) == "number" and wr > bl then w = min(w, floor(wr - bl - Z.edge)) end
  end
  return h, w
end

function paint()
  if not (o and o.frame) then return end
  local Z = HubSuggest.SIZE
  local res = (o.resText ~= nil) and o.res or nil
  if o.res and o.res.building then res = o.res end
  local lines = HubSuggest.lines(res, o.env, o.text)
  -- an older text's rows stay, dimmed and dead, until the new search is whole: the last line names the text now
  local stale = o.resText ~= nil and o.resText ~= o.text and not (o.res and o.res.building)
  local maxH, w = room()
  lines = HubSuggest.fit(lines, maxH)
  -- the pool keyed by each line's own key: a line kept from the last paint keeps its button
  local byKey, used, free = {}, {}, {}
  for _, p in ipairs(o.pool) do if p.key and p.b then byKey[p.key] = byKey[p.key] or p end end
  local pick = {}
  for i, l in ipairs(lines) do
    local p = byKey[keyOf(l)]
    if p and not used[p] then pick[i] = p used[p] = true end
  end
  for _, p in ipairs(o.pool) do if not used[p] then free[#free + 1] = p end end
  local y = Z.pad
  local okL, lv = call(o.frame, "GetFrameLevel")
  for i, l in ipairs(lines) do
    local p = pick[i]
    if not p then p = table.remove(free, 1) or newLine() end
    local live = (l.kind == "all") or (l.kind == "row" and not stale)
    y = y + paintLine(p, l, y, w, live)
    -- each row a level above the list's own (the popup rule)
    if okL and type(lv) == "number" then call(p.b, "SetFrameLevel", lv + 1) end
    used[p] = true
  end
  for _, p in ipairs(free) do
    if not used[p] then p.line, p.key, p.live, p.down = nil, nil, false, nil call(p.b, "Hide") end
  end
  call(o.frame, "SetHeight", y + Z.pad)
  if w then call(o.frame, "SetWidth", w) end
  local v = HubSuggest.view
  v.lines, v.text, v.height, v.width = lines, o.text, y + Z.pad, w
  v.stale = stale
  v.paints = v.paints + 1
end

-- the shown button of a line (tests): the pool entry whose line is l (by key)
function HubSuggest.buttonOf(l)
  if not (o and o.pool) then return nil end
  local k = keyOf(l)
  for _, p in ipairs(o.pool) do if p.key == k and p.line then return p.b, p end end
  return nil
end

local function build()
  local Sk, C, Z = K(), K().C, HubSuggest.SIZE
  local W = NS.Window
  local parent = (isTable(W) and isFn(W.frame) and W.frame()) or UIParent
  local f = CreateFrame("Frame", nil, parent)
  o.frame = f
  o.pool = {}
  call(f, "Hide")
  call(f, "SetSize", Z.minW, 60)
  call(f, "EnableMouse", true)                      -- a click on the list's own ground is not "outside"
  -- a press on the ground (or on a dimmed row, which takes no mouse) ends here: the box lost the keyboard to it
  call(f, "SetScript", "OnMouseUp", function() HubSuggest.pressEnded() end)
  o.bg = Sk.rect(f, C.hubWin, "BACKGROUND")
  call(o.bg, "SetAllPoints", f)
  o.edge = Sk.edge(f, C.hubGold)
  -- under the box, its left edge on the box's (hub-a-spec.md part 5: 4 px gap)
  call(f, "SetPoint", "TOPLEFT", o.box, "BOTTOMLEFT", 0, -Z.gap)
end

-- THE WINDOW'S SEAM (review S11 must-fix 4; notes/hub.md 3.3.3): NS.Window.liftSearchBox(box, on), the bar's search
-- box kept above the catcher while the list shows, following Win.restrata (the window's own state: W.view.boxLifted).
-- No strata is set here.
HubSuggest.LIFT = "liftSearchBox"
function HubSuggest.hasSeam()
  local W = NS.Window
  return isTable(W) and isFn(W[HubSuggest.LIFT]) or false
end
local function lift(on)
  local W = NS.Window
  local fn = isTable(W) and W[HubSuggest.LIFT] or nil
  if not (isFn(fn) and o and o.box) then return false end
  local ok, err = pcall(fn, o.box, on == true)
  if not ok then caught("the window's seam for the search box", err) return false end
  HubSuggest.view.lifted = on == true
  return true
end
HubSuggest.lift = lift

-- the list's own close (any way the window closes it): the work stops; a click on the box itself opens it again
local function onClose(why)
  HubSuggest.stats.closes[tostring(why)] = (HubSuggest.stats.closes[tostring(why)] or 0) + 1
  HubSuggest.view.shown = false
  o.lostOnPress = nil
  tickOff()
  -- the fallback for a window without the seam (the box under the catcher): a click on the box closes the list as
  -- "outside"; the pointer over the box opens it again. With the seam the box is above the catcher and a click on it
  -- is never "outside": the box's own OnMouseDown (boxPressed) opens a closed list instead.
  if why == "outside" and not HubSuggest.hasSeam() and boxFocused() and o.text and o.reopen ~= false then
    local okM, over = call(o.box, "IsMouseOver")
    if okM and over == true then
      HubSuggest.stats.reopened = HubSuggest.stats.reopened + 1
      showList()                                       -- queued by the window: opened once this close is over
      return                                           -- (the box stays lifted: the list comes straight back)
    end
  end
  lift(false)
  o.job, o.building = nil, false
end

function showList()
  local W = NS.Window
  if not (isTable(W) and isFn(W.popup)) then return false end
  local cur = isFn(W.popupShown) and W.popupShown() or nil
  local ok, why = W.popup(o.frame, onClose, "suggest")
  if ok then
    HubSuggest.view.shown = true
    if why ~= "queued" then lift(true) end
    if cur ~= o.frame then paint() end
    if not settled() then tickOn() end
  end
  return ok, why
end

-- the box's focus and the state's news close the list (once per box: the hooks stay with the box)
local function attach()
  local B = NS.HubBar
  local bar = isTable(B) and isFn(B.built) and B.built() or nil
  local box = isTable(bar) and bar.box or nil
  if not box then return false end
  o = o or {}
  if o.box == box then return true end
  o.box, o.bar = box, bar
  if not o.frame then build() else call(o.frame, "ClearAllPoints") call(o.frame, "SetPoint", "TOPLEFT", box, "BOTTOMLEFT", 0, -HubSuggest.SIZE.gap) end
  if isFn(box.HookScript) then
    pcall(box.HookScript, box, "OnEditFocusLost", function() HubSuggest.focusLost() end)
    pcall(box.HookScript, box, "OnEditFocusGained", function() if o then o.lostOnPress = nil end end)
    pcall(box.HookScript, box, "OnMouseDown", function() HubSuggest.boxPressed() end)
  end
  local h = hubHost()
  local st = isTable(h) and h.state or nil
  if isTable(st) and isFn(st.listen) and not o.listening then
    o.listening = true
    st:listen(function(sc) if isTable(sc) and (sc.map or sc.view) and HubSuggest.shown() then HubSuggest.close("zone") end end)
  end
  return true
end
HubSuggest.attach = attach

---------------------------------------------------------------------------------------------------------------
-- The calls
---------------------------------------------------------------------------------------------------------------

function HubSuggest.frame() return o and o.frame or nil end
function HubSuggest.built() return o end

function HubSuggest.shown()
  if not (o and o.frame) then return false end
  local W = NS.Window
  return isTable(W) and isFn(W.popupShown) and W.popupShown() == o.frame or false
end

function HubSuggest.close(why)
  if not (o and o.frame) then return false end
  o.reopen = false
  o.lostOnPress = nil
  local W = NS.Window
  local done = false
  if HubSuggest.shown() then done = W.popupClose(o.frame, why or "asked") end
  o.reopen = nil
  tickOff()
  o.job, o.building = nil, false
  HubSuggest.view.shown = false
  return done
end

-- A click into the box (its own OnMouseDown, hooked): with 3 letters or more and no list shown, the list opens again
-- (hub-a-spec.md part 5). Nothing here takes the keyboard: the click itself gives the box the focus (the game's).
-- Only with the window's seam (without it the box is under the catcher and the close above does the same).
function HubSuggest.boxPressed()
  if not (o and o.box and o.frame) or HubSuggest.shown() or not HubSuggest.hasSeam() then return false end
  if not onTheMap() then return false end
  local okT, t = call(o.box, "GetText")
  local clean = trim(okT and t or "")
  local S = SV()
  if not S then return false end
  local folded = isFn(S.fold) and S.fold(clean) or lower(clean)
  if #folded < (S.MIN or 3) and not tonumber(clean) then return false end
  o.text = clean
  if o.resText ~= clean or not settled() then
    o.keyAt, o.frames, o.workMs = clock(), 0, 0
    startSearch(clean)
  end
  local ok = showList()
  if ok then HubSuggest.stats.reopened = HubSuggest.stats.reopened + 1 end
  return ok and true or false
end

-- The box lost the keyboard. Seen in game 2026-12-14: "clicking on an item from this search does nothing". The cause
-- found in the code (the client's part ASSUMED, not yet confirmed in game): the press on a row takes the keyboard from
-- the box on the way DOWN (the client's own act on a press elsewhere), and closing the list here
-- hid the row before the button came up, so its OnClick never fired. A loss while a mouse button is held over the
-- list is that press: the list stays until the press ends (a row's click closes it as it opens its thing; a press that
-- opens nothing closes it then, the box no longer having the keyboard). Any other loss (Enter, Escape, a click
-- elsewhere) closes it at once, as before.
HubSuggest.seen = { down = "none", up = "none", click = "none", lost = "none" }
local function held()
  local down = rawget(_G, "IsMouseButtonDown")
  if not isFn(down) then return false, "no IsMouseButtonDown" end
  for _, a in ipairs({ false, "LeftButton", "RightButton" }) do
    local okD, h
    if a then okD, h = pcall(down, a) else okD, h = pcall(down) end
    if okD and h then return true, "held" end
  end
  return false, "not held"
end
local function pressOnList()
  if not (o and o.frame and HubSuggest.shown()) then return false, "list not shown" end
  local okO, over = call(o.frame, "IsMouseOver")
  if not (okO and over == true) then return false, "pointer not over the list" end
  return held()
end
HubSuggest.pressOnList = pressOnList
function HubSuggest.focusLost()
  local yes, why = pressOnList()
  HubSuggest.seen.lost = yes and "on a press over the list: kept open" or ("closed (" .. tostring(why) .. ")")
  if yes then
    o.lostOnPress = true
    HubSuggest.stats.lostOnPress = (HubSuggest.stats.lostOnPress or 0) + 1
    return
  end
  HubSuggest.close("focus")
end
-- a press on the list that opened nothing ended: the keyboard went with it, so the list goes too
local function pressEnded()
  if o and o.lostOnPress and not boxFocused() then o.lostOnPress = nil HubSuggest.close("focus") end
end
HubSuggest.pressEnded = pressEnded
-- a row's release: pressEnded once the click has had its turn (the next frame; the game runs OnClick after
-- OnMouseUp). Without a timer, the list's next OnUpdate does it; the list is never left open with nothing to close it.
function HubSuggest.afterPress()
  if not (o and o.lostOnPress) then return end
  local CT = rawget(_G, "C_Timer")
  if isTable(CT) and isFn(CT.After) and pcall(CT.After, 0, pressEnded) then return end
  o.endOnTick = true
  tickOn()
end

-- Escape, asked by the bar's own Escape first: the list open -> closed, and the box keeps the keyboard
function HubSuggest.escape()
  if not HubSuggest.shown() then return false end
  HubSuggest.close("escape")
  return true
end

-- What the box holds now (NS.HubBar.onText): typed by the player -> the list follows; set by the addon -> nothing
function HubSuggest.onText(text, user)
  if user ~= true then return end
  if not onTheMap() then if o then HubSuggest.close("not on the map") end return end
  if not attach() then return end
  if not boxFocused() then return end
  local t0 = clock()
  HubSuggest.stats.keys = HubSuggest.stats.keys + 1
  local S = SV()
  local clean = trim(text)
  local folded = (S and isFn(S.fold)) and S.fold(clean) or lower(clean)
  local minLetters = S and S.MIN or 3
  if clean == o.text and (HubSuggest.shown() or #folded < minLetters) then return end
  o.text = clean
  if not S or (#folded < minLetters and not tonumber(clean)) then
    HubSuggest.close("short")
    o.res, o.resText = nil, nil
    return
  end
  o.keyAt, o.frames, o.workMs = t0, 0, 0
  startSearch(clean)
  if not HubSuggest.shown() then showList() else paint() end
  if HubSuggest.shown() and not settled() then tickOn() end
  if settled() and o.keyAt then
    HubSuggest.stats.lastRowsMs, HubSuggest.stats.lastRowsFrames = 0, 0
    o.keyAt = nil
  end
  local ms = clock() - t0
  if o.keyAt then o.workMs = (o.workMs or 0) + ms end            -- the key's own handler counts in its time
  if ms > HubSuggest.stats.worstSlice then HubSuggest.stats.worstSlice = ms end
end

-- A line pressed (the player's act): a quest opens beside the map (the hub's own way for a quest row: notes/hub.md);
-- a creature, an item, a place its Compendium page (Hub.go); the last line does what Enter does. The keyboard goes back
-- to the game first (the player chose).
function HubSuggest.press(l)
  if not (isTable(l) and o) then return false end
  HubSuggest.stats.presses = HubSuggest.stats.presses + 1
  local S, H = SV(), NS.Hub
  if l.kind == "all" then
    local fn = o.box and isFn(o.box.GetScript) and o.box:GetScript("OnEnterPressed") or nil
    HubSuggest.close("all results")
    if isFn(fn) then
      local ok, err = pcall(fn, o.box)
      if not ok then caught("the suggestions' last line", err) end
    end
    HubSuggest.view.pressed = "all"
    return true
  end
  if l.kind ~= "row" then return false end
  HubSuggest.close("pressed")
  call(o.box, "ClearFocus")
  local h = hubHost()
  local done = false
  if l.group == "quests" then
    local st = isTable(h) and h.state or nil
    if isTable(st) and isFn(st.openQuest) then done = pcall(st.openQuest, st, l.id) end
  elseif l.group == "people" or l.group == "items" then
    local kind = S and S.WIKI_KIND and S.WIKI_KIND[l.group]
    if kind and S.hasWiki(l.group) and isTable(H) and isFn(H.go) then done = H.go(kind, l.id) == true end
  elseif l.group == "zones" then
    local kind, id
    if S and isFn(S.zonePage) then kind, id = S.zonePage(l.key) end
    if kind and isTable(H) and isFn(H.go) then done = H.go(kind, id) == true end
    if not done and isTable(h) and isFn(h.openZone) then done = h.openZone(l.key) == true end
  end
  HubSuggest.view.pressed = tostring(l.group) .. " " .. tostring(l.id or l.key)
  return done
end

-- What the owner can read in game if a click on a row still does nothing (plain text, reads only): the list shown,
-- the box's keyboard, the rows live, and what the last press met (down, up, click, the keyboard lost).
function HubSuggest.debug()
  local s, v, n = HubSuggest.stats, HubSuggest.seen, 0
  local live, rows = 0, 0
  if o and o.pool then
    for _, p in ipairs(o.pool) do
      if p.line and p.line.kind == "row" then rows = rows + 1 if p.live then live = live + 1 end end
    end
  end
  local okH = held()
  n = rawget(_G, "IsMouseButtonDown") and "yes" or "NO"
  return ("suggestions: list shown %s, box has the keyboard %s, rows live %d of %d; last press: down %s, up %s, click %s;"
    .. " keyboard lost: %s; kept open on a press %d, presses acted %d, ignored %d, closed by focus %d;"
    .. " IsMouseButtonDown there %s (held now %s)")
    :format(HubSuggest.shown() and "YES" or "no", boxFocused() and "YES" or "no", live, rows, v.down, v.up, v.click,
      v.lost, s.lostOnPress or 0, s.presses or 0, s.ignored or 0, s.closes.focus or 0, n, okH and "yes" or "no")
end

-- tests and pictures: the search stepped to its end now (n steps at most), then painted
function HubSuggest.settle(n)
  if not o then return false end
  local guard = 0
  while not settled() and guard < (n or 100000) do work() guard = guard + 1 end
  if settled() then tickOff() o.keyAt = nil end
  if HubSuggest.shown() then paint() end
  return settled()
end

---------------------------------------------------------------------------------------------------------------
-- What is typed in the hub's box comes here (registered at load: it only stores the function; the box exists only
-- while the hub is on)
---------------------------------------------------------------------------------------------------------------

do
  local B = NS.HubBar
  if isTable(B) and isFn(B.onText) then
    B.onText(function(text, user) HubSuggest.onText(text, user) end)
  end
end
