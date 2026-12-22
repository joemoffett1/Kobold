-- Kobold's Candle: the panel (notes/window.md section 11): the zone's title, count and chip, its quests as cards in
-- sections, and the quest box on parchment with Back and More details. A component any parent frame can hold:
-- Candle's window holds one as its right column; the next work item (D1) puts another on the game's map window.
-- Split out of Window.lua on 2026-11-19 (W1, the review's seams 2 and 4); the drawing is unchanged.
--
--   Panel.create(parent, opts) -> panel     opts = {
--       state  = a State (State.lua); a new one when nil. Each panel shows ITS state: two panels never share one
--                unless the host passes the same table on purpose.
--       env    = fn() -> env (default: Box.env, else NS.env)
--       search = true: a search box of its own across the top (a host with its own search box passes false and
--                makes one with Panel.searchBox)
--       driven = true: the host repaints the panel (panel:Paint(scopes)) when the state signals; otherwise the
--                panel listens to its state and repaints itself
--       divider = false: no 1 px line down its left edge }
--                (opts.hide, the sections a host left out, went with the panel on the game's map window: review MT16 e)
--   panel.frame                 the panel's frame, a child of parent: the HOST anchors it (and sizes it)
--   panel:Layout(w, h)          the size the host gave it; the panel never reads its own size from the game
--   panel:Paint(scopes [, env]) repaints what the scopes name (State.lua: list, listPlace, box, boxScroll ...); nil =
--                               everything
--   panel:Items()               the list as last built: items, info (the host's key line reads it)
--   panel.view                  what the last paints drew (the tests read it): items, info, head, rows, heads,
--                               listTotal, box, boxTotal, boxMark, steps, objectives, open
--   panel.counts                listBuild, listPlace, boxBuild (Box.boxBlocks asked), boxLayout (the cached blocks
--                               laid out again: a new size), boxPaint (every paint of the box, a wheel notch included)
--                               (review R7, WN12 d: what each change cost)
--   Panel.items(state, env)     the list as drawn, without frames: { { kind = head | group | row | note, ... } }, info
--   Panel.sayOnce(text)         prints a line once a session (a panel that paints itself reports its errors with it)
--   Panel.rowLine(row, env, under), Panel.playerAt(zoneKey, env), Panel.trackColour(row, env, zoneKey)
--                               the list read like a quest log (LIST2, notes/view.md 11): a row's second line (what is
--                               left to do, or the level alone under its hand-in place's header), where the character
--                               stands on the zone's map (areas nearest first), a tracked row's strip colour
--                               (NS.Marks.colourOf, gold without it); a row is lit while state.hover is its quest
--   Panel.searchBox(parent, state [, opts]) -> { box, hint, sync }   a search box bound to a state (waits FIND_WAIT)
--   Panel.questTip(row, env)    the lines of a row's tooltip
--   LIST3 (wave C, notes/view.md 12): the list as a quest log reads
--   Panel.rowSize() / Panel.row() / Panel.setRowSize(size)   "compact" | "normal" (default) | "roomy": settings.rowSize
--                               through NS.rdEnum; compact and normal are one line (name, a dim second half, level and
--                               XP at the right), roomy the two-line card; a new size rebuilds every panel's list
--   Panel.halfOf(row, line), Panel.levelText(row), Panel.xpText(row), Panel.chainWords(chain)   a one-line row's parts
--   Panel.goalRows(state, env), Panel.goalLine(summary, row, env, zoneKey)   the Goals section (NS.Goals), first
--   Panel.setSpec(state, spec), Panel.specOf(state), Panel.specText(state, env), Panel.judge(spec, ids, env)
--                               the filter bar's spec (FILTERS' NS.Filters.create in the head when it exists): the list
--                               keeps what Query keeps of its quests
--   Panel.logCount(env), Panel.tracked(row, env), Panel.rowClick(state, row, env, shift), Panel.groups(rows)
--                               the log count, a row's tracked state, a row's click (shift = track), the elsewhere
--                               zone groups (LIST, 2026-11-19, notes/view.md 9); the quest box's foot is
--                               NS.QuestSheet.actions' bar when that function exists (notes/own-window-plan.md 4.1)
--   The one window (S15, notes/hub-quest-side.md): with its hub layout on, the quest box is the hub's quest page beside
--   the map ("< Your quests" on top, the dark look, a reading width at most Panel.HUB.read); Panel.hubLook(),
--   Panel.hubPalette(), Panel.hubCard(frame), panel.view.hub. With the hub off nothing of it runs or is made.
--
-- It reads View, Box, Model and DB; it references no window, no top bar, no map. The marker filter is the state's
-- (giver keys); the host's map sets it with state:filterMarker(marker).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Panel = {}
NS.Panel = Panel

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local SEP = " \194\183 "      -- " · "

Panel.SIZE = { side = 384, nameX = 40, rowH = 46, gap = 4, headH = 26, noteH = 44, boxBar = 40, sheetPad = 16,
  search = 34, groupH = 24, footGap = 6 }
Panel.FIND_WAIT = 0.3          -- seconds the search waits for the next key (review R8; 0.15 until P2-044: a key
                               -- every 0.2 s, an ordinary pace, searched and painted at every letter)
Panel.FIND_ELSEWHERE = 3       -- letters before other zones are searched (review R8)
Panel.ELSEWHERE_MAX = 60

-- LIST3 (wave C, notes/view.md 12): the row sizes. "normal" (the default) and "compact" are ONE line: the mark, the
-- name in its level colour, a dim second half on the same line (what is left to do, the giver), the level and the
-- XP at the right; "roomy" is the two-line card of before. h = the row's height, gap = the space under it, mark = the
-- mark's size, name = the name's face (Skin.FACES), kind = a kind symbol's size. Saved as settings.rowSize.
Panel.ROW_SIZES = { "compact", "normal", "roomy" }
Panel.ROW = {
  compact = { key = "compact", h = 20, gap = 1, mark = 14, name = "line", kind = 14, one = true, box = 12 },
  normal = { key = "normal", h = 26, gap = 2, mark = 16, name = "body", kind = 16, one = true, box = 14 },
  roomy = { key = "roomy", h = 46, gap = 4, mark = 20, name = "name", kind = 16, one = false, box = 14 },
}
-- The two columns at the right of a one-line row, for the "line" face (ARIALN.TTF 12, Skin.FACES: a named file and
-- size, which our own SetFont sets, so the client's general font does not widen it): "12,250 xp" and "60".
Panel.XP_W, Panel.LV_W = 54, 22
Panel.NAME_SHARE = 0.62        -- a one-line row's name takes at most this share of the room when a second half follows
Panel.SIGN_W = 11              -- the chain sign drawn in the chain badge (two links of 1 px rules, ours)
-- The filter bar's keys (FILTERS' Filters.create; Query's own filter keys): kind, state, level range, only chains.
Panel.FILTER_KEYS = { "labels", "state", "level", "chain" }
Panel.LOW_FOLD = "take:lowOpen"  -- fold key of "Low level": the group is folded unless this is true
Panel.GOALS = "goals"            -- the Goals section's key (and its fold key)

local memSize = nil            -- the row size when there are no saved settings (tests, a host without Core)
local function savedSettings()
  if not isFn(NS.settings) then return nil end
  local ok, s = pcall(NS.settings)
  return ok and isTable(s) and s or nil
end
-- The row size: settings.rowSize through the typed reader (a bad value is dropped), "normal" when none is saved.
function Panel.rowSize()
  local s = savedSettings()
  if s and isFn(NS.rdEnum) then return NS.rdEnum(s, "rowSize", "normal", Panel.ROW_SIZES) end
  if s and Panel.ROW[s.rowSize] then return s.rowSize end
  return memSize or "normal"
end
function Panel.row() return Panel.ROW[Panel.rowSize()] or Panel.ROW.normal end

local panels = setmetatable({}, { __mode = "k" })   -- every panel made, so a new size reaches each
-- Panel.setRowSize(size) -> true | false, why. Saves the size and has every panel build its list again.
function Panel.setRowSize(size)
  if not Panel.ROW[size] then return false, "not a row size: " .. tostring(size) .. " (compact, normal or roomy)" end
  local s = savedSettings()
  if s then s.rowSize = size else memSize = size end
  if isFn(Panel.clearMeasures) then Panel.clearMeasures() end      -- a new size, a new font size (review L14)
  for p in pairs(panels) do
    if isTable(p.state) and isFn(p.state.emit) then pcall(p.state.emit, p.state, NS.State.scopes("list")) end
  end
  return true
end

-- The filter spec a state's list shows (Query's own spec, from the filter bar). Kept per state, not saved.
local specs = setmetatable({}, { __mode = "k" })
local specSeq = 0
function Panel.specOf(state) local s = specs[state] return s and s.spec or nil end
function Panel.setSpec(state, spec)
  if not isTable(state) then return nil end
  specSeq = specSeq + 1
  specs[state] = isTable(spec) and { spec = spec, seq = specSeq } or nil
  if isFn(state.emit) then return state:emit(NS.State.scopes("list")) end
end

---------------------------------------------------------------------------------------------------------------
-- The model (logic only; every call through pcall)
---------------------------------------------------------------------------------------------------------------

function Panel.env()
  local L = NS.Box
  if isTable(L) and isFn(L.env) then
    local ok, e = pcall(L.env)
    if ok and isTable(e) then return e end
  end
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then return e end
  end
  return {}
end

local function zoneRec(key, env)
  local d = NS.DB
  if not (isTable(d) and isFn(d.zone) and key) then return nil end
  local ok, z = pcall(d.zone, key, env and env.side)
  return ok and z or nil
end
Panel.zoneRec = zoneRec
local function zoneName(key, env)
  local z = zoneRec(key, env)
  return z and z.name or (key and tostring(key) or "No zone")
end
Panel.zoneName = zoneName

local function quest(id, env) return NS.QuestSheet.quest(id, env) end

local function rows(state, env)
  local V = NS.View
  if not isTable(V) or not state.zone then return {}, { shown = 0, total = 0, log = 0, take = 0 } end
  local ok, secs, info = pcall(V.rows, state.zone, env, { all = state.all, find = state.find ~= "" and state.find or nil })
  if not ok or not isTable(secs) then return {}, { shown = 0, total = 0, log = 0, take = 0, err = tostring(secs) } end
  return secs, info or {}
end

-- A row for a quest of another zone (search results "Elsewhere"), shaped like View's.
local function otherRow(id, env)
  local V, M = NS.View, NS.Model
  local q = quest(id, env)
  if not q then return nil end
  local okM, m = pcall(V.mark, q, env)
  if not okM or not isTable(m) then return nil end
  local okN, name = pcall(M.taggedName, id, env)
  local okK, kinds = pcall(V.kinds, q, env)
  local okC, chain = pcall(V.chain, q, env)
  local lv = type(q.level) == "number" and (q.level < 0 and "Scales" or ("Level " .. q.level)) or "Level ?"
  local line = zoneName(q.home, env) .. SEP .. lv
  -- a quest marked "not in the game yet" (ticket P2-055) is still found by the search: greyed, with the label
  local notYet = nil
  if isFn(M.notInGameNote) then
    local okY, note = pcall(M.notInGameNote, id, env)
    if okY and type(note) == "string" then notYet = note end
  end
  if notYet then
    local grey = {}
    for k, v in pairs(m) do grey[k] = v end
    grey.colour = "grey"
    m, line = grey, notYet .. SEP .. line
  end
  return { id = id, name = okN and name or (q.name or ("quest " .. id)), level = q.level, mark = m,
    kinds = okK and kinds or {}, chain = okC and chain or nil, line = line,
    zone = q.home, elsewhere = true, notInGame = notYet }
end

-- The elsewhere rows in zone groups (View.groups); nil when View has no groups (rows are then listed flat, as before).
function Panel.groups(rows)
  local V = NS.View
  if not (isTable(V) and isFn(V.groups)) then return nil end
  local ok, g = pcall(V.groups, rows)
  return ok and isTable(g) and g or nil
end

-- LIST2 (notes/view.md 11) ---------------------------------------------------------------------------------------

-- The second line each row had at the last list build (weak keys: View's rows are shared): Panel.lineOf reads it, so
-- the window's text print (Win.lines, after Panel.items) says what the card says.
local lastBase = setmetatable({}, { __mode = "k" })

local function questOf(id, env)
  local q = quest(id, env)
  if q then return q end
  local d = NS.DB
  if isTable(d) and isFn(d.quest) and isTable(env) then
    local ok, o = pcall(d.quest, id, env.side == "H" and "A" or "H")
    if ok and isTable(o) then return o end
  end
  return nil
end

-- A row's second line, before the marks Panel.lineOf adds (Failed, why):
--   in progress: the level, then what is left to do (View.todo: "0 / 10 Highperch Wyvern Egg +1 more"), then
--     "listed under <zone>" for a quest the game files under another zone; nothing left to do (or no objective
--     known): the row's own line (who takes it);
--   under a hand-in place's header (under = "place"): the level and "listed under <zone>", not "turn in to ..."
--     (the header names the place);
--   else the row's own line. Asked once per list build per row (View.todo reads the game's objective lines).
function Panel.rowLine(r, env, under)
  if not isTable(r) then return "" end
  local line = type(r.line) == "string" and r.line or ""
  local lv = type(r.lv) == "string" and r.lv or nil
  if not lv then return line end
  local listed = type(r.listed) == "string" and (SEP .. "listed under " .. r.listed) or ""
  local m = isTable(r.mark) and r.mark or {}
  if m.mark == "progress" then
    local V = NS.View
    if isTable(V) and isFn(V.todo) then
      local q = questOf(r.id, env) or { id = r.id }
      local ok, t = pcall(V.todo, q, env)
      if ok and type(t) == "string" and t ~= "" then return lv .. SEP .. t .. listed end
    end
    return line
  end
  if under == "place" and r.unknown ~= true then return lv .. listed end
  return line
end

-- dropGiver: the giver an area header already names ("near Owen Thadd"): the rows under it do not say him again
-- (review U6: eight cards in a row said the same name)
local function rowItem(r, env, under, R, dropGiver)
  local base = Panel.rowLine(r, env, under)
  if dropGiver and isTable(r.giver) and r.giver.name == dropGiver then
    local a, b = base:find(SEP .. dropGiver, 1, true)
    if a and (base:sub(b + 1, b + #SEP) == SEP or b == #base) then base = base:sub(1, a - 1) .. base:sub(b + 1) end
  end
  lastBase[r] = base
  R = R or Panel.row()
  return { kind = "row", row = r, h = R.h + R.gap, rowH = R.h, gap = R.gap, size = R.key, under = under, base = base }
end

function Panel.logSegments(rows)
  local V = NS.View
  if not (isTable(V) and isFn(V.logGroups)) then return nil end
  local ok, g = pcall(V.logGroups, rows)
  return ok and isTable(g) and g or nil
end

-- The log's section cut in two (P2-043, the owner 2026-11-22: "Quests that are in your log unfinished ... can just
-- show together stacked sorted by level ... For quests that are finished those can be sorted by quest giver and should
-- be separate under in a completed section"). -> the unfinished rows, lowest level first (then by name, then id; a
-- scaling or unknown level last), and the rows ready to hand in, in the order they came (View's: by hand-in place).
Panel.DONE_KEY = "ready"         -- the Completed section's key (and its fold key)
Panel.DONE_TITLE = "Completed"
function Panel.logSplit(rows)
  local open, ready = {}, {}
  for _, r in ipairs(isTable(rows) and rows or {}) do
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

-- The colour of a row's "!" or "?" (P2-043, the owner 2026-11-22: "I'd like for the names of green quests to show
-- green but their icon show yellow ! or ?. same with orange ones that you have"): the game's yellow whatever the
-- difficulty, for a quest to take, one in the log and one ready. The name keeps the difficulty colour. Kept as they
-- are, because the colour says something else: a repeatable quest's blue (the game's own), the grey "!" of a low
-- level quest that is NOT taken (the game dims those too), and every other mark (the padlock, done, not for you).
-- A low level quest the character HAS is yellow like the rest (P2-043-D1, the owner 2026-11-24: "Yellow once you
-- have it: a grey quest in your log gets a yellow !, and a yellow ? when ready to hand in; grey icons are left only
-- on low level quests you have not taken"): Skin.heldColour, the one rule for it.
Panel.ICON_YELLOW = { green = true, yellow = true, orange = true, red = true }
function Panel.iconColour(m)
  m = isTable(m) and m or {}
  local c = m.colour or "yellow"
  if (m.mark == nil or m.mark == "take" or m.mark == "progress" or m.mark == "turnin") and Panel.ICON_YELLOW[c] then
    return "yellow"
  end
  local K = Skin()
  if isTable(K) and isFn(K.heldColour) then return K.heldColour(m.mark, c) end
  return c
end

-- Where the character stands on the zone's map, in map units (0 to 100): C_Map.GetPlayerMapPosition(map, "player")
-- (PLAN.md records it), guarded; nil when it does not answer or the character is not on that map. Asked once per list
-- build: the area order follows the character only when the list is built again (an event, a zone, a search), never
-- while walking (a list that moved under the mouse would be worse).
function Panel.playerAt(zoneKey, env)
  local z = zoneRec(zoneKey, env)
  local map = z and tonumber(z.map)
  if not map then return nil end
  local CM = rawget(_G, "C_Map")
  if not isTable(CM) or not isFn(CM.GetPlayerMapPosition) then return nil end
  local ok, pos = pcall(CM.GetPlayerMapPosition, map, "player")
  if not ok or not isTable(pos) then return nil end
  local x, y
  if isFn(pos.GetXY) then
    local okXY, a, b = pcall(pos.GetXY, pos)
    if okXY then x, y = a, b end
  end
  x, y = tonumber(x) or tonumber(pos.x), tonumber(y) or tonumber(pos.y)
  if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil end
  return { x = x * 100, y = y * 100 }
end

function Panel.areaSegments(rows, zoneKey, env)
  local V = NS.View
  if not (isTable(V) and isFn(V.areas)) then return nil end
  local at = nil
  local okP, p = pcall(Panel.playerAt, zoneKey, env)
  if okP and isTable(p) then at = p end
  local ok, g = pcall(V.areas, rows, zoneKey, env, at)
  return ok and isTable(g) and g or nil
end

-- A tracked row's strip: the colour its quest's places are drawn in on the zone's map (NS.Marks.colourOf, MARKS2's;
-- { r, g, b } or { r =, g =, b = }), gold when it gives none or does not exist. -> colour, true when from the marks
function Panel.trackColour(r, env, zoneKey)
  local gold = Skin().C.gold
  local Mk = NS.Marks
  if not (isTable(r) and isTable(Mk) and isFn(Mk.colourOf)) then return gold, false end
  local ok, c = pcall(Mk.colourOf, r.id, env, zoneKey)
  if ok and isTable(c) then
    local cr, cg, cb = tonumber(c[1] or c.r), tonumber(c[2] or c.g), tonumber(c[3] or c.b)
    if cr and cg and cb then return { cr, cg, cb }, true end
  end
  return gold, false
end

-- LIST3 (wave C, notes/view.md 12) -------------------------------------------------------------------------------

-- A one-line row's second half: the row's line without its level part (the level has a column of its own): "Owen
-- Thadd", "0 / 10 Highperch Wyvern Egg +2 more", "" for a ready quest under its hand-in place's header.
function Panel.halfOf(r, line)
  line = type(line) == "string" and line or Panel.lineOf(r)
  local lv = isTable(r) and type(r.lv) == "string" and r.lv or nil
  local lv2 = isTable(r) and type(r.level) == "number" and r.level > 0 and ("Level " .. r.level) or nil
  local parts, dropped = {}, false
  local s = line .. SEP
  local pos = 1
  while true do
    local a, b = s:find(SEP, pos, true)
    if not a then break end
    local part = s:sub(pos, a - 1)
    pos = b + 1
    if not dropped and (part == lv or part == lv2 or part == "Level ?" or part == "Scales" or part == "Level not known") then
      dropped = true
    elseif part ~= "" then parts[#parts + 1] = part end
  end
  return table.concat(parts, SEP)
end

-- The level column: "36"; "" for a quest that scales with your level; "?" when not known.
function Panel.levelText(r)
  local l = isTable(r) and r.level or nil
  if type(l) ~= "number" then return "?" end
  if l < 0 then return "" end
  return tostring(l)
end

-- The XP column: "2,800 xp" at your level (View's row.xp, Xp.at), "~" first for an estimate; "" when not known or 0.
function Panel.xpText(r)
  local x = isTable(r) and tonumber(r.xp) or nil
  if not x or x <= 0 then return "" end
  local X = NS.Xp
  local n = isTable(X) and isFn(X.num) and X.num(x) or tostring(x)
  return n .. " xp"
end

-- The chain badge's words (review U10): "Chain <name>: step 1 of 2".
function Panel.chainWords(chain)
  if not isTable(chain) then return nil end
  local i, n = tonumber(chain.index), tonumber(chain.count)
  local step = (i and n) and ("step " .. i .. " of " .. n) or ("part " .. tostring(chain.text))
  return "Chain" .. (chain.name and (" " .. tostring(chain.name)) or "") .. ": " .. step
end

-- What a filter spec (Query's own, from the filter bar) keeps of the list's quests: { [id] = true }, or nil when no
-- spec, no filter in it, or no Query. The quests are judged by Query itself (a job over the list's ids alone), so
-- the list and All quests agree on what a filter means. Cached per env, env version, zone, all and spec.
local keptCache = setmetatable({}, { __mode = "k" })
function Panel.specActive(spec, env)
  local Q = NS.Query
  if not (isTable(spec) and isTable(Q) and isFn(Q.describe)) then return false end
  local ok, _, parts = pcall(Q.describe, spec, env)
  return ok and isTable(parts) and #parts > 0
end
function Panel.judge(spec, ids, env)
  local Q = NS.Query
  if not (isTable(Q) and isFn(Q.start)) then return nil, "no Query" end
  local ok, job = pcall(Q.start, spec, env, { keep = true, ids = ids })
  if not ok or not isTable(job) or not isFn(job.step) then return nil, tostring(job) end
  -- the list's quests only: Query.start's opts.ids is the queue (review L12)
  local steps = 0
  while true do
    local okS, done = pcall(job.step, job, math.huge)
    if not okS then return nil, tostring(done) end
    if done then break end
    steps = steps + 1
    if steps > 10 then return nil, "the filter did not finish" end
  end
  local okR, rows = pcall(job.rows, job)
  if not okR or not isTable(rows) then return nil, okR and "the filter gave no rows" or tostring(rows) end
  local out = {}
  for _, r in ipairs(rows) do if type(r.id) == "number" then out[r.id] = true end end
  -- review L1: only a quest the filter has judged and turned down is left out. A quest whose judging raised (Query's
  -- job.errors) and a quest the side's data lacks (Query skips it) are kept: a filter never hides what it could not judge.
  for _, e in ipairs(isTable(job.errors) and job.errors or {}) do if type(e.id) == "number" then out[e.id] = true end end
  for _, id in ipairs(ids) do
    if not out[id] then
      local okQ, q = pcall(quest, id, env)
      if not okQ or not isTable(q) then out[id] = true end
    end
  end
  return out
end
-- The sections the filter bar never narrows (review L1): a quest in the log is always shown.
Panel.UNFILTERED = { log = true, elsewhere = true }
-- -> the kept set, or nil and why (nil, nil: no filter set). The cache key holds the ids themselves (review L2: two
-- lists of the same length shared one answer); a failed judge is not cached.
local function keptOf(state, env, secs)
  local s = specs[state]
  if not s or not Panel.specActive(s.spec, env) then return nil end
  local ids, seen = {}, {}
  for _, sec in ipairs(secs) do
    if not Panel.UNFILTERED[sec.key] then
      for _, r in ipairs(sec.rows or {}) do
        if type(r.id) == "number" and not seen[r.id] and r.unknown ~= true then seen[r.id] = true; ids[#ids + 1] = r.id end
      end
    end
  end
  local ver = 0
  if isFn(NS.envVersion) then local okV, v = pcall(NS.envVersion) if okV and v ~= nil then ver = v end end
  local key = tostring(s.seq) .. "|" .. tostring(state.zone) .. "|" .. tostring(state.all) .. "|" .. tostring(ver) .. "|"
    .. table.concat(ids, ",")
  local c = isTable(env) and keptCache[env] or nil
  if c and c.key == key then return c.set end
  local okJ, set, why = pcall(Panel.judge, s.spec, ids, env)
  if not okJ then set, why = nil, tostring(set) end
  if not isTable(set) then return nil, tostring(why or "the filter gave no answer") end
  if isTable(env) then keptCache[env] = { key = key, set = set } end
  return set
end
Panel.keptOf = keptOf

-- The Goals section (review: goals were on the old Goals page only): one row per goal of the character playing
-- (NS.Goals.list), shaped like View's rows, with `goal` = NS.Goals.summary and a line that says what is still in the
-- way. A goal of another zone is `elsewhere` with its zone (a click opens the quest there, as a search result does).
function Panel.goalLine(s, r, env, zoneKey)
  local parts = {}
  local m = isTable(r) and isTable(r.mark) and r.mark or {}
  if not isTable(s) then parts[1] = "Candle cannot follow this goal"
  elseif s.finished then parts[1] = "Done"
  elseif s.reachable == false then parts[1] = tostring(s.why or "Cannot be reached")
  else
    local total, done = tonumber(s.total) or 1, tonumber(s.done) or 0
    if isTable(s.next) and s.next.id ~= s.id then
      local nm = tostring(s.next.name or ("quest " .. tostring(s.next.id)))
      if (s.next.any or 0) > 1 then nm = nm .. " (or " .. (s.next.any - 1) .. " more)" end
      parts[#parts + 1] = "Step " .. (done + 1) .. " of " .. total .. ": " .. nm
    elseif m.mark == "progress" then
      local V = NS.View
      local q = isTable(r) and questOf(r.id, env) or nil
      local okT, t = false, nil
      if q and isTable(V) and isFn(V.todo) then okT, t = pcall(V.todo, q, env) end
      parts[#parts + 1] = okT and type(t) == "string" and t ~= "" and t or "In your log"
    elseif m.mark == "turnin" then parts[#parts + 1] = "Ready to turn in"
    elseif m.mark == "lock" and m.why then parts[#parts + 1] = tostring(m.why)
    elseif m.mark == "take" then parts[#parts + 1] = "You can take it now"
    end
    if isTable(s.locks) and #s.locks > 0 then parts[#parts + 1] = "locks out " .. tostring(s.locks[1]) end
  end
  -- another zone first: the line is cut at its end, and where the goal is matters most from here
  if isTable(r) and r.zone and r.zone ~= zoneKey then table.insert(parts, 1, "in " .. zoneName(r.zone, env)) end
  return table.concat(parts, SEP)
end

function Panel.goalRows(state, env)
  local G = NS.Goals
  if not (isTable(G) and isFn(G.list)) then return {} end
  local okL, ids = pcall(G.list)
  local out = {}
  for _, id in ipairs(okL and isTable(ids) and ids or {}) do
    -- one goal at a time (review L9): a goal that raises is a row that says so, never the end of the section
    local okR, r = pcall(Panel.goalRow, id, state, env, G)
    if not okR or not isTable(r) then
      r = Panel.goalMissing(id, env, "Candle could not read this goal (" .. tostring(okR and "no row" or r) .. ")")
    end
    out[#out + 1] = r
  end
  return out
end

-- A goal whose quest this side's data lacks (review L9: it was left out without a word), or one that could not be
-- read: a plain row that says why, with the name from the other side's data when it has one.
function Panel.goalMissing(id, env, why)
  local o = questOf(id, env)
  local name = o and o.name or ("Quest " .. tostring(id))
  return { id = id, name = name, level = o and o.level or nil, kinds = {}, goal = false, missing = true,
    mark = { mark = "never", colour = "grey", section = "other" }, lv = "Level ?",
    line = tostring(why or "Not in Candle's data for your side") }
end

function Panel.goalRow(id, state, env, G)
  local r = otherRow(id, env)
  if not r then return Panel.goalMissing(id, env, "Not in Candle's data for your side") end
  local s
  if isFn(G.summary) then
    local okS, v = pcall(G.summary, id, env)
    if okS and isTable(v) then s = v end
  end
  local q = quest(id, env)
  r.goal = s or false
  r.lv = type(r.level) == "number" and (r.level < 0 and "Scales" or ("Level " .. r.level)) or "Level ?"
  r.elsewhere = q and q.home ~= state.zone or nil
  r.zone = q and q.home or nil
  local gl = Panel.goalLine(s, r, env, state.zone)
  r.line = gl ~= "" and (r.lv .. SEP .. gl) or r.lv            -- no trailing separator (review L9)
  return r
end

-- The list as drawn: { kind = "head" | "group" | "row" | "note", ... } with heights. A section the panel has never heard of
-- is drawn like the others, under its own title.
Panel.SCROLL_W = 6           -- the list's scroll bar (3 until 2026-11-19: too thin to say "this list is scrolled")
function Panel.items(state, env)
  local secs, info = rows(state, env)
  local Z = Panel.SIZE
  local R = Panel.row()
  local items = {}
  local filter = state.filter and state:filterIds(env) or nil
  local keep, keepWhy = keptOf(state, env, secs)    -- the filter bar's spec (nil: no filter set, or it failed)
  local specOn = keepWhy ~= nil or keep ~= nil
  local kept = 0          -- the rows this list holds (a marker filter may have dropped some of View's)
  -- Goals first (LIST3), while no search or marker filter narrows the list
  if not filter and state.find == "" then
    local okG, goals = pcall(Panel.goalRows, state, env)
    if okG and isTable(goals) and #goals > 0 then
      local folded = state.folded[Panel.GOALS] == true
      items[#items + 1] = { kind = "head", key = Panel.GOALS, title = "Goals", n = #goals, folded = folded, h = Z.headH }
      if not folded then
        for _, r in ipairs(goals) do
          lastBase[r] = r.line
          items[#items + 1] = { kind = "row", row = r, h = R.h + R.gap, rowH = R.h, gap = R.gap, size = R.key, base = r.line,
            goal = true }
        end
      end
    end
  end
  -- the sections as drawn: View's, with "In your log" cut in two (P2-043): the unfinished quests as one stack by
  -- level, then "Completed" (the ready ones, by the person who takes them)
  local drawSecs = {}
  for _, s in ipairs(secs) do
    local list = {}
    for _, r in ipairs(s.rows or {}) do
      if (not filter or filter[r.id]) and (not keep or Panel.UNFILTERED[s.key] or keep[r.id] or r.unknown == true) then
        list[#list + 1] = r
      end
    end
    kept = kept + #list
    if s.key == "log" then
      local unfinished, ready = Panel.logSplit(list)
      drawSecs[#drawSecs + 1] = { key = "log", title = s.title, list = unfinished, plain = true }
      drawSecs[#drawSecs + 1] = { key = Panel.DONE_KEY, title = Panel.DONE_TITLE, list = ready, places = true }
    else
      drawSecs[#drawSecs + 1] = { key = s.key, title = s.title, list = list }
    end
  end
  for _, s in ipairs(drawSecs) do
    local list = s.list
    if #list > 0 then
      local open = not filter and state.find == ""      -- a search or a marker filter shows everything it found
      local folded = state.folded[s.key] == true and open
      items[#items + 1] = { kind = "head", key = s.key, title = s.title or s.key, n = #list, folded = folded, h = Z.headH }
      if not folded then
        local groups = s.key == "elsewhere" and Panel.groups(list) or nil
        local segs = nil
        if s.places then segs = Panel.logSegments(list)
        elseif s.key == "take" and not filter then segs = Panel.areaSegments(list, state.zone, env) end
        if segs then
          -- LIST2: small headers that do not fold, kind "group" with `sub` ("place": who takes the ready quests under
          -- it; "area": where the quests under it are given)
          for _, g in ipairs(segs) do
            local under = nil
            local gFold, foldKey = false, nil
            if g.kind == "place" or g.kind == "area" then
              under = g.kind
              -- "Low level" starts folded (LIST3): open while its fold key is set, or while a search shows everything
              if g.kind == "area" and g.key == (NS.View.LOW_AREA or "low") then
                foldKey = Panel.LOW_FOLD
                gFold = open and state.folded[Panel.LOW_FOLD] ~= true
              end
              items[#items + 1] = { kind = "group", sub = g.kind, key = g.kind .. ":" .. tostring(g.key), name = g.name,
                n = #g.rows, folded = gFold, foldKey = foldKey, h = Z.groupH }
            end
            if not gFold then
              local drop = g.kind == "area" and type(g.name) == "string" and g.name:match("^near (.+)$") or nil
              for _, r in ipairs(g.rows) do items[#items + 1] = rowItem(r, env, under, R, drop) end
            end
          end
        elseif groups then
          -- "In your log, elsewhere" by the zone the game lists each quest under; each group folds by itself
          for _, g in ipairs(groups) do
            local gFold = open and isFn(state.groupFolded) and state:groupFolded(g.key) or false
            items[#items + 1] = { kind = "group", key = g.key, name = g.name, zone = g.zone, n = #g.rows, ready = g.ready,
              folded = gFold == true, h = Z.groupH }
            if gFold ~= true then
              for _, r in ipairs(g.rows) do items[#items + 1] = rowItem(r, env, nil, R) end
            end
          end
        else
          for _, r in ipairs(list) do items[#items + 1] = rowItem(r, env, nil, R) end
        end
      end
    end
  end
  if state.find ~= "" and kept == 0 then        -- what this list kept, not View's count (review WN10)
    if #state.find < Panel.FIND_ELSEWHERE then
      items[#items + 1] = { kind = "note", h = Z.noteH, text = "Nothing called \"" .. state.find .. "\" here. Other zones are searched from "
        .. Panel.FIND_ELSEWHERE .. " letters." }
    else
      local M = NS.Model
      local ok, ids = pcall(M.findQuests, state.find, env)
      local found = {}
      for _, id in ipairs(ok and isTable(ids) and ids or {}) do
        if #found >= Panel.ELSEWHERE_MAX then break end
        local r = otherRow(id, env)
        if r then found[#found + 1] = r end
      end
      if #found > 0 then
        items[#items + 1] = { kind = "head", key = "find", title = "Elsewhere", n = #found, h = Z.headH }
        for _, r in ipairs(found) do items[#items + 1] = rowItem(r, env, nil, R) end
      else
        items[#items + 1] = { kind = "note", text = "Nothing called \"" .. state.find .. "\" in Candle's data.", h = Z.noteH }
      end
    end
  elseif keep and kept == 0 then
    items[#items + 1] = { kind = "note", h = Z.noteH, text = "Nothing here matches the filter"
      .. (Panel.specText(state, env) and (": " .. Panel.specText(state, env)) or "") .. "." }
  elseif kept == 0 then
    items[#items + 1] = { kind = "note", h = Z.noteH, text = state.zone and "Nothing here for you now. \"Show done and not for you\" lists the rest."
      or "No zone with quests for this character." }
  end
  info = info or {}
  -- the head's line under the filter bar (review L1, L2): the filter could not be applied, or the log is not filtered
  if keepWhy then info.specNote = "The filter could not be applied: every quest is shown (" .. keepWhy .. ")."
  elseif specOn then
    local held = false
    for _, s in ipairs(secs) do if Panel.UNFILTERED[s.key] and #(s.rows or {}) > 0 then held = true end end
    info.specNote = held and "Your log is always shown." or nil
  else info.specNote = nil end
  return items, info
end

-- The filter's words (Query.describe), nil without a filter set.
function Panel.specText(state, env)
  local s = specs[state]
  local Q = NS.Query
  if not s or not (isTable(Q) and isFn(Q.describe)) or not Panel.specActive(s.spec, env) then return nil end
  local ok, t = pcall(Q.describe, s.spec, env)
  return ok and type(t) == "string" and t or nil
end

-- The log count (LIST, 2026-11-19): "19 / 40 in your log" from the quests held (env.log) and the most the log
-- holds (env.logCap, QUEST's); just "19 in your log" without a cap; "19+" when the game says more are held than the
-- walk saw (env.logPartial). nil when the log is not known. -> text, held, cap
function Panel.logCount(env)
  if not isTable(env) or not isTable(env.log) then return nil end
  local held = 0
  for id in pairs(env.log) do if type(id) == "number" then held = held + 1 end end
  local cap = tonumber(env.logCap)
  if cap and cap <= 0 then cap = nil end
  local n = tostring(held) .. (env.logPartial == true and "+" or "")
  return (cap and (n .. " / " .. cap) or n) .. " in your log", held, cap
end

-- Is the row's quest held (in the log)? Only a held quest can be tracked.
function Panel.held(r, env)
  if not isTable(r) or type(r.id) ~= "number" then return false end
  if isTable(env) and isTable(env.log) then return env.log[r.id] ~= nil end
  local m = isTable(r.mark) and r.mark or {}
  return m.mark == "turnin" or m.mark == "progress"
end

-- Tracked (env.tracked, QUEST's): true / false for a held quest, nil when not known (env.tracked nil: no mark).
function Panel.tracked(r, env)
  if not (isTable(env) and isTable(env.tracked)) or not Panel.held(r, env) then return nil end
  return env.tracked[r.id] == true
end

-- Can a shift-click track this row? A held quest, and QUEST's NS.Game.track is there.
function Panel.canTrack(r, env)
  local G = NS.Game
  return isTable(G) and isFn(G.track) and Panel.held(r, env) or false
end

-- Shift held? (the game's IsShiftKeyDown, guarded; false without it)
function Panel.shiftDown()
  local f = rawget(_G, "IsShiftKeyDown")
  if not isFn(f) then return false end
  local ok, v = pcall(f)
  return ok and v == true
end

-- Prints a line once a session (per distinct text), through NS.print when it is there.
local printed = {}
function Panel.sayOnce(text)
  text = tostring(text)
  if printed[text] then return end
  printed[text] = true
  if isFn(NS.print) then pcall(NS.print, text) end
end
local function say(text) if type(text) == "string" and text ~= "" and isFn(NS.print) then pcall(NS.print, text) end end

-- A click on a row: shift on a held quest (with NS.Game.track) tracks or stops tracking it, called only from here
-- and only from a click; anything else opens the quest as before. What the game answered is said when it has words
-- (a refusal in combat, Candle switching to its own list; review LK5); a raising call says so. The flip is on the
-- game's own fresh state (Game.track without `on`, review LK14 b), not on a reading of env.
-- -> "track", done, why | "open" | nil
function Panel.rowClick(st, r, env, shift)
  if not isTable(r) then return nil end
  if shift and Panel.canTrack(r, env) then
    local ok, done, why = pcall(NS.Game.track, r.id)
    if not ok then say("that did not work: " .. tostring(done))
    elseif why then say(why) end
    st:emit(NS.State.scopes("listPlace", "marks"))
    return "track", ok and done == true, ok and why or tostring(done)
  end
  st:openQuest(r.id, r.elsewhere and r.zone or nil)
  return "open"
end

-- The row's second line: its own line, "Failed" first for a failed quest, the reason after it for a quest Candle
-- cannot judge (mark.unsure); a quest the data lacks (row.unknown) without a line gets one from its level.
function Panel.lineOf(r, base)
  local m = isTable(r.mark) and r.mark or {}
  local line = type(base) == "string" and base or lastBase[r] or (type(r.line) == "string" and r.line) or ""
  if line == "" and r.unknown == true then
    local lv = type(r.level) == "number" and ("Level " .. r.level) or "Level not known"
    line = lv .. SEP .. "not in Candle's data"
  end
  if m.failed == true then line = "Failed" .. (line ~= "" and (SEP .. line) or "") end
  -- the reason a quest cannot be judged, once (View's own line may already end with it)
  if m.unsure == true and type(m.why) == "string" and m.why ~= "" and not line:find(m.why, 1, true) then
    line = line .. (line ~= "" and SEP or "") .. m.why
  end
  return line
end

---------------------------------------------------------------------------------------------------------------
-- Tooltips of a quest (list rows; the window's map markers use the same words)
---------------------------------------------------------------------------------------------------------------

function Panel.questTip(r, env)
  local Sh = NS.QuestSheet
  local C = Skin().colour(r.mark and r.mark.colour or "yellow")
  local lines = { { text = r.name, colour = C } }
  local lv = type(r.level) == "number" and (r.level < 0 and "Scales with your level" or ("Level " .. r.level)) or "Level not known"
  lines[#lines + 1] = { text = lv, colour = Skin().C.dim }
  lines[#lines + 1] = { text = Sh.markWords(r.mark), colour = { 1, 1, 1 } }
  if r.mark and r.mark.failed == true then lines[#lines + 1] = { text = "Failed", colour = Skin().colour("red") } end
  if r.mark and r.mark.unsure == true and r.mark.why then lines[#lines + 1] = { text = tostring(r.mark.why), colour = Skin().C.dim } end
  if r.unknown == true then lines[#lines + 1] = { text = "Candle's data does not have this quest.", colour = Skin().C.dim } end
  for _, k in ipairs(r.kinds or {}) do
    lines[#lines + 1] = { text = tostring(k.text or k.key) .. (k.tip and (": " .. k.tip) or ""), colour = Skin().C.text }
  end
  local xpT = Panel.xpText(r)
  if xpT ~= "" then
    lines[#lines + 1] = { text = xpT:gsub(" xp$", " XP at your level"), colour = Skin().C.hubXp }
  end
  if r.chain then
    lines[#lines + 1] = { text = Panel.chainWords(r.chain), colour = Skin().C.gold }
  end
  if isTable(r.goal) or r.goal == false then
    lines[#lines + 1] = { text = "One of your goals", colour = Skin().C.gold }
    if r.elsewhere and r.zone then lines[#lines + 1] = { text = "In " .. zoneName(r.zone, env) .. ": a click opens it there", colour = Skin().C.dim } end
  end
  local M = NS.Model
  local q = quest(r.id, env)
  local objs = q and Sh.objectives(q, env) or {}
  if #objs > 0 then
    for _, o in ipairs(objs) do
      lines[#lines + 1] = { text = (o.text and (o.text .. "   ") or "") .. o.name,
        colour = o.done and { 0.55, 0.8, 0.5 } or { 0.85, 0.85, 0.85 } }
    end
  elseif q and isTable(M) and isFn(M.objectiveSummary) then
    local ok, o = pcall(M.objectiveSummary, q, env)
    if ok and isTable(o) then for _, l in ipairs(o.tip or {}) do lines[#lines + 1] = { text = l, colour = { 0.85, 0.85, 0.85 } } end end
  end
  if isTable(r.place) and type(r.place.name) == "string" and r.mark and r.mark.mark == "turnin" then
    lines[#lines + 1] = { text = "Turn in to " .. r.place.name, colour = Skin().C.text }
  end
  local tr = Panel.tracked(r, env)
  if tr == true then lines[#lines + 1] = { text = "Tracked: its places show on the map", colour = Skin().C.gold } end
  if Panel.canTrack(r, env) then
    lines[#lines + 1] = { text = tr == true and "Shift-click, or the box on the right, to stop tracking"
      or "Shift-click, or the box on the right, to track", colour = Skin().C.dim }
  end
  return lines
end

-- The track box's own tooltip: what a press does, and what tracking is.
Panel.TRACK_BOX = 14
Panel.TRACK_EDGE = { 0.62, 0.48, 0.24 }   -- the box's outline: the chain plate's, so an empty box still reads as a box
function Panel.trackTip(r, env)
  local on = Panel.tracked(r, env) == true
  return {
    { text = on and "Stop tracking" or "Track", colour = Skin().C.gold },
    { text = tostring(r.name or ""), colour = { 1, 1, 1 } },
    { text = on and "Its places leave the map." or "Show this quest's places on the map.", colour = Skin().C.text },
  }
end

local function tip(owner, lines) pcall(Skin().tipShow, owner, lines) end
local function untip() pcall(Skin().tipHide) end

---------------------------------------------------------------------------------------------------------------
-- The search box: bound to a state; typing waits FIND_WAIT seconds for the next key (C_Timer.NewTimer, else
-- C_Timer.After with a token, else at once), Enter searches at once. A command that changes the search (a zone
-- picked, Win.setFind) writes the box's text through the state's "find" signal.
-- THE TYPING RULE (P2-044, the owner 2026-11-22: typing lagged and letters were deleted): the text in the box is the
-- player's. (1) What is searched when the wait ends is what the box holds THEN, never the text of the key that
-- started the wait. (2) The "find" signal of the box's own search never writes the box (o.kept counts them): only
-- a command writes it (a zone picked, /candle find, the window opened fresh; they also drop a search still
-- waiting, review WN8), and o.sync() (the window closing). o.wrote counts those writes.
-- opts.commit = "enter" (the hub's box, the one-window plan 3.3.3; not seen in game): typing commits nothing, so the
-- view does not change under the player's hands; the typed text waits in o.pending and Enter commits it. Without
-- the option the box is as it always was.
---------------------------------------------------------------------------------------------------------------

function Panel.searchBox(parent, state, opts)
  opts = isTable(opts) and opts or {}
  local K, C = Skin(), Skin().C
  local o = { pending = false, wrote = 0, kept = 0 }
  local own = false                      -- true while this box's own search is being given to the state
  local sb = CreateFrame("EditBox", opts.name, parent)
  o.box = sb
  call(sb, "SetSize", opts.width or 230, opts.height or 26)
  call(sb, "SetAutoFocus", false)
  call(sb, "SetMaxLetters", 60)
  call(sb, "SetTextInsets", 9, 9, 0, 0)
  K.font(sb, "input")
  call(sb, "SetTextColor", C.text[1], C.text[2], C.text[3], 1)
  call(K.rect(sb, C.input, "BACKGROUND"), "SetAllPoints", sb)
  K.edge(sb, C.inputEdge)
  o.hint = K.text(sb, "input", C.faint, "ARTWORK")
  call(o.hint, "SetText", opts.hint or "Search quests or quest givers")
  call(o.hint, "SetPoint", "LEFT", sb, "LEFT", 9, 0)
  local token, timer = 0, nil
  local function cancel()
    token = token + 1
    if isTable(timer) and isFn(timer.Cancel) then pcall(timer.Cancel, timer) end
    timer = nil
    o.pending = false
  end
  -- what the box holds now, trimmed (the fallback: the text of the last key seen)
  local function held(fallback)
    local ok, t = call(sb, "GetText")
    if ok and type(t) == "string" then return NS.State.trim(t) end
    return fallback
  end
  local function commit(text)
    cancel()
    text = held(text)                    -- the latest text, not the one that started the wait
    if type(text) ~= "string" then return end
    if text ~= state.find then
      own = true
      local ok, err = pcall(state.setFind, state, text)
      own = false
      if not ok then error(err, 0) end
    end
  end
  o.commit = commit
  local function schedule(text)
    cancel()
    o.pending = text
    local CT = rawget(_G, "C_Timer")
    if isTable(CT) and isFn(CT.NewTimer) then
      local ok, t = pcall(CT.NewTimer, Panel.FIND_WAIT, function() commit(text) end)
      if ok and isTable(t) then timer = t return end
    end
    if isTable(CT) and isFn(CT.After) then
      local my = token
      if pcall(CT.After, Panel.FIND_WAIT, function() if token == my then commit(text) end end) then return end
    end
    commit(text)
  end
  if isFn(sb.SetScript) then
    sb:SetScript("OnTextChanged", function(me, user)
      local ok, t = call(me, "GetText")
      t = ok and type(t) == "string" and t or ""
      call(o.hint, "SetShown", t == "")
      if user == false then return end
      local clean = NS.State.trim(t)
      if clean == state.find then
        cancel()
      elseif opts.commit == "enter" then
        cancel()
        o.pending = clean                -- no timer: Enter commits it
      else
        schedule(clean)
      end
    end)
    sb:SetScript("OnEscapePressed", function(me) call(me, "ClearFocus") end)
    sb:SetScript("OnEnterPressed", function(me)
      call(me, "ClearFocus")
      if opts.commit ~= "enter" then
        if o.pending ~= false then commit(o.pending) end
        return
      end
      -- the hub's box: Enter searches what the box shows, typed or not (S02 fix round: after "Map" the box still
      -- holds the last search, and Enter opens it again)
      commit(o.pending ~= false and o.pending or nil)
      local text = held(nil)
      if type(text) == "string" and text ~= "" and text == state.find then
        local sv = NS.State.searchView(state)
        if sv and state.view ~= sv then state:setView(sv) end
      end
    end)
  end
  function o.sync(text)
    local want = text or state.find
    local ok, cur = call(sb, "GetText")
    if ok and cur ~= want and NS.State.trim(cur) ~= NS.State.trim(want) then
      cancel()
      o.wrote = o.wrote + 1
      call(sb, "SetText", want or "")
      call(o.hint, "SetShown", (want or "") == "")
    end
  end
  state:listen(function(sc)
    if not sc.find then return end
    if own then o.kept = o.kept + 1 return end     -- our own search: the box is the player's (the typing rule)
    -- the hub's box ("enter"): a zone picked (a crumb, the map) while the player types leaves the text, the keyboard
    -- and o.pending alone; Enter then searches what the box shows (S02 fix round). The old box is as it was.
    if opts.commit == "enter" then
      local okF, has = call(sb, "HasFocus")
      if okF and has == true then o.kept = o.kept + 1 return end
    end
    o.sync()
  end)
  return o
end

---------------------------------------------------------------------------------------------------------------
-- The component
---------------------------------------------------------------------------------------------------------------

local P = {}
P.__index = P

function Panel.create(parent, opts)
  opts = isTable(opts) and opts or {}
  local K, C, Z = Skin(), Skin().C, Panel.SIZE
  local st = opts.state or NS.State.new()
  local o = setmetatable({ state = st, opts = opts, view = {}, w = Z.side, h = 400, top = 0,
    counts = { listBuild = 0, listPlace = 0, boxBuild = 0, boxLayout = 0, boxPaint = 0, hover = 0 },
    rowPool = {}, headPool = {}, groupPool = {}, items_ = false, info_ = false, blocks = false, boxTotal = 0, sheetH = 0 }, P)
  o.envFn = isFn(opts.env) and opts.env or Panel.env
  panels[o] = true
  -- a goal set or removed anywhere (the quest page's chip): the Goals section follows
  local Gl = NS.Goals
  if isTable(Gl) and isFn(Gl.onChange) then
    pcall(Gl.onChange, function() if st and isFn(st.emit) then st:emit(NS.State.scopes("list")) end end)
  end

  local side = CreateFrame("Frame", opts.name, parent)
  o.frame = side
  if opts.divider ~= false then
    local divider = K.rect(side, C.line, "BORDER")
    call(divider, "SetPoint", "TOPLEFT", side, "TOPLEFT", 0, 0)
    call(divider, "SetPoint", "BOTTOMLEFT", side, "BOTTOMLEFT", 0, 0)
    call(divider, "SetWidth", 1)
  end
  if opts.search == true then
    o.top = Z.search
    o.search = Panel.searchBox(side, st, { width = Z.side - 26 })
    call(o.search.box, "ClearAllPoints")
    call(o.search.box, "SetPoint", "TOPLEFT", side, "TOPLEFT", 12, -4)
    call(o.search.box, "SetPoint", "TOPRIGHT", side, "TOPRIGHT", -12, -4)
  end

  -- the list's head: the zone, ONE count, the chip, the marker filter
  local head = CreateFrame("Frame", nil, side)
  o.head = head
  call(head, "SetPoint", "TOPLEFT", side, "TOPLEFT", 1, -o.top)
  call(head, "SetPoint", "TOPRIGHT", side, "TOPRIGHT", 0, -o.top)
  call(head, "SetHeight", 70)
  o.count = K.text(head, "count", C.dim)
  call(o.count, "SetPoint", "TOPRIGHT", head, "TOPRIGHT", -14, -16)
  call(o.count, "SetJustifyH", "RIGHT")
  o.zoneTitle = K.text(head, "zone", C.gold)
  call(o.zoneTitle, "SetPoint", "TOPLEFT", head, "TOPLEFT", 13, -12)
  call(o.zoneTitle, "SetPoint", "RIGHT", o.count, "LEFT", -10, 0)
  o.allChip = K.chip(head, "Show done and not for you", function() st:setAll(not st.all) end)
  K.place(o.allChip, "TOPLEFT", head, "TOPLEFT", 12, -42)
  -- the log count on the chip's line, right-aligned: its left edge is held clear of the chip's label (anchored, so a
  -- wider font cuts the count rather than running over the chip)
  o.logCount = K.text(head, "count", C.dim)
  call(o.logCount, "SetJustifyH", "RIGHT")
  call(o.logCount, "SetPoint", "RIGHT", head, "TOPRIGHT", -14, -52)
  local chipFs = Skin().state[o.allChip] and Skin().state[o.allChip].fs
  if chipFs then call(o.logCount, "SetPoint", "LEFT", chipFs, "RIGHT", 20, 0) end
  -- the filter bar (LIST3): FILTERS' component when it is there (kind, state, level range, only chains), under the
  -- chip's line; its spec decides which rows the list keeps (Panel.setSpec). Without NS.Filters the head is as before.
  o.filterH = 0
  local Fl = NS.Filters
  if isTable(Fl) and isFn(Fl.create) then
    local okF, bar = pcall(Fl.create, head, { keys = Panel.FILTER_KEYS, env = o.envFn,
      onChange = function(spec) Panel.setSpec(st, spec) end,
      onLayout = function() if not o.painting then st:emit(NS.State.scopes("list")) end end })
    if okF and isTable(bar) and isTable(bar.frame) and isFn(bar.Layout) then
      o.filters = bar
      call(bar.frame, "ClearAllPoints")
      call(bar.frame, "SetPoint", "TOPLEFT", head, "TOPLEFT", 12, -68)
      call(bar.frame, "SetPoint", "TOPRIGHT", head, "TOPRIGHT", -12, -68)
    else
      o.filterErr = okF and "Filters.create gave no bar" or tostring(bar)
    end
  end
  o.filterFs = K.text(head, "line", C.text)
  call(o.filterFs, "SetPoint", "TOPLEFT", head, "TOPLEFT", 14, -72)
  o.filterAll, o.filterAllFs = K.link(head, "line", C.gold, function() st:filterMarker(nil) end)
  call(o.filterAllFs, "SetText", "show all")
  call(o.filterAllFs, "SetPoint", "LEFT", o.filterFs, "RIGHT", 12, 0)
  -- the filter bar's note (review L1, L2): "Your log is always shown." / "The filter could not be applied ..."
  o.specNoteFs = K.text(head, "line", C.dim)
  call(o.specNoteFs, "SetJustifyH", "LEFT")
  call(o.specNoteFs, "Hide")
  local list = CreateFrame("Frame", nil, side)
  o.list = list
  call(list, "SetPoint", "TOPLEFT", head, "BOTTOMLEFT", 0, 0)
  call(list, "SetPoint", "BOTTOMRIGHT", side, "BOTTOMRIGHT", 0, 4)
  -- the list cuts its children at its edge where the client has the call: a row scrolled half out is then drawn cut,
  -- not left out (o.clips; the owner, 2026-11-19, looked at a list two wheel notches down that showed a blank band
  -- where the half rows were dropped and nothing said the in-progress quests were just above)
  local okClip = isFn(list.SetClipsChildren) and pcall(list.SetClipsChildren, list, true)
  o.clips = okClip == true
  call(list, "EnableMouseWheel", true)
  if isFn(list.SetScript) then
    list:SetScript("OnMouseWheel", function(_, d) local R = Panel.row() st:scrollList(d, max(30, (R.h + R.gap) * 2)) end)
  end
  o.track = K.rect(list, C.track, "BACKGROUND", 1)
  o.thumb = K.rect(list, C.scroll, "ARTWORK", 1)

  -- the quest box
  local boxHost = CreateFrame("Frame", nil, side)
  o.boxHost = boxHost
  call(boxHost, "SetPoint", "TOPLEFT", side, "TOPLEFT", 1, -o.top)
  call(boxHost, "SetPoint", "BOTTOMRIGHT", side, "BOTTOMRIGHT", 0, 0)
  o.backBtn = K.button(boxHost, "Back", function() st:back() end)
  K.place(o.backBtn, "TOPLEFT", boxHost, "TOPLEFT", 10, -9)
  o.moreBtn = K.button(boxHost, "More details", function() st:toggleMore() end)
  K.place(o.moreBtn, "TOPRIGHT", boxHost, "TOPRIGHT", -10, -9)
  local sheet = CreateFrame("Frame", nil, boxHost)
  o.sheet = sheet
  call(sheet, "SetPoint", "TOPLEFT", boxHost, "TOPLEFT", 9, -Z.boxBar - 4)
  call(sheet, "SetPoint", "BOTTOMRIGHT", boxHost, "BOTTOMRIGHT", -9, 9)
  call(sheet, "SetClipsChildren", true)
  call(sheet, "EnableMouseWheel", true)
  local paper = sheet:CreateTexture(nil, "BACKGROUND")
  call(paper, "SetAllPoints", sheet)
  o.paperHow = "ours (flat #dcc79d)"
  if K.atlasOk("QuestBG-Parchment") and isFn(paper.SetAtlas) and pcall(paper.SetAtlas, paper, "QuestBG-Parchment") then
    o.paperHow = "the game's QuestBG-Parchment"
  else K.fill(paper, C.paper) end
  K.edge(sheet, C.inkRule, "BORDER")
  local content = CreateFrame("Frame", nil, sheet)
  o.content = content
  o.sheetBar = K.rect(sheet, C.inkRule, "OVERLAY", 2)
  if isFn(sheet.SetScript) then
    sheet:SetScript("OnMouseWheel", function(_, d) st:scrollBox(d, 48) end)
  end
  o.painter = NS.QuestSheet.create(content, {
    view = o.view,
    sel = function() return st.sel end,
    open = function(id) st:openQuest(id) end,
    toggleChain = function() st:toggleChain() end,
    changed = function() st:emit(NS.State.scopes("box")) end,
  })

  -- the foot of the quest box (notes/own-window-plan.md 4.1): QuestSheet.actions' row of buttons, made once when the
  -- function exists, fixed to the bottom of the box (it does not scroll with the sheet); the sheet ends above it
  o.footH = 0
  local Sh = NS.QuestSheet
  if isTable(Sh) and isFn(Sh.actions) then
    local host = { state = st, panel = o,
      changed = function() st:emit(NS.State.scopes("box", "list", "marks")) end }
    local okB, bar = pcall(Sh.actions, boxHost, host)
    if okB and isTable(bar) and isTable(bar.frame) and isFn(bar.paint) then
      o.foot = bar
      call(bar.frame, "ClearAllPoints")
      call(bar.frame, "SetPoint", "BOTTOMLEFT", boxHost, "BOTTOMLEFT", 9, 9)
      call(bar.frame, "SetPoint", "BOTTOMRIGHT", boxHost, "BOTTOMRIGHT", -9, 9)
      call(bar.frame, "Hide")
    else
      o.footErr = okB and "QuestSheet.actions gave no bar" or tostring(bar)
    end
  end

  if opts.driven ~= true then
    -- a panel that paints itself reports a failing paint once, as the window does (review WN9: State.emit drops a
    -- listener's error, so it failed in silence); the next good paint clears view.error
    st:listen(function(sc)
      local okP, err = pcall(o.Paint, o, sc)
      if okP then o.view.error = nil
      else
        o.view.error = tostring(err)
        Panel.sayOnce("the quest list could not be drawn: " .. tostring(err))
      end
    end)
  end
  return o
end

function P:Layout(w, h)
  self.w, self.h = tonumber(w) or self.w, tonumber(h) or self.h
end

function P:Items() return self.items_ or {}, self.info_ or {} end

-- rows ----------------------------------------------------------------------------------------------------------

function P:rowWidget(i)
  local p = self.rowPool[i]
  if p then return p end
  local K, C, Z = Skin(), Skin().C, Panel.SIZE
  local st = self.state
  local b = CreateFrame("Button", nil, self.list)
  p = { b = b, hover = false }
  p.fill = K.rect(b, C.card, "BACKGROUND")
  call(p.fill, "SetAllPoints", b)
  p.edge = K.edge(b, C.cardEdge, "BORDER")
  -- the mark at the left, centred on the name's line; a lock's level under it
  p.mark = K.mark(b)
  call(p.mark.frame, "SetPoint", "TOPLEFT", b, "TOPLEFT", 10, -6)
  p.need = K.text(b, "small", Skin().colour("red"))
  call(p.need, "SetPoint", "TOP", p.mark.frame, "BOTTOM", 0, -1)
  call(p.need, "SetJustifyH", "CENTER")
  -- the name: its left edge fixed, its right edge at the kind / chain cluster (an anchor frame centred on that
  -- line, 1 x the row's height), so the game cuts it; line two under it, to the card's right edge
  p.edgeR = CreateFrame("Frame", nil, b)
  call(p.edgeR, "SetSize", 1, Z.rowH)
  p.name = K.text(b, "name", C.text)
  call(p.name, "SetPoint", "TOPLEFT", b, "TOPLEFT", Z.nameX, -7)
  p.line = K.text(b, "line", C.dim)
  call(p.line, "SetPoint", "TOPLEFT", b, "TOPLEFT", Z.nameX, -28)
  call(p.line, "SetPoint", "TOPRIGHT", b, "TOPRIGHT", -12, -28)
  p.chainFs = K.text(b, "chain", C.gold)
  call(p.chainFs, "SetJustifyH", "CENTER")
  call(p.chainFs, "SetPoint", "RIGHT", b, "TOPRIGHT", -14, -16)
  p.chainBg = K.rect(b, { 0.13, 0.1, 0.06 }, "ARTWORK")
  call(p.chainBg, "SetPoint", "TOPLEFT", p.chainFs, "TOPLEFT", -4, 2)
  call(p.chainBg, "SetPoint", "BOTTOMRIGHT", p.chainFs, "BOTTOMRIGHT", 4, -1)
  p.chainEdge = {}
  for _, sd in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
    local t = K.rect(b, { 0.62, 0.48, 0.24 }, "ARTWORK", 1)
    if sd == "TOP" or sd == "BOTTOM" then
      call(t, "SetPoint", sd .. "LEFT", p.chainBg, sd .. "LEFT", 0, 0)
      call(t, "SetPoint", sd .. "RIGHT", p.chainBg, sd .. "RIGHT", 0, 0)
      call(t, "SetHeight", 1)
    else
      call(t, "SetPoint", "TOP" .. sd, p.chainBg, "TOP" .. sd, 0, 0)
      call(t, "SetPoint", "BOTTOM" .. sd, p.chainBg, "BOTTOM" .. sd, 0, 0)
      call(t, "SetWidth", 1)
    end
    p.chainEdge[#p.chainEdge + 1] = t
  end
  -- the chain sign (review U10): two links of 1 px rules in the plate's edge colour, left of "1/2" inside the plate
  -- (drawn with the kit's rects: no art file)
  p.chainSign = CreateFrame("Frame", nil, b)
  call(p.chainSign, "SetSize", Panel.SIGN_W, 7)
  p.chainSignParts = {}
  for i, xy in ipairs({ { 0, 0, 7, 5 }, { 4, -2, 7, 5 } }) do
    local x, y, w, h = xy[1], xy[2], xy[3], xy[4]
    local col = i == 1 and { 0.86, 0.7, 0.38 } or { 0.62, 0.48, 0.24 }
    for _, e in ipairs({ { x, y, w, 1 }, { x, y - h + 1, w, 1 }, { x, y, 1, h }, { x + w - 1, y, 1, h } }) do
      local t = K.rect(p.chainSign, col, "OVERLAY", i)
      call(t, "SetPoint", "TOPLEFT", p.chainSign, "TOPLEFT", e[1], e[2])
      call(t, "SetSize", e[3], e[4])
      p.chainSignParts[#p.chainSignParts + 1] = t
    end
  end
  -- the one-line row's level and XP columns (LIST3), right aligned in boxes of a stated width for their named face
  p.lvFs = K.text(b, "line", C.dim)
  call(p.lvFs, "SetJustifyH", "RIGHT")
  p.xpFs = K.text(b, "body", C.hubXp)
  K.font(p.xpFs, "body", 12)
  call(p.xpFs, "SetJustifyH", "RIGHT")
  call(p.name, "SetWordWrap", false)
  call(p.line, "SetWordWrap", false)
  p.kinds = { K.kind(b), K.kind(b) }
  -- tracked (env.tracked): a gold strip down the card's left edge, inside its border
  p.trackBar = K.rect(b, C.gold, "ARTWORK", 2)
  call(p.trackBar, "SetPoint", "TOPLEFT", b, "TOPLEFT", 1, -1)
  call(p.trackBar, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 1, 1)
  call(p.trackBar, "SetWidth", 3)
  call(p.trackBar, "Hide")
  call(b, "EnableMouse", true)
  local envFn = self.envFn
  -- the track box (owner, 2026-11-19: "I dont know how to change my tracked/untracked"): a drawn tick box at the right
  -- end of line two on a quest in your log, filled when the quest is tracked. A press on it is the row's own
  -- shift-click (Panel.rowClick with shift = true), so tracking is still reached from that one place and from a click.
  local tb = CreateFrame("Button", nil, b)
  p.trackBox = tb
  call(tb, "SetSize", Panel.TRACK_BOX, Panel.TRACK_BOX)
  call(tb, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 7)
  p.trackBoxBg = K.rect(tb, { 0.08, 0.07, 0.05 }, "BACKGROUND")
  call(p.trackBoxBg, "SetAllPoints", tb)
  p.trackBoxEdge = K.edge(tb, Panel.TRACK_EDGE, "BORDER")
  p.trackBoxOn = K.rect(tb, C.gold, "ARTWORK")
  call(p.trackBoxOn, "SetPoint", "TOPLEFT", tb, "TOPLEFT", 3, -3)
  call(p.trackBoxOn, "SetPoint", "BOTTOMRIGHT", tb, "BOTTOMRIGHT", -3, 3)
  call(tb, "EnableMouse", true)
  call(tb, "Hide")
  if isFn(tb.SetScript) then
    tb:SetScript("OnClick", function()
      local r = p.row
      if r then Panel.rowClick(st, r, envFn(), true) end
    end)
    tb:SetScript("OnEnter", function(me)
      p.hover = true
      p.repaint()
      K.edgeColour(p.trackBoxEdge, C.gold)
      if p.row then tip(me, Panel.trackTip(p.row, envFn())) end
    end)
    tb:SetScript("OnLeave", function()
      p.hover = false
      p.repaint()
      K.edgeColour(p.trackBoxEdge, Panel.TRACK_EDGE)
      untip()
    end)
  end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function()
      local r = p.row
      if r then Panel.rowClick(st, r, envFn(), Panel.shiftDown()) end
    end)
    b:SetScript("OnEnter", function(me)
      p.hover = true
      p.repaint()
      if p.row then
        st:setHover(p.row.id)          -- the window rings that quest's places (LIST2)
        tip(me, Panel.questTip(p.row, envFn()))
      end
    end)
    b:SetScript("OnLeave", function()
      p.hover = false
      p.repaint()
      if p.row and st.hover == p.row.id then st:setHover(false) end
      untip()
    end)
  end
  -- lit: the mouse on this card, or state.hover is its quest (a spot on the map under the mouse, LIST2)
  function p.repaint()
    local sel = p.row and p.row.id == st.sel
    p.lit = (p.hover == true or (p.row ~= nil and st.hover ~= false and st.hover == p.row.id)) and true or false
    K.fill(p.fill, sel and C.cardSel or (p.lit and C.cardHover or C.card))
    K.edgeColour(p.edge, sel and C.cardSelEdge or C.cardEdge)
  end
  self.rowPool[i] = p
  return p
end

-- measured width of a font string (the game's own measure of its text in its face), nil when the client cannot say.
-- Cached per font (file, size, flags), the font string's set width and the text (review L14: every wheel notch measured
-- and cut every row again); Panel.setRowSize clears it, a new font is a new key, and it is emptied past MEASURE_MAX.
local MEASURE_FNS = { "GetUnboundedStringWidth", "GetStringWidth" }
Panel.MEASURE_MAX = 4000
local mc = { w = {}, fit = {}, n = 0, hits = 0, misses = 0 }
Panel.measures = mc
function Panel.clearMeasures() mc.w, mc.fit, mc.n = {}, {}, 0 end
local function rawMeasure(fs)
  for _, m in ipairs(MEASURE_FNS) do
    if isTable(fs) and isFn(fs[m]) then
      local ok, w = pcall(fs[m], fs)
      if ok and type(w) == "number" and w > 0 then return w end
    end
  end
  return nil
end
local function fontKey(fs)
  local ok, file, size, flags = call(fs, "GetFont")
  local okW, w = call(fs, "GetWidth")
  return (ok and (tostring(file) .. "|" .. tostring(size) .. "|" .. tostring(flags)) or "?") .. "|"
    .. tostring(okW and type(w) == "number" and floor(w + 0.5) or "?")
end
local function remember(which, key, v)            -- which: "w" | "fit"
  if mc.n >= Panel.MEASURE_MAX then Panel.clearMeasures() end
  mc.n = mc.n + 1
  mc[which][key] = v
end
local function measure(fs)
  if not isTable(fs) then return nil end
  local okT, text = call(fs, "GetText")
  if not okT or type(text) ~= "string" then return rawMeasure(fs) end
  local key = fontKey(fs) .. "\1" .. text
  local hit = mc.w[key]
  if hit ~= nil then mc.hits = mc.hits + 1 return hit or nil end
  mc.misses = mc.misses + 1
  local w = rawMeasure(fs)
  remember("w", key, w or false)
  return w
end
Panel.measure = measure

-- Panel.fitText(fs, text, maxW) -> the text set, cut. Sets text on fs; when the game measures it wider than maxW,
-- shortens it (whole letters, UTF-8 safe) with "..." until it measures within maxW, as the game itself would cut it,
-- so a cut is ours and visible to the tests. No measure: the text as it is. The answer is cached per font, text and
-- maxW (review L14).
function Panel.fitText(fs, text, maxW)
  text = tostring(text or "")
  if not maxW then call(fs, "SetText", text) return text, false end
  local key = fontKey(fs) .. "\1" .. tostring(floor(maxW + 0.5)) .. "\1" .. text
  local hit = mc.fit[key]
  if hit then
    mc.hits = mc.hits + 1
    call(fs, "SetText", hit[1])
    return hit[1], hit[2]
  end
  local best, cut = Panel.fitNow(fs, text, maxW)
  remember("fit", key, { best, cut })
  return best, cut
end
function Panel.fitNow(fs, text, maxW)
  call(fs, "SetText", text)
  local w = maxW and measure(fs) or nil
  if not w or w <= maxW then return text, false end
  local starts = {}
  for pos in text:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do starts[#starts + 1] = pos end
  local function cutAt(k)                           -- the first k letters and "..."
    local stop = starts[k + 1] and (starts[k + 1] - 1) or #text
    return (text:sub(1, stop):gsub("[%s%p]+$", "")) .. "..."
  end
  local lo, hi, best = 0, #starts - 1, "..."
  while lo <= hi do
    local mid = floor((lo + hi) / 2)
    local t = cutAt(mid)
    call(fs, "SetText", t)
    local mw = measure(fs)
    if mw and mw <= maxW then best, lo = t, mid + 1 else hi = mid - 1 end
  end
  call(fs, "SetText", best)
  return best, true
end

-- One row. R = the row size (Panel.ROW): roomy is the two-line card (the name, line two under it, the kind and chain
-- cluster at the top right, the track box at the bottom right); compact and normal are one line (the mark, the name,
-- its second half in dim, then from the right: the track box, XP, level, the chain badge, the kind symbols).
function P:paintRow(p, r, y, width, env, base, R)
  local K, Z = Skin(), Panel.SIZE
  R = R or Panel.row()
  local one = R.one == true
  local b = p.b
  p.row = r
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", self.list, "TOPLEFT", 8, -y)
  call(b, "SetSize", width, R.h)
  call(b, "Show")
  p.repaint()
  local tracked = Panel.tracked(r, env)
  local trackC, trackFrom = nil, nil
  if tracked == true then
    local fromMarks
    trackC, fromMarks = Panel.trackColour(r, env, self.state.zone)
    trackFrom = fromMarks and "marks" or "gold"
    K.fill(p.trackBar, trackC)
  end
  call(p.trackBar, "SetShown", tracked == true)
  -- the track box: on a quest in your log whose tracked state is known and can be changed
  local boxed = tracked ~= nil and Panel.canTrack(r, env)
  call(p.trackBox, "SetShown", boxed)
  call(p.trackBox, "ClearAllPoints")
  if one then
    call(p.trackBox, "SetSize", R.box, R.box)
    call(p.trackBox, "SetPoint", "RIGHT", b, "RIGHT", -8, 0)
  else
    call(p.trackBox, "SetSize", Panel.TRACK_BOX, Panel.TRACK_BOX)
    call(p.trackBox, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 7)
  end
  if boxed then
    K.fill(p.trackBoxOn, trackC or K.C.gold)
    call(p.trackBoxOn, "SetShown", tracked == true)
  end
  local m = isTable(r.mark) and r.mark or {}
  -- a quest Candle cannot judge is drawn at half strength (with its reason in line two)
  call(b, "SetAlpha", m.unsure == true and 0.5 or 1)
  local col = K.colour(m.colour or "yellow")
  -- A quest in your log that is not finished is a "!" on its row; only a ready one is a "?" (owner, 2026-11-19: "Those
  -- can still be ! as in your log and not having a ? is implied to be not finished"). The grey "?" is for the MAP: a
  -- person who takes a quest that is not finished yet.
  -- The "!" or "?" is yellow whatever the difficulty; the name keeps the difficulty colour (P2-043, Panel.iconColour).
  local icon = Panel.iconColour(m)
  local how = p.mark:Set(m.mark == "progress" and "take" or m.mark or "take", icon, R.mark)
  call(p.mark.frame, "ClearAllPoints")
  if one then call(p.mark.frame, "SetPoint", "LEFT", b, "LEFT", 8, 0)
  else call(p.mark.frame, "SetPoint", "TOPLEFT", b, "TOPLEFT", 10, -6) end
  if m.mark == "lock" and m.need and not one then
    call(p.need, "SetText", tostring(m.need))
    call(p.need, "Show")
  else
    call(p.need, "Hide")
  end
  if p.face ~= R.name then K.font(p.name, R.name); p.face = R.name end
  call(p.name, "SetText", r.name or "")
  call(p.name, "SetTextColor", col[1], col[2], col[3], (m.mark == "done" or m.mark == "never") and 0.75 or 1)
  local line = Panel.lineOf(r, base)
  local half = one and Panel.halfOf(r, line) or nil
  call(p.line, "SetText", one and half or line)
  local drawn = { mark = m.mark, colour = m.colour, icon = icon, markHow = how, kinds = {}, chain = nil, id = r.id, name = r.name,
    line = line, half = half, alpha = m.unsure == true and 0.5 or 1, unknown = r.unknown == true or nil, tracked = tracked == true or nil,
    trackColour = trackC, trackFrom = trackFrom, lit = p.lit == true or nil, size = R.key, goal = (r.goal ~= nil) or nil,
    trackBox = boxed and (tracked == true and "on" or "off") or nil }

  -- the right side: one line has the level and XP columns (XP at the very right, the track box right of it)
  local edge = nil          -- the leftmost thing drawn at the right (the second half ends there)
  local used = 0            -- units the right side takes (stated sizes and measured text), for the name's share
  if one then
    local xpT, lvT = Panel.xpText(r), Panel.levelText(r)
    call(p.xpFs, "ClearAllPoints")
    call(p.xpFs, "SetWidth", Panel.XP_W)
    if boxed then call(p.xpFs, "SetPoint", "RIGHT", p.trackBox, "LEFT", -6, 0)
    else call(p.xpFs, "SetPoint", "RIGHT", b, "RIGHT", -10, 0) end
    call(p.xpFs, "SetText", xpT)
    call(p.xpFs, "Show")
    call(p.lvFs, "ClearAllPoints")
    call(p.lvFs, "SetWidth", Panel.LV_W)
    call(p.lvFs, "SetPoint", "RIGHT", p.xpFs, "LEFT", -4, 0)
    call(p.lvFs, "SetText", lvT)
    K.ink(p.lvFs, K.questLevelColour(m.levelColour or m.colour or "yellow"))
    call(p.lvFs, "Show")
    edge = p.lvFs
    used = (boxed and (8 + R.box + 6) or 10) + Panel.XP_W + 4 + Panel.LV_W
    drawn.xp, drawn.lv = xpT, lvT
  else
    call(p.xpFs, "Hide"); call(p.lvFs, "Hide")
  end
  -- the chain badge: the sign and "1/2" on a plate (its tooltip and the row's say "step 1 of 2")
  call(p.chainFs, "ClearAllPoints")
  local signW = Panel.SIGN_W
  if r.chain and r.chain.text then
    call(p.chainFs, "SetText", r.chain.text)
    if one then call(p.chainFs, "SetPoint", "RIGHT", edge, "LEFT", -10, 0)
    else call(p.chainFs, "SetPoint", "RIGHT", b, "TOPRIGHT", -14, -16) end
    call(p.chainSign, "ClearAllPoints")
    call(p.chainSign, "SetPoint", "RIGHT", p.chainFs, "LEFT", -3, 0)
    call(p.chainBg, "ClearAllPoints")
    call(p.chainBg, "SetPoint", "TOPLEFT", p.chainFs, "TOPLEFT", -(4 + signW + 3), 2)
    call(p.chainBg, "SetPoint", "BOTTOMRIGHT", p.chainFs, "BOTTOMRIGHT", 4, -1)
    call(p.chainFs, "Show"); call(p.chainBg, "Show"); call(p.chainSign, "Show")
    for _, t in ipairs(p.chainEdge) do call(t, "Show") end
    local cw = measure(p.chainFs)
    if used then
      if cw then used = used + 10 + cw + 4 + signW + 7 else used = nil end
    end
    edge = p.chainBg
    drawn.chain = r.chain.text
    drawn.chainWords = Panel.chainWords(r.chain)
  else
    call(p.chainFs, "Hide"); call(p.chainBg, "Hide"); call(p.chainSign, "Hide")
    for _, t in ipairs(p.chainEdge) do call(t, "Hide") end
  end
  local ks = r.kinds or {}
  local n = min(2, #ks)
  for i = 2, 1, -1 do
    local kw = p.kinds[i]
    call(kw.frame, "ClearAllPoints")
    if i <= n then
      local k = ks[i]
      drawn.kinds[i] = { key = k.key, how = kw:Set(k, R.kind) }
      call(kw.frame, "Show")
    else
      call(kw.frame, "Hide")
    end
  end
  for i = n, 1, -1 do
    local kw = p.kinds[i]
    if edge == p.chainBg then call(kw.frame, "SetPoint", "RIGHT", p.chainBg, "LEFT", -6, 0)
    elseif edge then call(kw.frame, "SetPoint", "RIGHT", edge, "LEFT", -4, 0)
    else call(kw.frame, "SetPoint", "RIGHT", b, "TOPRIGHT", -12, -16) end
    edge = kw.frame
    if used then used = used + R.kind + 6 end
  end

  call(p.name, "ClearAllPoints")
  call(p.line, "ClearAllPoints")
  call(p.edgeR, "ClearAllPoints")
  if one then
    -- the name from the mark's right; the second half anchored to the name's right edge and ending at the right side
    local nameX = 8 + R.mark + 7
    call(p.name, "SetPoint", "LEFT", b, "LEFT", nameX, 0)
    -- measured free of the last paint's width (a pooled row; GetStringWidth may answer within a set width)
    call(p.name, "SetWidth", 0)
    call(p.line, "SetWidth", 0)
    local room = used and (width - nameX - used - 8) or nil
    if half ~= "" then
      -- the name keeps its own width (the game's measure of it): what the second half leaves, and at least NAME_SHARE
      -- of the room when the right side's size is known; past that it is shortened with "..." by its measure
      local nw, hw = measure(p.name), measure(p.line)
      local cap = room and max(floor(room * Panel.NAME_SHARE), floor(room - (hw or room) - 8)) or nil
      drawn.fit = { name = nw, half = hw, room = room, cap = cap }
      if nw and cap and nw > cap then
        Panel.fitText(p.name, r.name or "", max(40, cap))
        nw = measure(p.name) or cap
        drawn.nameCut = true
      end
      if nw then call(p.name, "SetWidth", nw + 2) end
      if room and nw then
        local _, cutH = Panel.fitText(p.line, half, max(20, room - nw - 2 - 8))
        drawn.halfCut = cutH or nil
      end
      call(p.line, "SetPoint", "LEFT", p.name, "RIGHT", 8, 0)
      if edge then call(p.line, "SetPoint", "RIGHT", edge, "LEFT", -8, 0)
      else call(p.line, "SetPoint", "RIGHT", b, "RIGHT", -10, 0) end
      call(p.line, "Show")
    else
      if room then
        local _, cutN = Panel.fitText(p.name, r.name or "", room)
        drawn.nameCut = cutN or nil
      end
      if edge then call(p.name, "SetPoint", "RIGHT", edge, "LEFT", -8, 0)
      else call(p.name, "SetPoint", "RIGHT", b, "RIGHT", -10, 0) end
      call(p.line, "Hide")
    end
  else
    call(p.name, "SetWidth", 0)
    call(p.name, "SetPoint", "TOPLEFT", b, "TOPLEFT", Z.nameX, -7)
    -- line two under the name, to the card's right edge (it stops short of the track box)
    call(p.line, "SetPoint", "TOPLEFT", b, "TOPLEFT", Z.nameX, -28)
    call(p.line, "SetPoint", "TOPRIGHT", b, "TOPRIGHT", boxed and -(Panel.TRACK_BOX + 16) or -12, -28)
    call(p.line, "Show")
    -- both lines shortened with "..." by their measure (the cluster's size measured too) when the game can measure
    if used then
      local _, cutN = Panel.fitText(p.name, r.name or "", width - Z.nameX - used - 14 - 8)
      drawn.nameCut = cutN or nil
    end
    Panel.fitText(p.line, line, width - Z.nameX - (boxed and (Panel.TRACK_BOX + 16) or 12))
    local right = edge
    if right then
      -- the anchor frame is centred on the cluster's line (16 below the card's top), so its top is 7 above the card
      call(p.edgeR, "SetPoint", "RIGHT", right, "LEFT", right == p.chainBg and -6 or -8, 0)
      call(p.name, "SetPoint", "TOPRIGHT", p.edgeR, "TOPLEFT", 0, -(7 + Z.rowH / 2 - 16))
    else
      call(p.name, "SetPoint", "TOPRIGHT", b, "TOPRIGHT", -12, -7)
    end
  end
  return drawn
end

function P:headWidget(i)
  local p = self.headPool[i]
  if p then return p end
  local K, C = Skin(), Skin().C
  local st = self.state
  local b = CreateFrame("Button", nil, self.list)
  p = { b = b }
  p.title = K.text(b, "head", C.dim)
  call(p.title, "SetPoint", "LEFT", b, "LEFT", 6, -1)
  p.n = K.text(b, "head", C.gold)
  call(p.n, "SetPoint", "LEFT", p.title, "RIGHT", 6, 0)
  p.rule = K.rect(b, C.line, "BORDER")
  call(p.rule, "SetPoint", "LEFT", p.n, "RIGHT", 8, 0)
  call(p.rule, "SetPoint", "RIGHT", b, "RIGHT", -2, 0)
  call(p.rule, "SetHeight", 1)
  call(b, "EnableMouse", true)
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() if p.key then st:toggleFold(p.key) end end)
  end
  self.headPool[i] = p
  return p
end

-- A zone group's header in "In your log, elsewhere": its fold sign, the zone's name, the count, a rule. Two click
-- targets: the header (folds the group) and the name, a link of its own on top (goes to that zone; a group with no
-- zone has a plain name that does nothing of its own, so a click on it folds the group).
function P:groupWidget(i)
  local p = self.groupPool[i]
  if p then return p end
  local K, C = Skin(), Skin().C
  local st = self.state
  local b = CreateFrame("Button", nil, self.list)
  p = { b = b, key = false, zone = false, sub = false, foldKey = false }
  p.fold = K.text(b, "head", C.dim)
  call(p.fold, "SetPoint", "LEFT", b, "LEFT", 14, 0)
  p.link, p.nameFs = K.link(b, "line", C.gold, function() if p.zone then st:setZone(p.zone, "pick") end end)
  call(p.nameFs, "SetPoint", "LEFT", p.fold, "RIGHT", 6, 0)
  p.n = K.text(b, "head", C.dim)
  call(p.n, "SetPoint", "LEFT", p.nameFs, "RIGHT", 8, 0)
  p.rule = K.rect(b, C.line, "BORDER")
  call(p.rule, "SetPoint", "LEFT", p.n, "RIGHT", 8, 0)
  call(p.rule, "SetPoint", "RIGHT", b, "RIGHT", -2, 0)
  call(p.rule, "SetHeight", 1)
  call(b, "EnableMouse", true)
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function()
      if p.foldKey then st:toggleFold(p.foldKey)            -- "Low level" (LIST3)
      elseif p.key and not p.sub then st:toggleGroup(p.key) end
    end)
  end
  if isFn(p.link.SetScript) then
    p.link:SetScript("OnEnter", function(me)
      if p.zone then tip(me, { { text = "Show " .. tostring(p.name) .. " on the map", colour = C.gold } }) end
    end)
    p.link:SetScript("OnLeave", function() untip() end)
  end
  self.groupPool[i] = p
  return p
end

function P:paintGroup(p, it, top, width)
  local C = Skin().C
  p.key, p.zone, p.name, p.sub, p.foldKey = it.key, it.zone or false, it.name, it.sub or false, it.foldKey or false
  call(p.b, "ClearAllPoints")
  call(p.b, "SetPoint", "TOPLEFT", self.list, "TOPLEFT", 8, -top)
  call(p.b, "SetSize", width, Panel.SIZE.groupH - 2)
  call(p.b, "Show")
  -- a LIST2 header (it.sub: a hand-in place, an area) does not fold: no sign, its name in the cards' text colour, the
  -- header takes no click (the wheel reaches the list). "Low level" (it.foldKey, LIST3) folds: sign and click.
  local folds = (not it.sub) or it.foldKey ~= nil
  call(p.fold, "SetText", folds and (it.folded and "+" or "-") or "")
  call(p.nameFs, "SetText", tostring(it.name or ""))
  Skin().ink(p.nameFs, (it.zone and not it.sub) and C.gold or C.text)
  call(p.link, "EnableMouse", it.zone ~= nil and not it.sub)
  call(p.b, "EnableMouse", folds)
  local n = tostring(it.n)
  if (it.ready or 0) > 0 then n = n .. SEP .. it.ready .. " ready" end
  call(p.n, "SetText", n)
  return { key = it.key, name = it.name, zone = it.zone, n = it.n, ready = it.ready, folded = it.folded == true, count = n,
    sub = it.sub, foldKey = it.foldKey }
end

function P:noteWidget()
  if self.noteFs then return self.noteFs end
  self.noteFs = Skin().text(self.list, "line", Skin().C.dim)
  call(self.noteFs, "SetWordWrap", true)
  return self.noteFs
end

-- the head: the zone, ONE count, the chip, the marker filter -> its height
function P:paintHead(env, info)
  local st, K = self.state, Skin()
  call(self.zoneTitle, "SetText", st.zone and zoneName(st.zone, env) or "No zone")
  local now = (info.log or 0) + (info.take or 0)
  local countText = now .. " for you now" .. SEP .. (info.total or 0) .. " in the zone"
  call(self.count, "SetText", countText)
  local logText = Panel.logCount(env)
  call(self.logCount, "SetText", logText or "")
  call(self.logCount, "SetShown", logText ~= nil)
  K.setOn(self.allChip, st.all)
  local headH = 74
  -- the filter bar under the chip's line: laid out at the head's width, its height read from its own Layout
  local barH = 0
  if self.filters then
    local w = max(80, self.w - 1 - 24)
    local okL, h = pcall(self.filters.Layout, w)
    barH = okL and tonumber(h) or 0
    if barH < 0 then barH = 0 end
    call(self.filters.frame, "SetShown", barH > 0)
    if barH > 0 then headH = 68 + floor(barH + 0.5) + 6 end
  end
  self.filterH = barH
  local specNote = self.filters and isTable(info) and type(info.specNote) == "string" and info.specNote or nil
  if self.specNoteFs then
    call(self.specNoteFs, "ClearAllPoints")
    call(self.specNoteFs, "SetPoint", "TOPLEFT", self.head, "TOPLEFT", 14, -(headH - 2))
    call(self.specNoteFs, "SetPoint", "TOPRIGHT", self.head, "TOPRIGHT", -14, -(headH - 2))
    call(self.specNoteFs, "SetText", specNote or "")
    call(self.specNoteFs, "SetShown", specNote ~= nil)
    if specNote then headH = headH + 18 end
  end
  call(self.filterFs, "ClearAllPoints")
  call(self.filterFs, "SetPoint", "TOPLEFT", self.head, "TOPLEFT", 14, -(headH - 2))
  if st.filter then
    call(self.filterFs, "SetText", "Showing: " .. tostring(st.filterName or "one place"))
    call(self.filterFs, "Show"); call(self.filterAll, "Show"); call(self.filterAllFs, "Show")
    headH = headH + 22
  else
    call(self.filterFs, "Hide"); call(self.filterAll, "Hide"); call(self.filterAllFs, "Hide")
  end
  call(self.head, "SetHeight", headH)
  self.headH = headH
  self.view.head = { zone = st.zone and zoneName(st.zone, env) or nil, count = countText, all = st.all,
    filter = st.filter and st.filterName or nil, log = logText, bar = self.filters and barH or nil,
    spec = Panel.specText(st, env), specNote = specNote, rowSize = Panel.rowSize() }
end

function P:placeList(env)
  local Z = Panel.SIZE
  env = env or self.envFn()
  local st = self.state
  local items = self.items_ or {}
  local listW, listH = self.w - 1, self.h - self.top - (self.headH or 74) - 4
  self.counts.listPlace = self.counts.listPlace + 1
  local total = 6
  for _, it in ipairs(items) do total = total + it.h end
  local maxOff = max(0, total - listH)
  if st.listOff > maxOff then st.listOff = maxOff end
  local off = st.listOff
  local y, nr, nh, ng = 6, 0, 0, 0
  local drawnRows, drawnHeads, drawnGroups, drawnSubs = {}, {}, {}, {}
  local cardW = listW - 16 - 6
  call(self:noteWidget(), "Hide")
  for _, it in ipairs(items) do
    local top = y - off
    local gap = it.gap or Z.gap
    local whole = top >= 0 and top + it.h - gap <= listH
    local partly = self.clips == true and top + it.h > 0 and top < listH   -- cut by the list's own edge
    if whole or partly then
      -- the part of a cut item outside the list takes no click (review WN11: the list cuts the drawing at its edge;
      -- whether the client also cuts the mouse is not recorded, so the click area is made no larger than what shows)
      local cutTop, cutBottom = max(0, -top), max(0, top + it.h - gap - listH)
      if it.kind == "row" then
        nr = nr + 1
        local p = self:rowWidget(nr)
        local d = self:paintRow(p, it.row, top, cardW, env, it.base, Panel.ROW[it.size or ""] or nil)
        d.under = it.under
        call(p.b, "SetHitRectInsets", 0, 0, cutTop, cutBottom)
        d.cut = { cutTop, cutBottom }
        drawnRows[#drawnRows + 1] = d
      elseif it.kind == "group" then
        ng = ng + 1
        local p = self:groupWidget(ng)
        local dg = self:paintGroup(p, it, top, cardW)
        -- the elsewhere zone groups in view.groups; LIST2's headers (a hand-in place, an area) in view.subs
        if it.sub then dg.cut = { cutTop, cutBottom }; drawnSubs[#drawnSubs + 1] = dg
        else drawnGroups[#drawnGroups + 1] = dg end
        call(p.b, "SetHitRectInsets", 0, 0, cutTop, cutBottom)
        call(p.link, "SetHitRectInsets", 0, 0, cutTop > 0 and Panel.SIZE.groupH or 0, cutBottom > 0 and Panel.SIZE.groupH or 0)
      elseif it.kind == "head" then
        nh = nh + 1
        local p = self:headWidget(nh)
        call(p.b, "SetHitRectInsets", 0, 0, cutTop, cutBottom)
        p.key = it.key
        call(p.b, "ClearAllPoints")
        call(p.b, "SetPoint", "TOPLEFT", self.list, "TOPLEFT", 8, -top)
        call(p.b, "SetSize", cardW, Z.headH - 2)
        call(p.b, "Show")
        local title = tostring(it.title):upper()
        -- every heading that folds says so (P2-043: "In your log" and "You can take" had no sign); "Elsewhere" of a
        -- search (key "find") does not fold
        local sign = it.key ~= "find" and (it.folded and "+" or "-") or nil
        if sign then title = sign .. " " .. title end
        call(p.title, "SetText", title)
        call(p.n, "SetText", tostring(it.n))
        drawnHeads[#drawnHeads + 1] = { key = it.key, title = it.title, n = it.n, folded = it.folded == true, sign = sign }
      else
        local fs = self:noteWidget()
        call(fs, "ClearAllPoints")
        call(fs, "SetPoint", "TOPLEFT", self.list, "TOPLEFT", 16, -(top + 6))
        call(fs, "SetWidth", listW - 40)
        call(fs, "SetText", it.text)
        call(fs, "Show")
      end
    end
    y = y + it.h
  end
  for i = nr + 1, #self.rowPool do call(self.rowPool[i].b, "Hide"); self.rowPool[i].row = nil end
  for i = nh + 1, #self.headPool do call(self.headPool[i].b, "Hide") end
  for i = ng + 1, #self.groupPool do call(self.groupPool[i].b, "Hide"); self.groupPool[i].key = false end
  -- a thin scroll bar of ours
  if total > listH then
    local th = max(24, floor(listH * listH / total))
    local ty = floor((listH - th) * off / max(1, maxOff))
    for _, t in ipairs({ self.track, self.thumb }) do call(t, "ClearAllPoints"); call(t, "Show") end
    call(self.track, "SetPoint", "TOPRIGHT", self.list, "TOPRIGHT", -3, -2)
    call(self.track, "SetSize", Panel.SCROLL_W, listH - 4)
    call(self.thumb, "SetPoint", "TOPRIGHT", self.list, "TOPRIGHT", -3, -2 - ty)
    call(self.thumb, "SetSize", Panel.SCROLL_W, max(8, th - 4))
  else
    call(self.track, "Hide"); call(self.thumb, "Hide")
  end
  self.view.rows, self.view.heads, self.view.groups, self.view.listTotal = drawnRows, drawnHeads, drawnGroups, total
  self.view.subs = drawnSubs
  self.view.listOff, self.view.listMax, self.view.clips = off, maxOff, self.clips == true
end

-- the box ---------------------------------------------------------------------------------------------------------

function P:sheetGeometry()
  local Z = Panel.SIZE
  local sideW, sideH = self.w, self.h - self.top
  local pad = Z.sheetPad
  local sheetW = sideW - 1 - 18
  local sheetH = sideH - Z.boxBar - 4 - 9 - ((self.footH or 0) > 0 and (self.footH + Z.footGap) or 0)
  return pad, sheetW - 2 * pad - 6, sheetH
end

-- The foot (QuestSheet.actions' bar): painted on every box paint (not on a wheel notch: it does not scroll); the
-- sheet's bottom is set above its height (0 = no foot: the sheet reaches the box's bottom as before).
function P:paintFoot(env)
  local Z = Panel.SIZE
  local bar, h = self.foot, 0
  if bar then
    local w = self.w - 1 - 18
    local ok, got = pcall(bar.paint, bar, self.state.sel, env, w)
    h = ok and tonumber(got) or 0
    if h < 0 then h = 0 end
    h = floor(h + 0.5)
    if not ok then self.footErr = tostring(got) end
    if h > 0 then
      call(bar.frame, "SetHeight", h)
      call(bar.frame, "Show")
    else
      call(bar.frame, "Hide")
    end
  end
  if h ~= self.footH or not self.sheetSet then
    self.footH, self.sheetSet = h, true
    call(self.sheet, "ClearAllPoints")
    call(self.sheet, "SetPoint", "TOPLEFT", self.boxHost, "TOPLEFT", 9, -Z.boxBar - 4)
    call(self.sheet, "SetPoint", "BOTTOMRIGHT", self.boxHost, "BOTTOMRIGHT", -9, 9 + (h > 0 and (h + Z.footGap) or 0))
  end
  self.view.foot = bar and { h = h, id = self.state.sel } or nil
  return h
end

-- the content moved to the scroll offset (clamped) and the sheet's scroll bar
function P:scrollSheet()
  if self.hubMode then return self:hubScroll() end     -- the quest's page beside the map (S15): its own sheet
  local st = self.state
  local pad, _, sheetH = self:sheetGeometry()
  local total = self.boxTotal
  local maxOff = max(0, total - sheetH)
  if st.boxOff > maxOff then st.boxOff = maxOff end
  call(self.content, "SetPoint", "TOPLEFT", self.sheet, "TOPLEFT", pad, -(pad - st.boxOff))
  -- the giver's picture (QuestSheet, P2-037) goes while the page is scrolled past it
  local pt = self.painter
  if isTable(pt) and isFn(pt.scrolled) then pcall(pt.scrolled, pt, st.boxOff) end
  if total > sheetH then
    local th = max(20, floor(sheetH * sheetH / total))
    call(self.sheetBar, "ClearAllPoints")
    call(self.sheetBar, "SetPoint", "TOPRIGHT", self.sheet, "TOPRIGHT", -3, -floor((sheetH - th) * st.boxOff / max(1, maxOff)))
    call(self.sheetBar, "SetSize", 3, th)
    call(self.sheetBar, "Show")
  else
    call(self.sheetBar, "Hide")
  end
  self.counts.boxPaint = self.counts.boxPaint + 1
end

function P:paintBox(env, rebuild)
  if self.hubMode then return self:hubPaintBox(env, rebuild) end   -- the quest's page beside the map (S15)
  local st = self.state
  local L = NS.Box
  if rebuild or not self.blocks then
    local blocks
    if isTable(L) and isFn(L.boxBlocks) then
      local ok, bl = pcall(L.boxBlocks, st.sel, env, st:isMore(), { chainAll = st.chainAll })
      if ok and isTable(bl) then blocks = bl else blocks = { { kind = "note", text = "The quest box could not be drawn: " .. tostring(bl) } } end
    else
      blocks = { { kind = "note", text = "The quest box needs Box.lua." } }
    end
    self.blocks = blocks
    self.counts.boxBuild = self.counts.boxBuild + 1
  end
  Skin().setLabel(self.moreBtn, st:isMore() and "Fewer details" or "More details")
  self:paintFoot(env)
  local pad, W = self:sheetGeometry()
  call(self.content, "ClearAllPoints")
  call(self.content, "SetSize", W, 10)
  call(self.content, "SetPoint", "TOPLEFT", self.sheet, "TOPLEFT", pad, -(pad - st.boxOff))
  local y = self.painter:paint(self.blocks, W, env)
  self.boxTotal = y + 2 * pad
  if not rebuild then self.counts.boxLayout = self.counts.boxLayout + 1 end   -- a new size: laid out, not asked again
  self:scrollSheet()                                -- counts this paint once (boxPaint)
  self.view.box = self.blocks
  self.view.boxTotal = self.boxTotal
end

---------------------------------------------------------------------------------------------------------------
-- The quest's page beside the map (the one window, slice S15, ticket M1-074; notes/hub-quest-side.md). NOT seen in
-- game. With the window's hub layout applied (NS.Window.hubShown(), else NS.Hub.on()), the box is the hub's: "< Your
-- quests" on a line of its own on top (st:back(): the cards again), "More details" at its right, Candle's own quest
-- page (QuestSheet, its own painter on its own frames) on the hub's dark ground at most Panel.HUB.read wide from
-- the column's left margin, scrolling inside it, and QuestSheet.actions' Abandon / Share / Track bar at its foot, the
-- same bar as before, only placed. Nothing of it is made until the hub look is first wanted; with the hub off the
-- box is exactly as before (hubSync answers at once, every other line here is reached only through self.hubMode).
---------------------------------------------------------------------------------------------------------------
Panel.HUB = { head = 40, padX = 14, padTop = 12, padBottom = 16, read = 620, minRead = 120, footPad = 8, chipY = 9,
  scrollW = 3, wheel = 48, thumbMin = 20 }
-- Our words (the owner has not read them): the top line's chip on the map, and beside another view (All quests ...)
Panel.HUB_WORDS = { back = "< Your quests", close = "< Close", more = "More details", fewer = "Fewer details" }
-- The page's parchment ink read as the hub's colour roles (Skin.lua, hub*): the hub's painter is given a palette
-- (QuestSheet.create's host.palette) and reads it in place of Skin.C; Skin.C itself is never written
Panel.HUB_INK = { ink = "hubText", inkTitle = "hubGold", inkDim = "hubDim", inkRule = "hubLine2", link = "hubBlue",
  inkWarn = "hubRed", inkOk = "hubGreen", inkBad = "hubRed" }
-- A block of another file (QuestSheet.block: "Needs and opens") still paints in Skin.C's parchment ink: it gets a card
-- of a dimmed paper under it (Skin.C.paper at about 85 % over the hub's ground; GraphBox's inks on it, by WCAG:
-- ink 7.3:1, link 4.9:1, inkDim 3.2:1)
Panel.HUB_CARD = { 0.761, 0.682, 0.525 }
-- Extension folds stay separate from the old window. The two compact quest
-- sections now keep their own per-quest folds in their GraphBox controls.
Panel.HUB_FOLD = {}
Panel.hubFold = nil                                    -- the hub's folds while the old look is on (nil: HUB_FOLD)

-- Is the one window's layout on? The window's own answer when it has one (the layout applied now), else the switch.
function Panel.hubLook()
  local W = NS.Window
  if isTable(W) and isFn(W.hubShown) then
    local ok, on = pcall(W.hubShown)
    return ok and on == true
  end
  local H = NS.Hub
  if isTable(H) and isFn(H.on) then
    local ok, on = pcall(H.on)
    return ok and on == true
  end
  return false
end

-- The hub painter's palette: the hub's colours under the page's names, every other name Skin.C's (read through)
function Panel.hubPalette()
  local C, pal = Skin().C, {}
  for k, v in pairs(Panel.HUB_INK) do
    if isTable(C[v]) then pal[k] = C[v] end
  end
  return setmetatable(pal, { __index = C })
end

-- A block's frame -> its dimmed paper card (a texture of ours, shown and hidden with the frame)
local cards = setmetatable({}, { __mode = "k" })
function Panel.hubCard(parent)
  if not isTable(parent) then return nil end
  local t = cards[parent]
  if not t and isFn(parent.CreateTexture) then
    local ok, made = pcall(Skin().rect, parent, Panel.HUB_CARD, "BACKGROUND")
    if ok then t = made; cards[parent] = t; call(t, "SetAllPoints", parent) end
  end
  call(t, "Show")
  return t
end

-- QuestSheet.folded swapped with the look (kept in place: the same table, its keys exchanged). on: the old window's
-- folds put aside, the hub's put in; off: the hub's kept in Panel.hubFold, the old window's put back as they were.
local foldAside = nil                                  -- the old window's folds while the hub look is on
function Panel.hubFoldSwap(on)
  local F = isTable(NS.QuestSheet) and NS.QuestSheet.folded
  if not isTable(F) or (on and foldAside) or (not on and not foldAside) then return end
  local from, into = {}, on and (Panel.hubFold or Panel.HUB_FOLD) or foldAside
  for k, v in pairs(F) do from[k] = v end
  for k in pairs(from) do F[k] = nil end
  for k, v in pairs(into) do F[k] = v end
  if on then foldAside = from else Panel.hubFold, foldAside = from, nil end
end

-- The hub's frames, made once, the first time the look is wanted. -> true when made
function P:hubBuild()
  if self.hub then return true end
  if self.hubErr then return false end
  local ok, err = pcall(function()
    local K, C, st, Z = Skin(), Skin().C, self.state, Panel.HUB
    local box = self.boxHost
    local H = {}
    H.ground = K.rect(box, C.hubWin or C.panel, "BACKGROUND")     -- under every child of the box, the foot's too
    call(H.ground, "SetAllPoints", box)
    H.frame = CreateFrame("Frame", nil, box)
    call(H.frame, "SetAllPoints", box)
    H.back = K.chip(H.frame, Panel.HUB_WORDS.back, function() st:back() end)
    H.more = K.chip(H.frame, Panel.HUB_WORDS.more, function() st:toggleMore() end)
    H.rule = K.rect(H.frame, C.hubLine2 or C.line, "BORDER")
    H.footRule = K.rect(H.frame, C.hubLine2 or C.line, "BORDER")
    H.sheet = CreateFrame("Frame", nil, H.frame)
    call(H.sheet, "SetClipsChildren", true)
    call(H.sheet, "EnableMouseWheel", true)
    if isFn(H.sheet.SetScript) then
      H.sheet:SetScript("OnMouseWheel", function(_, d) st:scrollBox(d, Z.wheel) end)
    end
    H.content = CreateFrame("Frame", nil, H.sheet)
    H.thumb = K.rect(H.sheet, C.hubLine or C.scroll, "OVERLAY", 2)
    local function followQuest(id)
      if not st.open or id == st.sel then return end
      -- Preserve an earlier Back destination (e.g. a creature beside the map).
      local source, offset, previous = st.sel, st.boxOff, st.onQuestBack
      st:openQuest(id, nil, function()
        st:openQuest(source, nil, previous)
        st.boxOff = offset
      end)
    end
    local function changed() st:emit(NS.State.scopes("box")) end
    H.painter = NS.QuestSheet.create(H.content, {
      view = self.view,
      sel = function() return st.sel end,
      open = followQuest,
      toggleChain = function() st:toggleChain() end,
      changed = changed,
      palette = Panel.hubPalette(),
      links = {
        side = true,
        open = function(kind, id) if kind == "quest" then followQuest(id) end end,
        changed = changed,
        wheel = function(d) st:scrollBox(d, Z.wheel) end,
      },
    })
    call(H.ground, "Hide")
    call(H.frame, "Hide")
    self.hub = H
  end)
  if not ok then
    self.hubErr = tostring(err)
    Panel.sayOnce("the quest's page beside the map could not be made: " .. tostring(err))
    return false
  end
  return true
end

-- The look follows the window's layout: switched, the box is shown in the other look and built again.
function P:hubSync()
  local on = Panel.hubLook()
  if on == (self.hubMode == true) then return end
  if on and not self:hubBuild() then return end
  self.hubMode = on
  self.blocks = false
  Panel.hubFoldSwap(on)
  self.counts.hubSwitch = (self.counts.hubSwitch or 0) + 1
  local H = self.hub
  call(self.backBtn, "SetShown", not on)
  call(self.moreBtn, "SetShown", not on)
  call(self.sheet, "SetShown", not on)
  call(H.ground, "SetShown", on)
  call(H.frame, "SetShown", on)
  local bar = self.foot
  if bar and not on then                            -- back where Panel.create put it; the old foot re-lays the sheet
    call(bar.frame, "ClearAllPoints")
    call(bar.frame, "SetPoint", "BOTTOMLEFT", self.boxHost, "BOTTOMLEFT", 9, 9)
    call(bar.frame, "SetPoint", "BOTTOMRIGHT", self.boxHost, "BOTTOMRIGHT", -9, 9)
  end
  self.sheetSet = false
  self.hubKey = nil
  if not on then self.view.hub = nil end
end

-- The column and the reading width in it: at most Panel.HUB.read, from the column's left margin (a wide column reads
-- as a page beside the map, not a card floating in the middle; the 3400 scene). -> column w, h, read width, its left
function P:hubGeometry()
  local Z = Panel.HUB
  local cw, ch = self.w, self.h - self.top
  local readW = min(max(Z.minRead, cw - 2 * Z.padX), Z.read)
  local x0 = min(Z.padX, max(0, floor((cw - readW) / 2)))
  return cw, ch, readW, x0
end

-- The foot: QuestSheet.actions' bar (Abandon, Share, Track), the reading width wide, a rule over it. -> its band's
-- height (0: no bar, a quest not held)
function P:hubFoot(env, cw, readW, x0)
  local Z, H, bar, h = Panel.HUB, self.hub, self.foot, 0
  if bar then
    local ok, got = pcall(bar.paint, bar, self.state.sel, env, readW)
    h = ok and tonumber(got) or 0
    if h < 0 then h = 0 end
    h = floor(h + 0.5)
    if not ok then self.footErr = tostring(got) end
    if h > 0 then
      call(bar.frame, "ClearAllPoints")
      call(bar.frame, "SetPoint", "BOTTOMLEFT", self.boxHost, "BOTTOMLEFT", x0, Z.footPad)
      call(bar.frame, "SetPoint", "BOTTOMRIGHT", self.boxHost, "BOTTOMRIGHT", -(cw - x0 - readW), Z.footPad)
      call(bar.frame, "SetHeight", h)
      call(bar.frame, "Show")
    else
      call(bar.frame, "Hide")
    end
  end
  local band = h > 0 and (h + 2 * Z.footPad + 1) or 0
  call(H.footRule, "ClearAllPoints")
  if band > 0 then
    call(H.footRule, "SetPoint", "BOTTOMLEFT", self.boxHost, "BOTTOMLEFT", 0, band - 1)
    call(H.footRule, "SetPoint", "BOTTOMRIGHT", self.boxHost, "BOTTOMRIGHT", 0, band - 1)
    call(H.footRule, "SetHeight", 1)
    call(H.footRule, "Show")
  else
    call(H.footRule, "Hide")
  end
  self.view.foot = bar and { h = h, id = self.state.sel } or nil
  return band, h
end

function P:hubPaintBox(env, rebuild)
  local st, H, Z, K = self.state, self.hub, Panel.HUB, Skin()
  if rebuild or not self.blocks then
    local L, blocks = NS.Box, nil
    if isTable(L) and isFn(L.boxBlocks) then
      local ok, bl = pcall(L.boxBlocks, st.sel, env, st:isMore(), { compactLinks = true })
      if ok and isTable(bl) then blocks = bl else blocks = { { kind = "note", text = "The quest box could not be drawn: " .. tostring(bl) } } end
    else
      blocks = { { kind = "note", text = "The quest box needs Box.lua." } }
    end
    self.blocks = blocks
    self.counts.boxBuild = self.counts.boxBuild + 1
  end
  local words = Panel.HUB_WORDS
  local backText = (st.view == nil or st.view == "zone") and words.back or words.close
  if st.onQuestBack then backText = "< Back" end
  local moreText = st:isMore() and words.fewer or words.more
  K.setLabel(H.back, backText)
  K.setLabel(H.more, moreText)
  local cw, ch, readW, x0 = self:hubGeometry()
  local band, barH = self:hubFoot(env, cw, readW, x0)
  -- The map's reading pane and the full entry have separate Back destinations.
  local full = NS.CompendiumMap and NS.CompendiumMap.enabled() and st.sel and readW >= 310
  if full and not H.full then
    H.full = K.chip(H.frame, "Full page >", function()
      if st.open and st.sel and NS.CompendiumMap.enabled() then NS.Hub.go("quest", st.sel) end
    end)
  end
  if H.full then call(H.full, full and "Show" or "Hide") end
  local key = cw .. "x" .. ch .. ":" .. band .. (full and "/full" or "")
  if self.hubKey ~= key then
    self.hubKey = key
    K.place(H.back, "TOPLEFT", self.boxHost, "TOPLEFT", x0, -Z.chipY)
    K.place(full and H.full or H.more, "TOPRIGHT", self.boxHost, "TOPRIGHT", -(cw - x0 - readW), -Z.chipY)
    if full then K.place(H.more, "TOPRIGHT", H.full, "TOPLEFT", -8, 0) end
    call(H.rule, "ClearAllPoints")
    call(H.rule, "SetPoint", "TOPLEFT", self.boxHost, "TOPLEFT", 0, -Z.head)
    call(H.rule, "SetPoint", "TOPRIGHT", self.boxHost, "TOPRIGHT", 0, -Z.head)
    call(H.rule, "SetHeight", 1)
    call(H.sheet, "ClearAllPoints")
    call(H.sheet, "SetPoint", "TOPLEFT", self.boxHost, "TOPLEFT", 0, -(Z.head + 1))
    call(H.sheet, "SetPoint", "BOTTOMRIGHT", self.boxHost, "BOTTOMRIGHT", 0, band)
  end
  self.hubSheetH = max(0, ch - Z.head - 1 - band)
  self.hubX0 = x0
  call(H.content, "ClearAllPoints")
  call(H.content, "SetSize", readW, 10)
  call(H.content, "SetPoint", "TOPLEFT", H.sheet, "TOPLEFT", x0, -(Z.padTop - st.boxOff))
  local y = H.painter:paint(self.blocks, readW, env)
  for _, fr in pairs(isTable(H.painter.ext) and H.painter.ext or {}) do Panel.hubCard(fr) end
  self.boxTotal = (tonumber(y) or 0) + Z.padTop + Z.padBottom
  if not rebuild then self.counts.boxLayout = self.counts.boxLayout + 1 end
  self:hubScroll()                                  -- counts this paint once (boxPaint)
  self.view.box = self.blocks
  self.view.boxTotal = self.boxTotal
  self.view.hub = { back = backText, more = moreText, colW = cw, colH = ch, readW = readW, x0 = x0,
    head = Z.head, sheetH = self.hubSheetH, foot = barH, band = band, total = self.boxTotal }
end

-- the hub's page moved to the scroll offset (clamped) and its thumb
function P:hubScroll()
  local st, H, Z = self.state, self.hub, Panel.HUB
  local sheetH = self.hubSheetH or 0
  local total = self.boxTotal or 0
  local maxOff = max(0, total - sheetH)
  if st.boxOff > maxOff then st.boxOff = maxOff end
  call(H.content, "SetPoint", "TOPLEFT", H.sheet, "TOPLEFT", self.hubX0 or 0, -(Z.padTop - st.boxOff))
  local pt = H.painter
  if isTable(pt) and isFn(pt.scrolled) then pcall(pt.scrolled, pt, st.boxOff) end
  if total > sheetH and sheetH > 0 then
    local th = max(Z.thumbMin, floor(sheetH * sheetH / total))
    call(H.thumb, "ClearAllPoints")
    call(H.thumb, "SetPoint", "TOPRIGHT", H.sheet, "TOPRIGHT", -3, -floor((sheetH - th) * st.boxOff / max(1, maxOff)))
    call(H.thumb, "SetSize", Z.scrollW, th)
    call(H.thumb, "Show")
  else
    call(H.thumb, "Hide")
  end
  self.counts.boxPaint = self.counts.boxPaint + 1
  self.view.boxOff, self.view.boxMax = st.boxOff, maxOff
end

function P:lightRows()
  self.counts.hover = (self.counts.hover or 0) + 1
  local lit = {}
  for _, p in ipairs(self.rowPool) do
    if p.row then
      p.repaint()
      if p.lit then lit[#lit + 1] = p.row.id end
    end
  end
  self.view.lit = lit
  self.view.hover = self.state.hover
end

-- Paint: what the scopes name; nil = everything. A change of the open quest switches the list and the box.
function P:Paint(scopes, env)
  -- while painting, the filter bar's own re-layout (it is laid out by paintHead) does not ask for another paint
  self.painting = true
  local ok, err = pcall(self.paintNow, self, scopes, env)
  self.painting = false
  if not ok then error(err, 0) end
end

function P:paintNow(scopes, env)
  scopes = isTable(scopes) and scopes or NS.State.all()
  local st = self.state
  env = env or self.envFn()
  self:hubSync()                                    -- the one window's look for the quest's page (S15); off: nothing
  local showBox = st.open == true and st.sel ~= false
  if scopes.list or not self.items_ then
    local items, info = Panel.items(st, env)
    self.items_, self.info_ = items, info
    self.counts.listBuild = self.counts.listBuild + 1
    self.view.items, self.view.info = items, info
    self:paintHead(env, info)
  end
  -- the quest under the mouse (LIST2): the drawn cards lit again, nothing built, nothing laid out (a paint that hears
  -- only "hover" ends here; counts.hover counts them)
  if scopes.hover and not (scopes.list or scopes.listPlace or scopes.box or scopes.boxPlace or scopes.boxScroll) then
    self:lightRows()
    return
  end
  call(self.head, "SetShown", not showBox)
  call(self.list, "SetShown", not showBox)
  call(self.boxHost, "SetShown", showBox)
  if showBox then
    for _, p in ipairs(self.rowPool) do p.row = nil end
    if scopes.box or not self.blocks then self:paintBox(env, true)
    elseif scopes.boxPlace or scopes.listPlace or scopes.list then self:paintBox(env, false)
    elseif scopes.boxScroll then self:scrollSheet() end
    self.view.rows = {}
    self.wasBox = true
  else
    self.view.box = nil
    if scopes.list or scopes.listPlace or scopes.box or self.wasBox then self:placeList(env) end
    self.wasBox = false
  end
  self.view.open = showBox and st.sel or nil
end

-- (M1-236) the small face taken late: a panel that paints itself (not driven by a host) paints again in full, with
-- the size it was last given: its rows were cut and its quest page stacked by the fall back's letters, and nobody
-- else draws it. A driven panel is its host's to paint (the window's full paint, which the kit runs last); one
-- never painted does nothing. The measures kept above need no forgetting: their key holds the font's file and size.
do
  local K = Skin()
  if isTable(K) and isFn(K.onSmallFace) then
    K.onSmallFace(function()
      for p in pairs(panels) do
        if p.opts.driven ~= true and p.items_ then
          local ok, err = pcall(p.Paint, p, nil)
          if not ok then Panel.sayOnce("the quest list could not be drawn: " .. tostring(err)) end
        end
      end
    end)
  end
end
