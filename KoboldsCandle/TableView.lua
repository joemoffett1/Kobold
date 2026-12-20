-- Kobold's Candle: All quests, the reference table (wave C, TABLE; notes/tableview.md). Every quest in one table:
-- a header of column titles, one quest a row, a click on a title sorts by it (again: reversed), a column picker, the
-- filter bar above it, the quest box beside it on a click. The rows are judged by Query.lua a slice a frame while
-- the view is shown, so 5,543 quests never freeze the game; the rows are a pool as tall as the view.
--
--   TableView.register() -> bool        registers the view with the window's shell: NS.Window.view{ key = "all",
--                                       title = "Quest index", order = 20, build, layout, paint, onShow, onHide }.
--                                       Tried at load and at start-up; without the shell nothing is registered and
--                                       /candle table prints the first rows of a query in chat instead.
--   TableView.create(parent) -> view    a view object (the shell's build does this): view.frame is a child of parent
--   view:Layout(w, h), view:Paint(scopes, env), view:Show(), view:Hide()   what the shell's calls reach
--   view:setSort(key [, desc]), view:headPressed(key), view:setColumns(keys), view:toggleColumn(key),
--   view:setFilterSpec(spec), view:scroll(rows), view:scrollTo(off), view:rowPressed(i), view:pickerShow(on)
--   view:finish([max steps])            steps the job to its end at once (tests, pictures)
--   view.view                           what the last paint drew (tests read it): count, heads, rows, first, total,
--                                       note, picker, sel, starts, steps
--   TableView.widths(keys, w) -> { { key, x, w, align } }   the columns' boxes for a width (logic, tested)
--   TableView.columns() / setColumns(keys) / sort() / setSort(key, desc)   the saved choice, through typed readers:
--                                       settings.table = { columns = { keys }, sort = key, desc = bool }
--   TableView.countText(job, spec, env) the count line: "312 found, 2,050 of 5,543 judged ..." while judging, then
--                                       "312 of 5,543: Zone: Westfall · Level 10 to 18" (Query.describe)
--   TableView.cellsOf(row, keys, env)   the texts of a row's cells (the name through Model.taggedName)
--   TableView.tipLines(row, env, keys)  the row's tooltip: the list's own (Panel.questTip) plus the shown columns' tips
--
-- Contracts read (wave C, notes/wave-c-d-plan.md 3.1 and _agents/c/RULES.md): NS.Window.view{}, NS.Window.openQuest(id),
-- NS.Window.popup(frame, onClose) / NS.Window.popupClose(frame, why), NS.Filters.create(parent, { keys, more, onChange }). Each
-- may be absent: the view then draws without it (no filters: every quest with a note; no popup: the picker is a plain
-- child of the view with a Close line). Every game call is behind type() and pcall; a click of ours never loses an
-- error (NS.caught). It never acts on a quest: a click opens the quest box, nothing else.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local TV = NS.TableView or {}
NS.TableView = TV

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function callable(x)
  if isFn(x) then return true end
  if not isTable(x) then return false end
  local okM, mt = pcall(getmetatable, x)
  return okM and isTable(mt) and isFn(rawget(mt, "__call")) or false
end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end
-- runs fn(...) and keeps an error (a click, a wheel notch, a drag): never lost, never raised into the game
local function guarded(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then caught(where, err) end
  return ok
end

TV.KEY, TV.TITLE, TV.ORDER = "all", "Quest index", 20
TV.SIZE = { pad = 10, filtersH = 34, noteH = 20, countH = 28, headH = 24, rowH = 22, scrollW = 8, cellPad = 5, numGap = 6,
  markW = 20, mark = 16, pickW = 240, pickLine = 22, pickPad = 8, gap = 4 }
TV.WHEEL_ROWS = 3             -- rows a wheel notch moves
TV.NAME_MIN = 180             -- the name column is never squeezed below this while a column can give way
TV.NAME_SHARE = 0.6           -- of the width left over once every column has its wanted width, the name's part
TV.DIM = 0.55                 -- a done quest's row (and one that is not for you): dim, not hidden
TV.CHAT_ROWS = 10             -- /candle table prints this many rows
-- Column widths: a fixed width for the number columns; a wanted and a least width for the text columns. When the
-- width is short (the quest box beside the table) the text columns shrink towards their least width, then columns
-- give way in TV.DROP order (said on the Columns button); the name takes what is left. A column not named here:
-- right-aligned ones fixed 60, others want 100, least 70.
TV.WIDTH = {
  level = { fixed = 46 }, needs = { fixed = 52 }, xpNow = { fixed = 64 }, xpFull = { fixed = 64 },
  money = { fixed = 106 }, opens = { fixed = 52 }, chance = { fixed = 84 }, id = { fixed = 56 },
  side = { fixed = 96 }, chain = { fixed = 64 },
  reward = { want = 84, least = 64 }, rep = { want = 136, least = 120 }, giver = { want = 136, least = 120 },
  type = { want = 96, least = 70 }, state = { want = 100, least = 84 }, hub = { want = 120, least = 84 },
  zone = { want = 120, least = 84 }, labels = { want = 130, least = 84 }, endsIn = { want = 110, least = 80 },
}
-- the columns that give way first when the width is short (the name never does)
TV.DROP = { "type", "reward", "labels", "endsIn", "hub", "chance", "opens", "side", "id", "chain", "xpFull", "needs",
  "money", "rep", "zone", "giver", "state", "xpNow", "level" }
-- The sort mark after the sorted column's title (Arial Narrow's triangles; NOT seen on Forever: a client whose face
-- lacks them would draw a box. TV.SORT_MARK can be set to { asc = "^", desc = "v" } without touching anything else.)
TV.SORT_MARK = { asc = "\226\150\178", desc = "\226\150\188" }
TV.ROW_BG = { { 0.169, 0.145, 0.125 }, { 0.196, 0.168, 0.140 } }   -- the panel colour, and a stripe a little lighter
-- The other faction's quests (review V9, one rule in the three views): false = the table starts with the Side
-- filter set to the character's side and "both" (a chip the player can clear to see every quest; they are then
-- dimmed, as quests "not for you"). true = no Side filter at first.
TV.OTHER_SIDE = false
-- The filter bar's chips (the planning session, 2026-11-21): these; every other filter of Query is behind the bar's
-- "More filters" chip (TV.filterMore), and a spec that sets one of those shows its chip, so it can always be cleared.
TV.FILTER_KEYS = { "level", "zone", "state", "labels", "chain", "side" }
-- Sorting a large table is sliced (review V8): above TV.SORT_SLICE rows the keys are made TV.KEY_BUDGET rows a
-- frame and the rows merged TV.SORT_BUDGET moves a frame; the rows shown keep their order until it is done.
TV.SORT_SLICE = 600
TV.KEY_BUDGET = 400
TV.SORT_BUDGET = 3000
TV.stats = { mostKeys = 0, mostMoves = 0, sorts = 0, sliced = 0 }

---------------------------------------------------------------------------------------------------------------
-- The saved choice: settings.table = { columns = { keys }, sort = key, desc = bool } (typed readers only)
---------------------------------------------------------------------------------------------------------------

local function Q() return NS.Query end
local function settingsRoot()
  local Sk = K()
  if isTable(Sk) and isFn(Sk.settings) then
    local ok, s = pcall(Sk.settings)
    if ok and isTable(s) then return s end
  end
  if isFn(NS.settings) then
    local ok, s = pcall(NS.settings)
    if ok and isTable(s) then return s end
  end
  TV.mem = TV.mem or {}
  return TV.mem
end
local function rdObj(t, k) if isFn(NS.rdObj) then return NS.rdObj(t, k) end if not isTable(t[k]) then t[k] = {} end return t[k] end
local function rdArr(t, k) if isFn(NS.rdArr) then return NS.rdArr(t, k) end if not isTable(t[k]) then t[k] = {} end return t[k] end
local function rdStr(t, k, d) if isFn(NS.rdStr) then return NS.rdStr(t, k, d, 40) end local v = t[k] return type(v) == "string" and v or d end
local function rdBool(t, k, d) if isFn(NS.rdBool) then return NS.rdBool(t, k, d) end local v = t[k] if type(v) == "boolean" then return v end return d end
local function saved() return rdObj(settingsRoot(), "table") end
TV.saved = saved

local function known(key) local q = Q() return q and type(key) == "string" and q.column(key) ~= nil end

-- the column keys shown, in Query.columns() order; the name always among them
function TV.columns()
  local q = Q()
  if not q then return { "name" } end
  local arr = rdArr(saved(), "columns")
  local want, n = {}, 0
  for i = #arr, 1, -1 do
    local k = arr[i]
    if known(k) and not want[k] then want[k] = true; n = n + 1 else table.remove(arr, i) end
  end
  if n == 0 then for _, k in ipairs(q.defaultColumns()) do want[k] = true end end
  want.name = true
  local out = {}
  for _, c in ipairs(q.columns()) do if want[c.key] then out[#out + 1] = c.key end end
  return out
end
function TV.setColumns(keys)
  local t = saved()
  local out, seen = {}, {}
  for _, k in ipairs(isTable(keys) and keys or {}) do
    if known(k) and not seen[k] then seen[k] = true; out[#out + 1] = k end
  end
  if not seen.name and #out > 0 then table.insert(out, 1, "name") end
  t.columns = out
  return TV.columns()
end
-- -> key, desc (default: by level, low first)
function TV.sort()
  local t = saved()
  local k = rdStr(t, "sort", "level")
  if not known(k) then t.sort = nil; k = "level" end
  return k, rdBool(t, "desc", false)
end
-- a plain copy of a filter table (values, lists, one table deep each: Query's spec shapes)
function TV.copy(t, depth)
  if not isTable(t) then return t end
  depth = depth or 0
  local out = {}
  for k, v in pairs(t) do
    if (type(k) == "string" or type(k) == "number") and depth < 4 then
      local tv = type(v)
      if tv == "table" then out[k] = TV.copy(v, depth + 1)
      elseif tv == "string" or tv == "number" or tv == "boolean" then out[k] = v end
    end
  end
  return out
end
-- the filters last used: settings.table.filters, a table whose keys are Query's filter keys (others dropped; a bad
-- value is Query's to leave out with a note, never an error)
function TV.savedFilters()
  local t = saved()
  local f = rdObj(t, "filters")
  local q = Q()
  for k in pairs(f) do
    if type(k) ~= "string" or not (q and q.filter(k)) then f[k] = nil end
  end
  return TV.copy(f)
end
function TV.setSort(key, desc)
  if not known(key) then return false end
  local t = saved()
  t.sort, t.desc = key, desc == true
  return true
end

---------------------------------------------------------------------------------------------------------------
-- Logic: widths, cells, the count line, the tooltip (no frame)
---------------------------------------------------------------------------------------------------------------

local function widthOf(key)
  local w = TV.WIDTH[key]
  if w then return w end
  local q = Q()
  local c = q and q.column(key)
  if c and c.align == "right" then return { fixed = 60 } end
  return { want = 100, least = 70 }
end

-- -> boxes, dropped: boxes = { { key, x, w, align } } across a width w (x from 0), dropped = the keys that gave way.
-- Fixed columns keep their width. With room, every text column has its wanted width and what is left over goes to the
-- name (TV.NAME_SHARE) and the text columns (by their wanted widths); short of it the text columns come down towards
-- their least width while the name keeps TV.NAME_MIN; shorter still, columns give way in TV.DROP order; when none can,
-- everything but the name shrinks in proportion.
function TV.widths(keys, w)
  w = tonumber(w) or 0
  local q = Q()
  local shown = {}
  for _, k in ipairs(keys) do shown[#shown + 1] = k end
  local dropped = {}
  local sized
  while true do
    local fixed, want, least = 0, 0, 0
    for _, k in ipairs(shown) do
      if k ~= "name" then
        local d = widthOf(k)
        if d.fixed then fixed = fixed + d.fixed else want = want + d.want; least = least + (d.least or d.want) end
      end
    end
    local room = w - fixed - TV.NAME_MIN
    if room >= least or #shown <= 1 then
      sized = {}
      local extra, t = 0, 1
      if room >= want then extra = room - want
      elseif want > least then t = max(0, (room - least) / (want - least)) end
      local toText = want > 0 and floor(extra * (1 - TV.NAME_SHARE)) or 0
      local used = 0
      for _, k in ipairs(shown) do
        if k ~= "name" then
          local d = widthOf(k)
          local cw
          if d.fixed then cw = d.fixed
          else
            local lo = d.least or d.want
            cw = floor(lo + (d.want - lo) * t + (want > 0 and toText * d.want / want or 0))
          end
          if room < 0 then cw = floor(cw * max(0, (w - TV.NAME_MIN)) / max(1, fixed + least)) end
          sized[k] = cw
          used = used + cw
        end
      end
      sized.name = max(0, w - used)
      break
    end
    -- give way: the first column of TV.DROP still shown
    local gone = false
    for _, dk in ipairs(TV.DROP) do
      for i, k in ipairs(shown) do
        if k == dk then table.remove(shown, i); dropped[#dropped + 1] = k; gone = true; break end
      end
      if gone then break end
    end
    if not gone then
      -- nothing can give way (a key not in TV.DROP): shrink in proportion
      sized = {}
      local used, base = 0, 0
      for _, k in ipairs(shown) do if k ~= "name" then local d = widthOf(k) base = base + (d.fixed or d.least or d.want) end end
      local f = base > 0 and max(0, w - TV.NAME_MIN) / base or 0
      for _, k in ipairs(shown) do
        if k ~= "name" then local d = widthOf(k) sized[k] = floor((d.fixed or d.least or d.want) * min(1, f)) used = used + sized[k] end
      end
      sized.name = max(0, w - used)
      break
    end
  end
  local out, x = {}, 0
  for _, k in ipairs(shown) do
    local c = q and q.column(k)
    out[#out + 1] = { key = k, x = x, w = sized[k] or 0, align = c and c.align or "left" }
    x = x + (sized[k] or 0)
  end
  return out, dropped
end

local function num(n)
  local X = NS.Xp
  if isTable(X) and isFn(X.num) then
    local ok, t = pcall(X.num, n)
    if ok and t then return t end
  end
  return tostring(n)
end

local function envVersion()
  if isFn(NS.envVersion) then
    local ok, v = pcall(NS.envVersion)
    if ok then return v end
  end
  return nil
end

-- the name, tagged when another quest has the same name (Model.taggedName), then the marks (~ * ?)
local tagCache = setmetatable({}, { __mode = "k" })
-- LANG's names (NS.Names, wave C): the client's name when it has one, else the data's. Absent: the data's names.
local function Names() local N = NS.Names if isTable(N) then return N end return nil end
local function nameOf(row, env)
  local hit = tagCache[row]
  if hit then return hit end
  local name = row.name or ("quest " .. tostring(row.id))
  local N = Names()
  local done = false
  if N and isFn(N.questTagged) then
    local ok, t = pcall(N.questTagged, row.id, env)
    if ok and type(t) == "string" and t ~= "" then name, done = t, true end
  end
  local M = NS.Model
  if not done and isTable(M) and isFn(M.taggedName) then
    local ok, t = pcall(M.taggedName, row.id, env)
    if ok and type(t) == "string" and t ~= "" then name = t end
  end
  if type(row.marks) == "string" and row.marks ~= "" then name = name .. " " .. row.marks end
  tagCache[row] = name
  return name
end
-- the cached names are forgotten (NS.Names said a name arrived)
function TV.forgetNames() tagCache = setmetatable({}, { __mode = "k" }) end
TV.nameOf = nameOf

-- -> { text, ... } one per key
function TV.cellsOf(row, keys, env)
  local q = Q()
  local out = {}
  for i, k in ipairs(keys) do
    local N = (k == "zone" and row.zoneKey) and Names() or nil
    local zn = nil
    if N and isFn(N.zone) then
      local ok, t = pcall(N.zone, row.zoneKey)
      if ok and type(t) == "string" and t ~= "" then zn = t end
    end
    if k == "name" then out[i] = nameOf(row, env)
    elseif zn then out[i] = zn
    else
      local c = q and q.column(k)
      local ok, t = false, nil
      if c then ok, t = pcall(c.cell, row) end
      out[i] = (ok and t ~= nil) and tostring(t) or "?"
    end
  end
  return out
end

-- the row's mark as the zone list draws it (View.mark from the state Query already judged), kept per row
local markCache = setmetatable({}, { __mode = "k" })
function TV.markOf(row, env)
  local hit = markCache[row]
  if hit then return hit end
  local V = NS.View
  local m
  if isTable(V) and isFn(V.mark) and isTable(row.q) then
    local ok, r = pcall(V.mark, row.q, env, row.state)
    if ok and isTable(r) then m = r end
  end
  m = m or { mark = "take", colour = row.colour or "yellow", state = row.state }
  markCache[row] = m
  return m
end

local function dimmed(row) return row.state == "done" or row.state == "never" or row.state == "lost" end
TV.dimmed = dimmed

function TV.countText(job, spec, env)
  if not job then return "Nothing judged yet" end
  local judged, total = job:progress()
  local rows = job:rows()
  local found = rows and #rows or #(job.found or {})
  local errs = #(job.errors or {})
  local tail = errs > 0 and ("  (" .. num(errs) .. " could not be judged)") or ""
  if not job.done then
    return num(found) .. " found, " .. num(judged) .. " of " .. num(total) .. " judged ..." .. tail
  end
  if job.cancelled then return "Stopped" end
  local q = Q()
  local words = "Every quest"
  if q then
    local ok, t = pcall(q.describe, spec, env)
    if ok and type(t) == "string" and t ~= "" then words = t end
  end
  -- what the count is of (review V9): the quests in the data, and which of them the filters keep
  local f = isTable(spec) and isTable(spec.filters) and spec.filters or {}
  local any = next(f) ~= nil
  return num(found) .. " of " .. num(total) .. " quests" .. (any and " match: " or ": ") .. words .. tail
end

-- The row's tooltip: the list's own lines (Panel.questTip, read only) from a row shaped as the list's, then the tip
-- of each shown column that has one (reward items, reputation, chain ...). Without Panel: the name and the state.
function TV.tipLines(row, env, keys)
  local Sk = K()
  local m = TV.markOf(row, env)
  local lines
  local tipFn = (isTable(NS.Window) and isFn(NS.Window.questTip) and NS.Window.questTip)
    or (isTable(NS.Panel) and isFn(NS.Panel.questTip) and NS.Panel.questTip) or nil
  if tipFn then
    local V = NS.View
    local kinds, chain
    if isTable(V) and isTable(row.q) then
      if isFn(V.kinds) then local ok, k = pcall(V.kinds, row.q, env) if ok and isTable(k) then kinds = k end end
      if isFn(V.chain) then local ok, c = pcall(V.chain, row.q, env) if ok and isTable(c) then chain = c end end
    end
    local tipRow = { id = row.id, name = nameOf(row, env), level = row.level, mark = m, kinds = kinds or {}, chain = chain }
    local ok, l = pcall(tipFn, tipRow, env)
    if ok and isTable(l) then lines = l end
  end
  if not lines then
    lines = { { text = nameOf(row, env), colour = Sk.colour(m.colour or "yellow") },
      { text = tostring(row.stateText or row.state or ""), colour = { 1, 1, 1 } } }
  end
  local q = Q()
  for _, k in ipairs(keys or {}) do
    local c = q and k ~= "name" and k ~= "state" and q.column(k)
    if c and isFn(c.tip) then
      local ok, t = pcall(c.tip, row)
      if ok and isTable(t) and #t > 0 then
        lines[#lines + 1] = { text = c.title, colour = Sk.C.gold }
        for _, s in ipairs(t) do
          if type(s) == "string" and s ~= "" then lines[#lines + 1] = { text = s, colour = k == "xpNow" and Sk.C.hubXp or k == "rep" and Sk.rewardColour(s:sub(1,1) == "-" and "loss" or "rep") or Sk.C.text } end
        end
      end
    end
  end
  lines[#lines + 1] = { text = "Click: the quest box", colour = Sk.C.dim }
  return lines
end

-- the bar's chips: TV.FILTER_KEYS that Query knows (a filter saved on another key is behind "More filters", and
-- the bar shows its chip by itself while the spec sets it)
function TV.filterKeys()
  local q = Q()
  local known0, out, seen = {}, {}, {}
  for _, d in ipairs(q and q.filters() or {}) do known0[d.key] = true end
  for _, k in ipairs(TV.FILTER_KEYS) do
    if known0[k] and not seen[k] then seen[k] = true; out[#out + 1] = k end
  end
  return out
end
-- the keys behind "More filters": other gameplay filters, in Query.filters() order
function TV.filterMore()
  local q = Q()
  local onBar, out = {}, {}
  for _, k in ipairs(TV.FILTER_KEYS) do onBar[k] = true end
  for _, d in ipairs(q and q.filters() or {}) do
    if isTable(d) and type(d.key) == "string" and d.key ~= "unseen" and not onBar[d.key] then out[#out + 1] = d.key end
  end
  return out
end

-- The spec the table starts from: the saved filters, plus Side = the character's side and "both" while
-- TV.OTHER_SIDE is false, unless the player cleared that chip (settings.table.sideCleared).
function TV.startFilters(env)
  local f = TV.savedFilters()
  f.unseen = nil     -- the provenance filter is for diagnostics only, even on an older saved table
  local side = isTable(env) and env.side or nil
  if not TV.OTHER_SIDE and f.side == nil and (side == "A" or side == "H")
      and not rdBool(saved(), "sideCleared", false) then
    f.side = { side, "both" }
  end
  return f
end

---------------------------------------------------------------------------------------------------------------
-- The view
---------------------------------------------------------------------------------------------------------------

local V = {}
V.__index = V
TV.instances = setmetatable({}, { __mode = "k" })   -- frame -> view
TV.last = nil

local function budget()
  if tonumber(TV.BUDGET) then return TV.BUDGET end
  local q = Q()
  return q and q.BUDGET or 50
end

local function sameFilters(a, b)
  -- a cheap structural compare of two filter tables (keys, plain values, one level of lists / tables)
  local function flat(t)
    if not isTable(t) then return tostring(t) end
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
      local v = t[k]
      if v == nil then v = t[tonumber(k)] end
      parts[#parts + 1] = k .. "=" .. (isTable(v) and ("{" .. flat(v) .. "}") or tostring(v))
    end
    return table.concat(parts, ",")
  end
  return flat(a) == flat(b)
end

-- NS.Names says a client name arrived: forgotten names, ONE repaint of the shown tables a frame (coalesced)
TV.namesHeard, TV.namesRepaints = false, 0
local namesPending = false
local function namesRepaint()
  namesPending = false
  TV.namesRepaints = TV.namesRepaints + 1
  TV.forgetNames()
  for _, v in pairs(TV.instances) do if v.shown then guarded("All quests: names", v.paintRows, v) end end
end
function TV.listenNames()
  if TV.namesHeard then return true end
  local N = Names()
  if not (N and isFn(N.onChange)) then return false end
  local ok = pcall(N.onChange, function()
    if namesPending then return end
    namesPending = true
    if not (isFn(NS.after) and NS.after(0, namesRepaint)) then namesRepaint() end
  end)
  TV.namesHeard = ok
  return ok
end

function TV.create(parent)
  TV.listenNames()
  local Sk, C, Z = K(), K().C, TV.SIZE
  local o = setmetatable({ w = 900, h = 560, off = 0, sel = false, shown = false, cols = TV.columns(),
    rowPool = {}, headPool = {}, pickPool = {}, filterSpec = {}, starts = 0, steps = 0, paints = 0,
    view = { rows = {}, heads = {} }, env = nil, job = false, stepping = false, drag = false }, V)
  o.sortKey, o.desc = TV.sort()
  local f = CreateFrame("Frame", nil, parent)
  o.frame = f
  TV.instances[f] = o
  TV.last = o
  call(f, "EnableMouse", false)
  o.bg = Sk.rect(f, C.panel, "BACKGROUND")
  call(o.bg, "SetAllPoints", f)

  -- the filter bar (FILTERS' component), or a note that it is not loaded
  -- the filters last used (the bar saves nothing: the table keeps its spec, settings.table.filters)
  local env0 = (isTable(NS.Panel) and isFn(NS.Panel.env) and NS.Panel.env()) or {}
  o.filterSpec = TV.startFilters(env0)
  local Fl = NS.Filters
  if isTable(Fl) and isFn(Fl.create) then
    local ok, bar = pcall(Fl.create, f, { keys = TV.filterKeys(), more = TV.filterMore(), env = env0,
      spec = { filters = TV.copy(o.filterSpec) },
      onChange = function(spec) guarded("the All quests filters", o.setFilterSpec, o, spec) end,
      -- the bar grew or shrank (a chip's text, a second row): the table is laid out again under it
      onLayout = function()
        if o.laying or not o.inner then return end
        guarded("the All quests filters", o.Layout, o, o.w, o.h)
      end })
    if ok and isTable(bar) and isTable(bar.frame) then
      o.filters = bar
      if isFn(bar.spec) then
        local okS, s = pcall(bar.spec)
        if okS and isTable(s) then o.filterSpec = isTable(s.filters) and s.filters or {} end
      end
    else
      o.filtersErr = ok and "Filters.create gave no frame" or tostring(bar)
    end
  end
  if not o.filters then
    o.note = Sk.text(f, "line", C.dim)
    call(o.note, "SetText", "Filters are not loaded: every quest is shown.")
  end

  -- the count line, and the Columns button at its right
  o.count = Sk.text(f, "count", C.text)
  o.colBtn = Sk.button(f, "Columns", function() o:pickerShow(not o.pickerOn) end)

  -- the header and the body
  o.head = CreateFrame("Frame", nil, f)
  o.headBg = Sk.rect(o.head, C.bar, "BACKGROUND")
  call(o.headBg, "SetAllPoints", o.head)
  o.headRule = Sk.rect(o.head, C.line, "BORDER")
  call(o.headRule, "SetPoint", "BOTTOMLEFT", o.head, "BOTTOMLEFT", 0, 0)
  call(o.headRule, "SetPoint", "BOTTOMRIGHT", o.head, "BOTTOMRIGHT", 0, 0)
  call(o.headRule, "SetHeight", 1)
  o.body = CreateFrame("Frame", nil, f)
  local okClip = isFn(o.body.SetClipsChildren) and pcall(o.body.SetClipsChildren, o.body, true)
  o.clips = okClip == true
  call(o.body, "EnableMouseWheel", true)
  if isFn(o.body.SetScript) then
    o.body:SetScript("OnMouseWheel", function(_, d)
      guarded("the All quests wheel", o.scroll, o, -(tonumber(d) or 0) * min(TV.WHEEL_ROWS, max(1, o.view.shown or TV.WHEEL_ROWS)))
    end)
  end
  o.empty = Sk.text(o.body, "body", C.dim)
  call(o.empty, "SetPoint", "TOP", o.body, "TOP", 0, -24)
  call(o.empty, "SetJustifyH", "CENTER")
  call(o.empty, "Hide")
  -- the scroll bar of ours: a track and a thumb that can be dragged; a click on the track moves a page
  o.track = CreateFrame("Button", nil, f)
  o.trackBg = Sk.rect(o.track, C.track, "BACKGROUND")
  call(o.trackBg, "SetAllPoints", o.track)
  call(o.track, "EnableMouse", true)
  o.thumb = CreateFrame("Button", nil, o.track)
  o.thumbTex = Sk.rect(o.thumb, C.scroll, "ARTWORK")
  call(o.thumbTex, "SetAllPoints", o.thumb)
  call(o.thumb, "EnableMouse", true)
  if isFn(o.track.SetScript) then
    o.track:SetScript("OnClick", function() guarded("the All quests scroll bar", o.trackPressed, o) end)
    o.thumb:SetScript("OnMouseDown", function() guarded("the All quests scroll bar", o.dragStart, o) end)
    o.thumb:SetScript("OnMouseUp", function() o.drag = false end)
    o.thumb:SetScript("OnUpdate", function() if o.drag then guarded("the All quests scroll bar", o.dragMove, o) end end)
  end
  -- the driver: one slice of the query a frame while the view is shown (its script is set only while judging)
  o.driver = CreateFrame("Frame", nil, f)
  return o
end

-- cursor y in this frame's units (nil when the client gives none)
local function cursorY(frame)
  local fn = rawget(_G, "GetCursorPosition")
  if not isFn(fn) then return nil end
  local ok, _, y = pcall(fn)
  if not ok or type(y) ~= "number" then return nil end
  local okS, s = call(frame, "GetEffectiveScale")
  s = (okS and type(s) == "number" and s > 0) and s or 1
  return y / s
end

function V:visibleRows() return max(1, floor((tonumber(self.bodyH) or 0) / TV.SIZE.rowH)) end
-- the rows drawn: while a refresh judges again (the character's state moved) the rows shown before, in their order
-- (self.hold, review V2); else the job's (in the order judged until it is done)
function V:data()
  if self.hold then return self.hold end
  local j = self.job
  if not j then return {} end
  return j:rows() or j.found or {}
end
function V:maxOff()
  local rows, n = self:data(), self:visibleRows()
  if self.hasFactions then n = K().fitRewards(rows, #rows, -1, n, TV.SIZE.rowH, self.bodyH, self.hasFactions) end
  return max(0, #rows - n)
end

function V:Layout(w, h)
  self.laying = true                 -- a bar that says it changed size while being laid out is not heard twice
  local ok, err = pcall(self.layoutNow, self, w, h)
  self.laying = false
  if not ok then error(err, 0) end
end
function V:layoutNow(w, h)
  self.w, self.h = tonumber(w) or self.w, tonumber(h) or self.h
  local Z = TV.SIZE
  local f = self.frame
  call(f, "SetSize", self.w, self.h)
  local top = 0
  if self.filters then
    call(self.filters.frame, "ClearAllPoints")
    call(self.filters.frame, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
    call(self.filters.frame, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", 0, 0)
    local fh = Z.filtersH
    if isFn(self.filters.Layout) then
      local ok, r = pcall(self.filters.Layout, self.w)
      if ok and type(r) == "number" and r > 0 then fh = r end
    end
    call(self.filters.frame, "SetHeight", fh)
    top = fh
  elseif self.note then
    call(self.note, "ClearAllPoints")
    call(self.note, "SetPoint", "TOPLEFT", f, "TOPLEFT", Z.pad, -6)
    call(self.note, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -Z.pad, -6)
    call(self.note, "SetHeight", Z.noteH - 6)
    top = Z.noteH
  end
  -- the count line: the Columns button at the right, the count's right edge held at the button's left
  local Sk = K()
  Sk.place(self.colBtn, "TOPRIGHT", f, "TOPRIGHT", -Z.pad, -(top + 3))
  call(self.count, "ClearAllPoints")
  call(self.count, "SetPoint", "TOPLEFT", f, "TOPLEFT", Z.pad, -(top + 4))
  local st = Sk.state[self.colBtn]
  if st and st.fs then call(self.count, "SetPoint", "RIGHT", st.fs, "LEFT", -24, 0) end
  call(self.count, "SetHeight", Z.countH - 8)
  top = top + Z.countH
  self.headTop = top
  local inner = self.w - Z.scrollW - 2
  call(self.head, "ClearAllPoints")
  call(self.head, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, -top)
  call(self.head, "SetSize", inner, Z.headH)
  top = top + Z.headH
  self.bodyH = max(Z.rowH, self.h - top)
  self.inner = inner
  call(self.body, "ClearAllPoints")
  call(self.body, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, -top)
  call(self.body, "SetSize", inner, self.bodyH)
  call(self.track, "ClearAllPoints")
  call(self.track, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -1, -top)
  call(self.track, "SetSize", Z.scrollW, self.bodyH)
  self:fit()
  if self.off > self:maxOff() then self.off = self:maxOff() end
  self:paintHead()
  self:paintRows()
  self:paintCount()
end

-- the columns' boxes for the width; columns that give way are named on the Columns button
function V:fit()
  self.boxes, self.dropped = TV.widths(self.cols, self.inner or self.w)
  self.dropped = self.dropped or {}
  local keys = {}
  self.hasFactions = false
  for i, b in ipairs(self.boxes) do
    keys[i] = b.key
    if b.key == "rep" then self.hasFactions = K().factionMeasure(self, b.w - 2 * TV.SIZE.cellPad) end
  end
  self.shownKeys = keys
  local n = #self.dropped
  K().setLabel(self.colBtn, n > 0 and ("Columns (" .. n .. " hidden)") or "Columns")
  self.view.dropped = self.dropped
end

-- the header: one button per column, its title, and the sort mark beside the sorted column's title
function V:headWidget(i)
  local p = self.headPool[i]
  if p then return p end
  local Sk, C = K(), K().C
  local b = CreateFrame("Button", nil, self.head)
  p = { b = b }
  p.fs = Sk.text(b, "head", C.dim)
  p.markFs = Sk.text(b, "mark", C.gold)      -- the sort triangle: a sign the small face has no letter for (Skin.FACES.mark)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  call(hl, "SetAllPoints", b)
  call(hl, "SetColorTexture", 1, 0.82, 0.3, 0.10)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() if p.key then guarded("an All quests column title", self.headPressed, self, p.key) end end)
    b:SetScript("OnEnter", function(me)
      local q = Q()
      local c = p.key and q and q.column(p.key)
      if c then pcall(Sk.tipShow, me, { c.title, { text = "Click to sort by it; again to reverse.", colour = C.dim } }) end
    end)
    b:SetScript("OnLeave", function() pcall(Sk.tipHide) end)
  end
  self.headPool[i] = p
  return p
end

function V:paintHead()
  local Z, C, q = TV.SIZE, K().C, Q()
  local heads = {}
  for i, box in ipairs(self.boxes or {}) do
    local p = self:headWidget(i)
    p.key = box.key
    local c = q and q.column(box.key)
    call(p.b, "ClearAllPoints")
    call(p.b, "SetPoint", "TOPLEFT", self.head, "TOPLEFT", box.x, 0)
    call(p.b, "SetSize", max(1, box.w), Z.headH)
    call(p.b, "Show")
    local x0 = Z.cellPad + (box.key == "name" and Z.markW or 0)
    call(p.fs, "ClearAllPoints")
    call(p.fs, "SetJustifyH", box.align == "right" and "RIGHT" or "LEFT")
    if box.align == "right" then call(p.fs, "SetPoint", "RIGHT", p.b, "RIGHT", -(Z.cellPad + Z.numGap), 0)
    else call(p.fs, "SetPoint", "LEFT", p.b, "LEFT", x0, 0) end
    call(p.fs, "SetText", c and c.title or box.key)
    local sorted = box.key == self.sortKey
    local col = sorted and C.gold or C.dim
    call(p.fs, "SetTextColor", col[1], col[2], col[3], 1)
    call(p.markFs, "ClearAllPoints")
    local mark = nil
    if sorted then
      mark = self.desc and TV.SORT_MARK.desc or TV.SORT_MARK.asc
      call(p.markFs, "SetText", mark)
      -- beside the title, anchored to it (never by an estimated width): after it, or before it when right-aligned
      if box.align == "right" then call(p.markFs, "SetPoint", "RIGHT", p.fs, "LEFT", -3, 0)
      else call(p.markFs, "SetPoint", "LEFT", p.fs, "RIGHT", 3, 0) end
      call(p.markFs, "Show")
    else
      call(p.markFs, "Hide")
    end
    heads[#heads + 1] = { key = box.key, title = c and c.title or box.key, x = box.x, w = box.w, align = box.align,
      sorted = sorted or nil, mark = mark }
  end
  for i = #(self.boxes or {}) + 1, #self.headPool do call(self.headPool[i].b, "Hide") end
  self.view.heads = heads
end

-- a row of the pool: a box of its own, a stripe, the selection, a highlight, the mark, one text per column
function V:rowWidget(i)
  local p = self.rowPool[i]
  if p then return p end
  local Sk, C, Z = K(), K().C, TV.SIZE
  local b = CreateFrame("Button", nil, self.body)
  p = { b = b, cells = {} }
  p.bg = Sk.rect(b, TV.ROW_BG[1], "BACKGROUND")
  call(p.bg, "SetAllPoints", b)
  p.selTex = Sk.rect(b, C.cardSel, "BACKGROUND", 1)
  call(p.selTex, "SetAllPoints", b)
  call(p.selTex, "Hide")
  p.selEdge = Sk.rect(b, C.cardSelEdge, "ARTWORK", 1)
  call(p.selEdge, "SetPoint", "TOPLEFT", b, "TOPLEFT", 0, 0)
  call(p.selEdge, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(p.selEdge, "SetWidth", 3)
  call(p.selEdge, "Hide")
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  call(hl, "SetAllPoints", b)
  call(hl, "SetColorTexture", 1, 0.82, 0.3, 0.10)
  p.mark = Sk.mark(b)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() guarded("an All quests row", self.rowPressed, self, p.index) end)
    b:SetScript("OnEnter", function(me)
      local r = p.row
      if r then
        local ok, lines = pcall(TV.tipLines, r, self.env, self.shownKeys)
        if ok and isTable(lines) then pcall(Sk.tipShow, me, lines) end
      end
    end)
    b:SetScript("OnLeave", function() pcall(Sk.tipHide) end)
  end
  self.rowPool[i] = p
  return p
end

function V:cellText(p, i)
  local fs = p.cells[i]
  if fs then return fs end
  fs = K().text(p.b, "line", K().C.text)
  call(fs, "SetWordWrap", false)
  p.cells[i] = fs
  return fs
end

function V:paintRows()
  if not self.bodyH or not self.boxes then return end
  local Sk, C, Z = K(), K().C, TV.SIZE
  local data = self:data()
  local n = self:visibleRows()
  if self.off > self:maxOff() then self.off = self:maxOff() end
  local y = 0
  if self.hasFactions then n = Sk.fitRewards(data, self.off + 1, 1, n, Z.rowH, self.bodyH, self.hasFactions) end
  -- the quest box was closed (Back): the row is no longer drawn selected (review V12)
  local W = NS.Window
  local wst = isTable(W) and W.state or nil
  if self.sel ~= false and isTable(wst) and wst.open == false then self.sel = false end
  local drawn = {}
  local env = self.env or {}
  for i = 1, n do
    local idx = self.off + i
    local r = data[idx]
    local p = self:rowWidget(i)
    if not r then
      call(p.b, "Hide")
      p.row, p.index = nil, nil
    else
      p.row, p.index = r, idx
      call(p.b, "ClearAllPoints")
      local height = self.hasFactions and Sk.rewardRowHeight(r, Z.rowH, self.bodyH, self.hasFactions) or Z.rowH
      call(p.b, "SetPoint", "TOPLEFT", self.body, "TOPLEFT", 0, -y)
      call(p.b, "SetSize", self.inner, height)
      y = y + height
      Sk.hideFactions(p)
      call(p.b, "Show")
      Sk.fill(p.bg, TV.ROW_BG[(idx % 2) + 1])
      local sel = self.sel ~= false and r.id == self.sel
      call(p.selTex, sel and "Show" or "Hide")
      call(p.selEdge, sel and "Show" or "Hide")
      local m = TV.markOf(r, env)
      local dim = dimmed(r)
      local alpha = dim and TV.DIM or 1
      local how = p.mark:Set(m.mark == "progress" and "take" or m.mark or "take", Sk.heldColour(m.mark, m.colour or "yellow"), Z.mark)
      call(p.mark.frame, "ClearAllPoints")
      call(p.mark.frame, "SetPoint", "LEFT", p.b, "LEFT", Z.cellPad - 2, 0)
      call(p.mark.frame, "SetAlpha", alpha)
      call(p.mark.frame, "Show")
      local cells = TV.cellsOf(r, self.shownKeys, env)
      local nameC = Sk.colour(m.colour or "yellow")
      for ci, box in ipairs(self.boxes) do
        local fs = self:cellText(p, ci)
        local x0 = box.x + Z.cellPad + (box.key == "name" and Z.markW or 0)
        local cw = max(1, box.w - Z.cellPad * 2 - (box.key == "name" and Z.markW or 0) - (box.align == "right" and Z.numGap or 0))
        call(fs, "ClearAllPoints")
        call(fs, "SetPoint", "LEFT", p.b, "LEFT", x0, 0)
        call(fs, "SetWidth", cw)          -- the game cuts a longer text and draws the ellipsis itself
        call(fs, "SetHeight", height)
        call(fs, "SetJustifyH", box.align == "right" and "RIGHT" or "LEFT")
        call(fs, "SetText", cells[ci] or "")
        local xp = box.key == "xpNow" or box.key == "xpFull"
        Sk.font(fs, xp and "body" or "line", 12)
        local c = (box.key == "name") and nameC or xp and C.hubXp or C.text
        call(fs, "SetTextColor", c[1], c[2], c[3], alpha)
        local stacked = box.key == "rep" and Sk.factionCell(p, r, x0, height, false, self.hasFactions)
        call(fs, stacked and "Hide" or "Show")
      end
      for ci = #self.boxes + 1, #p.cells do call(p.cells[ci], "Hide") end
      drawn[#drawn + 1] = { id = r.id, index = idx, cells = cells, mark = m.mark, colour = m.colour, markHow = how,
        dim = dim or nil, sel = sel or nil, state = r.state }
    end
  end
  for i = n + 1, #self.rowPool do call(self.rowPool[i].b, "Hide"); self.rowPool[i].row = nil end
  -- an empty result says so
  local j = self.job
  if j and j.done and #data == 0 then
    call(self.empty, "SetText", "No quest matches these filters.")
    call(self.empty, "Show")
  elseif not j or (#data == 0 and not j.done) then
    call(self.empty, "SetText", "Judging the quests ...")
    call(self.empty, "Show")
  else
    call(self.empty, "Hide")
  end
  self.view.rows, self.view.first, self.view.total, self.view.sel = drawn, self.off, #data, self.sel
  self.view.shown = n
  self:paintScroll()
end

function V:paintScroll()
  local Z = TV.SIZE
  local total, vis = #self:data(), self.view.shown or self:visibleRows()
  if total <= vis then
    call(self.thumb, "Hide")
    self.view.thumb = false
    return
  end
  local H = self.bodyH
  local th = max(16, floor(H * vis / total))
  local mo = self:maxOff()
  local y = mo > 0 and floor((H - th) * self.off / mo) or 0
  call(self.thumb, "ClearAllPoints")
  call(self.thumb, "SetPoint", "TOPLEFT", self.track, "TOPLEFT", 0, -y)
  call(self.thumb, "SetSize", Z.scrollW, th)
  call(self.thumb, "Show")
  self.view.thumb = { y = y, h = th }
end

function V:paintCount()
  local text
  if self.hold then
    text = (self.holdCount or "") .. "  (updating ...)"     -- the count of the rows still shown
  else
    text = TV.countText(self.job or nil, self:spec(), self.env or {})
    if self.sorter then text = text .. "  (sorting ...)" end
  end
  call(self.count, "SetText", text)
  self.view.count = text
  self.view.note = self.note and "Filters are not loaded: every quest is shown." or nil
  self.view.starts, self.view.steps = self.starts, self.steps
end

function V:scrollTo(off)
  local o = max(0, min(self:maxOff(), floor(tonumber(off) or 0)))
  if o == self.off then return false end
  self.off = o
  self:paintRows()
  return true
end
function V:scroll(rows)
  local step = tonumber(rows) or 0
  -- Above the viewport a single tall quest can fill the space of several short ones.
  if step < 0 and self.hasFactions and self.off > 0 then
    step = -K().fitRewards(self:data(), self.off, -1, min(self.off, -step), TV.SIZE.rowH, self.bodyH, self.hasFactions)
  end
  return self:scrollTo(self.off + step)
end

function V:trackPressed()
  local y = cursorY(self.track)
  local okT, top = call(self.track, "GetTop")
  local t = self.view.thumb
  local page = max(1, (self.view.shown or self:visibleRows()) - 1)
  if y and okT and type(top) == "number" and isTable(t) then
    if (top - y) < t.y then return self:scroll(-page) end
    return self:scroll(page)
  end
  return self:scroll(page)
end
function V:dragStart()
  local y = cursorY(self.track)
  if not y then return end
  self.drag = { y = y, off = self.off }
end
function V:dragMove()
  local d = self.drag
  if not isTable(d) then return end
  local fn = rawget(_G, "IsMouseButtonDown")
  if isFn(fn) then
    local ok, down = pcall(fn, "LeftButton")
    if ok and down == false then self.drag = false return end
  end
  local y = cursorY(self.track)
  if not y then return end
  local t = self.view.thumb
  local room = isTable(t) and (self.bodyH - t.h) or 0
  if room <= 0 then return end
  self:scrollTo(d.off + (d.y - y) / room * self:maxOff())
end

-- ---- the query: a slice a frame while shown -----------------------------------------------------------------------

function V:spec()
  return { filters = self.filterSpec or {}, sort = { key = self.sortKey, desc = self.desc == true }, columns = self.cols }
end

-- keep = true: a refresh (the character's state moved). The rows shown and their order stay (self.hold), the scroll
-- place and the selection (a quest id) too; the new rows replace them once the new job is whole and sorted.
function V:start(keep)
  local q = Q()
  if not q then return false end
  self.sorter = nil
  if keep then
    if not self.hold then
      local cur = self:data()
      if #cur > 0 then
        self.hold = {}
        for i, r in ipairs(cur) do self.hold[i] = r end
        self.holdCount = self.view.count
      end
    end
  else
    self.hold = nil
  end
  if self.job then pcall(self.job.cancel, self.job) end     -- after the rows to keep are taken (cancel empties them)
  self.env = self.env or (isTable(NS.Panel) and isFn(NS.Panel.env) and NS.Panel.env()) or {}
  local ok, job = pcall(q.start, self:spec(), self.env, { keep = true })
  if not ok or not isTable(job) then caught("All quests", job) self.job = false self.hold = nil return false end
  self.job, self.version = job, envVersion()
  if not keep then self.off = 0 end
  self.starts = self.starts + 1
  self:drive()
  self:paintRows()
  self:paintCount()
  return true
end

-- the driver's script is set only while the job runs or a sort is sliced, and the view is shown; hidden, it stops
function V:drive()
  local want = self.shown and ((self.job and not self.job.done) or self.sorter ~= nil)
  if want and not self.stepping then
    self.stepping = true
    if isFn(self.driver.SetScript) then
      self.driver:SetScript("OnUpdate", function() guarded("All quests", self.tick, self) end)
    end
  elseif not want and self.stepping then
    self.stepping = false
    if isFn(self.driver.SetScript) then self.driver:SetScript("OnUpdate", nil) end
  end
end

-- ---- the sort, sliced (review V8) ----------------------------------------------------------------------------------
-- The order is Query.sortRows' (the column's sort value, nil last, then level, the data's name, id); a sort by name
-- with NS.Names follows the names shown, folded (N.fold), then id, as LANG asks. Keys are made once a row
-- (row._tk), never inside the comparator.
local function before(va, vb, desc)
  if va == vb then return nil end
  if va == nil then return false end
  if vb == nil then return true end
  local ta, tb = type(va), type(vb)
  if ta ~= tb then return ta < tb end
  if desc then return va > vb end
  return va < vb
end
local function lessFor(byName, desc)
  return function(a, b)
    local o = before(a._tk, b._tk, desc)
    if o ~= nil then return o end
    if not byName then
      o = before(a.level, b.level, false)
      if o ~= nil then return o end
      o = before(a.sortName, b.sortName, false)
      if o ~= nil then return o end
    end
    return a.id < b.id
  end
end
TV.lessFor = lessFor

-- a sort of rows by key (desc) -> sorter { step(budget) -> done, result }. byName: the client's names, folded.
local function newSorter(rows, key, desc, env)
  local q = Q()
  local c = q and q.column(key)
  local N = Names()
  local byName = key == "name" and N ~= nil and isFn(N.fold)
  local s = { n = #rows, src = rows, kpos = 1, width = 1, i = 1, a = {}, b = {}, done = false, moves = 0 }
  local function keyOf(r)
    if byName then
      local name = r.name or ""
      if isFn(N.quest) then local ok, t = pcall(N.quest, r.id, env) if ok and type(t) == "string" and t ~= "" then name = t end end
      local ok, f = pcall(N.fold, name)
      return ok and type(f) == "string" and f or name:lower()
    end
    if not c then return nil end
    local ok, v = pcall(c.sort, r)
    return ok and v or nil
  end
  local less = lessFor(byName, desc)
  function s.step(budget)
    if s.done then return true end
    if s.kpos <= s.n then
      local stop = min(s.n, s.kpos + (TV.KEY_BUDGET or 400) - 1)
      for i = s.kpos, stop do local r = s.src[i] r._tk = keyOf(r) s.a[i] = r end
      if stop - s.kpos + 1 > TV.stats.mostKeys then TV.stats.mostKeys = stop - s.kpos + 1 end
      s.kpos = stop + 1
      return false
    end
    if s.n <= (TV.SORT_SLICE or 600) then
      table.sort(s.a, less)
      s.result, s.done = s.a, true
      return true
    end
    budget = budget or TV.SORT_BUDGET
    local ops = 0
    while ops < budget do
      if s.width >= s.n then s.result, s.done = s.a, true break end
      local m = s.m
      if not m then
        local lo = s.i
        if lo > s.n then
          s.a, s.b, s.width, s.i = s.b, s.a, s.width * 2, 1
        else
          local mid = min(lo + s.width - 1, s.n)
          local hi = min(lo + 2 * s.width - 1, s.n)
          s.m = { p = lo, q = mid + 1, mid = mid, hi = hi, k = lo }
        end
      else
        local a, b = s.a, s.b
        while ops < budget and m.k <= m.hi do
          if m.p <= m.mid and (m.q > m.hi or not less(a[m.q], a[m.p])) then b[m.k] = a[m.p]; m.p = m.p + 1
          else b[m.k] = a[m.q]; m.q = m.q + 1 end
          m.k = m.k + 1
          ops = ops + 1
        end
        if m.k > m.hi then s.m = nil; s.i = m.hi + 1 end
      end
    end
    if ops > TV.stats.mostMoves then TV.stats.mostMoves = ops end
    s.moves = s.moves + ops
    return s.done
  end
  return s
end
TV.newSorter = newSorter

-- starts the sort of the finished job's rows (by name with NS.Names: always; another key: when asked)
function V:sortRows(key, desc)
  local j = self.job
  if not (j and j.done and not j.cancelled) then return false end
  local rows = j:rows()
  if not rows then return false end
  TV.stats.sorts = TV.stats.sorts + 1
  if #rows > TV.SORT_SLICE then TV.stats.sliced = TV.stats.sliced + 1 end
  self.sorter = newSorter(rows, key, desc, self.env or {})
  self.sorter.job = j
  if #rows <= TV.SORT_SLICE then while self.sorter and not self:sortStep(1e9) do end end   -- small: at once
  self:drive()
  return true
end
-- one slice of the sort; done: the job's rows in the new order (the same table), then the swap
function V:sortStep(budget)
  local s = self.sorter
  if not s then return true end
  if s.job ~= self.job then self.sorter = nil return true end
  if not s.step(budget) then return false end
  local rows = s.job.found
  for i, r in ipairs(s.result) do rows[i] = r end
  self.sorter = nil
  self:swap()
  return true
end
-- the new rows are whole: they replace the ones held; the scroll place is kept (clamped if the list is shorter)
function V:swap()
  self.hold, self.holdCount = nil, nil
  if self.off > self:maxOff() then self.off = self:maxOff() end
  self:paintRows()
  self:paintCount()
end

-- With NS.Names, a sort by name follows the names shown, folded (N.fold) as LANG asks; Query sorts on the data's
-- lower-case names. Started once per finished job, sliced.
function V:nameSort()
  local N = Names()
  local j = self.job
  if not (N and isFn(N.fold) and self.sortKey == "name" and j and j.done and not j.cancelled) then return false end
  return self:sortRows("name", self.desc == true)
end

-- the job is whole: a sort by the client's names follows (sliced), else the swap
function V:jobDone()
  if not self:nameSort() then self:swap() end
end

function V:tick()
  local j = self.job
  if not self.shown or not j then self:drive() return end
  if self.sorter then
    self.steps = self.steps + 1
    self:sortStep()
    if not self.sorter then self:drive() end
    return
  end
  if j.done then self:drive() return end
  local before0 = #(j.found or {})
  local done = j:step(budget())
  self.steps = self.steps + 1
  local now = #(j:rows() or j.found or {})
  if done then
    self:jobDone()
  elseif self.hold then
    -- the rows held stay as they are while the new job judges
  elseif now ~= before0 and before0 < self.off + self:visibleRows() + 1 then
    self:paintRows()              -- new rows reach the part shown
  elseif now ~= before0 then
    self:paintScroll()
  end
  self:paintCount()
  if done then self:drive() end
end

-- steps the job (and its sort) to its end now (tests and pictures; the window never calls it)
function V:finish(most)
  local j = self.job
  if not j then self:start() j = self.job end
  if not j then return false end
  local n = 0
  most = most or 100000
  local wasDone = j.done
  while not j.done and n < most do j:step(budget()); n = n + 1; self.steps = self.steps + 1 end
  if j.done and not wasDone then self:jobDone() end
  while self.sorter and n < most do self:sortStep(); n = n + 1 end
  if j.done and self.hold and not self.sorter then self:swap() end
  self:paintRows()
  self:paintCount()
  self:drive()
  return j.done
end

function V:setFilterSpec(spec)
  local f = isTable(spec) and (isTable(spec.filters) and spec.filters or {}) or {}
  if sameFilters(f, self.filterSpec) and self.job then return false end
  -- the Side chip cleared (or set again): remembered, so the default side is not put back (TV.OTHER_SIDE)
  local had = isTable(self.filterSpec) and self.filterSpec.side ~= nil
  if had and f.side == nil then saved().sideCleared = true
  elseif f.side ~= nil then saved().sideCleared = nil end
  self.filterSpec = f
  saved().filters = TV.copy(f)
  self:start()
  return true
end

function V:setSort(key, desc)
  local q = Q()
  if not (q and q.column(key)) then return false end
  self.sortKey, self.desc = key, desc == true
  TV.setSort(key, self.desc)
  local j = self.job
  if j then
    local rows = j.done and not j.cancelled and j:rows() or nil
    if rows and (#rows > TV.SORT_SLICE or (key == "name" and Names() and isFn(Names().fold))) then
      j.order = { key = key, desc = self.desc }          -- what Job:sort records; the rows are sorted here, sliced
      self:sortRows(key, self.desc)
    else
      pcall(j.sort, j, key, self.desc)                   -- few rows, or the job still judging: Query's own
      self:nameSort()
    end
  end
  self.off = 0
  self:paintHead()
  self:paintRows()
  self:paintCount()
  return true
end

-- a click on a column title: sort by it, again to reverse
function V:headPressed(key)
  if key == self.sortKey then return self:setSort(key, not self.desc) end
  return self:setSort(key, false)
end

function V:setColumns(keys)
  self.cols = TV.setColumns(keys)
  if self.inner then self:fit() end
  self:paintHead()
  self:paintRows()
  if self.pickerOn then self:paintPicker() end
  return self.cols
end
function V:toggleColumn(key)
  if key == "name" then return self.cols end
  local out, had = {}, false
  for _, k in ipairs(self.cols) do if k == key then had = true else out[#out + 1] = k end end
  if not had then out[#out + 1] = key end
  return self:setColumns(out)
end

function V:rowPressed(i)
  local data = self:data()
  local r = data[tonumber(i) or 0]
  if not r then return false end
  self.sel = r.id
  local W = NS.Window
  local opened = false
  if isTable(W) and isFn(W.openQuest) then
    local ok, err = pcall(W.openQuest, r.id)
    if not ok then caught("All quests: the quest box", err) else opened = true end
  end
  self.view.opened = opened and r.id or false
  self:paintRows()
  return true
end

-- the shell's calls ---------------------------------------------------------------------------------------------------

function V:Show()
  self.shown = true
  local v = envVersion()
  if not self.job or (self.job.cancelled and not self.hold) then self:start()
  elseif v ~= nil and self.version ~= nil and v ~= self.version then
    self:start(true)                   -- moved while hidden: judged again now, the rows shown kept until it is whole
  else self:drive() end
  self:paintRows()
  self:paintCount()
end
function V:Hide()
  self.shown = false
  self:drive()
  if self.pickerOn then self:pickerShow(false) end
  pcall(K().tipHide)
end
function V:Paint(scopes, env)
  self.paints = self.paints + 1
  if isTable(env) then self.env = env end
  local v = envVersion()
  -- the character's state moved (Track, accept, hand in, a level ...): judged again while the rows shown, their
  -- order, the scroll place and the selection stay (review V2). Hidden: nothing now; the next show judges.
  if self.shown and not self.job then self:start()
  elseif self.shown and v ~= nil and self.version ~= nil and v ~= self.version then self:start(true) end
  self:paintHead()
  self:paintRows()
  self:paintCount()
end

-- ---- the column picker --------------------------------------------------------------------------------------------

function V:pickerFrame()
  if self.picker then return self.picker end
  local Sk, C = K(), K().C
  local p = CreateFrame("Frame", nil, self.frame)
  self.picker = p
  call(p, "EnableMouse", true)
  local bg = Sk.rect(p, C.bar, "BACKGROUND")
  call(bg, "SetAllPoints", p)
  Sk.edge(p, C.edge)
  self.pickTitle = Sk.text(p, "head", C.gold)
  call(self.pickTitle, "SetText", "Columns shown")
  call(p, "Hide")
  return p
end

function V:pickLine(i)
  local l = self.pickPool[i]
  if l then return l end
  local Sk, C = K(), K().C
  local p = self.picker
  local b = CreateFrame("Button", nil, p)
  l = { b = b }
  l.box = Sk.rect(b, C.input, "ARTWORK")
  l.boxEdge = {}
  l.tick = Sk.rect(b, C.gold, "ARTWORK", 2)
  l.fs = Sk.text(b, "line", C.text)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  call(hl, "SetAllPoints", b)
  call(hl, "SetColorTexture", 1, 0.82, 0.3, 0.14)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "AnyUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() if l.act then guarded("the All quests column picker", l.act) end end)
  end
  self.pickPool[i] = l
  return l
end

function V:paintPicker()
  local p = self:pickerFrame()
  local Z, C, q = TV.SIZE, K().C, Q()
  local on = {}
  for _, k in ipairs(self.cols) do on[k] = true end
  local entries = {}
  for _, c in ipairs(q and q.columns() or {}) do
    entries[#entries + 1] = { key = c.key, text = c.title, on = on[c.key] == true, fixed = c.key == "name" }
  end
  entries[#entries + 1] = { reset = true, text = "Default columns" }
  if not self.viaPopup then entries[#entries + 1] = { close = true, text = "Close" } end
  local H = Z.pickPad * 2 + 20 + #entries * Z.pickLine
  call(p, "SetSize", Z.pickW, H)
  call(self.pickTitle, "ClearAllPoints")
  call(self.pickTitle, "SetPoint", "TOPLEFT", p, "TOPLEFT", Z.pickPad + 2, -Z.pickPad)
  local okL, lv = call(p, "GetFrameLevel")
  local lines = {}
  for i, e in ipairs(entries) do
    local l = self:pickLine(i)
    local top = Z.pickPad + 20 + (i - 1) * Z.pickLine
    call(l.b, "ClearAllPoints")
    call(l.b, "SetPoint", "TOPLEFT", p, "TOPLEFT", 4, -top)
    call(l.b, "SetPoint", "TOPRIGHT", p, "TOPRIGHT", -4, -top)
    call(l.b, "SetHeight", Z.pickLine)
    if okL and type(lv) == "number" then call(l.b, "SetFrameLevel", lv + 2) end
    call(l.b, "Show")
    local boxed = not (e.reset or e.close)
    call(l.box, "ClearAllPoints"); call(l.tick, "ClearAllPoints")
    call(l.box, "SetPoint", "LEFT", l.b, "LEFT", 6, 0)
    call(l.box, "SetSize", 12, 12)
    call(l.tick, "SetPoint", "CENTER", l.box, "CENTER", 0, 0)
    call(l.tick, "SetSize", 6, 6)
    call(l.box, boxed and "Show" or "Hide")
    call(l.tick, (boxed and e.on) and "Show" or "Hide")
    call(l.fs, "ClearAllPoints")
    call(l.fs, "SetPoint", "LEFT", l.b, "LEFT", boxed and 26 or 8, 0)
    call(l.fs, "SetPoint", "RIGHT", l.b, "RIGHT", -6, 0)
    call(l.fs, "SetText", e.fixed and (e.text .. " (always)") or e.text)
    local c = e.fixed and C.dim or ((e.reset or e.close) and C.gold or C.text)
    call(l.fs, "SetTextColor", c[1], c[2], c[3], 1)
    call(l.b, "EnableMouse", not e.fixed)
    if e.reset then l.act = function() local qq = Q() self:setColumns(qq and qq.defaultColumns() or {}) end
    elseif e.close then l.act = function() self:pickerShow(false) end
    elseif e.fixed then l.act = nil
    else local key = e.key; l.act = function() self:toggleColumn(key) end end
    lines[#lines + 1] = { key = e.key, text = e.text, on = e.on, fixed = e.fixed or nil, reset = e.reset or nil,
      close = e.close or nil, top = top }
  end
  for i = #entries + 1, #self.pickPool do call(self.pickPool[i].b, "Hide") end
  self.view.picker = lines
end

-- on: true shows the picker. Through NS.Window.popup when the shell has it (a child of the window's catcher: a click
-- outside or Escape closes it), else as a plain child of the view with a Close line.
function V:pickerShow(on)
  local p = self:pickerFrame()
  local W = NS.Window
  if on then
    self.pickerOn = true
    self.viaPopup = false
    call(p, "ClearAllPoints")
    call(p, "SetPoint", "TOPRIGHT", self.colBtn, "BOTTOMRIGHT", 0, -4)
    if isTable(W) and isFn(W.popup) then
      local ok, r = pcall(W.popup, p, function()
        self.pickerOn = false; self.view.picker = false
        pcall(K().setOn, self.colBtn, false)          -- an outside click or Escape: the button unlit too (V11)
      end)
      if ok and r ~= false then self.viaPopup = true
      elseif not ok then caught("All quests: the column picker", r) end
    end
    if not self.viaPopup then
      local okL, lv = call(self.frame, "GetFrameLevel")
      if okL and type(lv) == "number" then call(p, "SetFrameLevel", lv + 20) end
    end
    self:paintPicker()
    call(p, "Show")
    K().setOn(self.colBtn, true)
  else
    self.pickerOn = false
    -- its own frame only: a later popup that replaced the picker stays open (popupClose(frame [, why]))
    if self.viaPopup and isTable(W) and isFn(W.popupClose) then pcall(W.popupClose, p, "closed") end
    self.viaPopup = false
    call(p, "Hide")
    self.view.picker = false
    K().setOn(self.colBtn, false)
  end
  self.view.pickerVia = on and (self.viaPopup and "popup" or "view") or nil
  return self.pickerOn
end

---------------------------------------------------------------------------------------------------------------
-- The shell (NS.Window.view) and /candle table
---------------------------------------------------------------------------------------------------------------

local function viewOf(frame)
  if isTable(frame) and TV.instances[frame] then return TV.instances[frame] end
  return TV.last
end

TV.def = {
  key = TV.KEY, title = TV.TITLE, order = TV.ORDER,
  build = function(parent) return TV.create(parent).frame end,
  layout = function(frame, w, h) local v = viewOf(frame) if v then v:Layout(w, h) end end,
  paint = function(frame, scopes, env) local v = viewOf(frame) if v then v:Paint(scopes, env) end end,
  onShow = function(frame) local v = viewOf(frame) if v then v:Show() end end,
  onHide = function(frame) local v = viewOf(frame) if v then v:Hide() end end,
}

TV.registered = false
TV.why = "not tried"
function TV.register()
  if TV.registered then return true end
  -- the shell's host: NS.Window.registerView(spec) (planning session, 2026-11-21: NS.Window.view is the table of
  -- what the paints drew, made callable by the shell), else a callable NS.Window.view; neither = no shell
  local W = NS.Window
  local host = nil
  if isTable(W) then
    if isFn(W.registerView) then host = W.registerView
    elseif callable(W.view) then host = function(spec) return W.view(spec) end end
  end
  if not host then
    TV.why = "the window has no view host (NS.Window.registerView): /candle table prints the rows in chat"
    return false
  end
  local ok, err = pcall(host, TV.def)
  if not ok then
    TV.why = "the view host refused it: " .. tostring(err)
    return false
  end
  TV.registered, TV.why = true, "registered as \"" .. TV.TITLE .. "\""
  return true
end

-- /candle table [text]: the first rows of the table's query in chat, judged a slice a frame (never at once)
local chatJob = nil
local function chatLines(job, spec, env)
  local rows = job:rows() or {}
  NS.print(TV.countText(job, spec, env))
  for i = 1, min(TV.CHAT_ROWS, #rows) do
    local r = rows[i]
    local cells = TV.cellsOf(r, { "name", "level", "state", "zone" }, env)
    NS.print("  " .. cells[1] .. "  \194\183  level " .. cells[2] .. "  \194\183  " .. cells[3] .. "  \194\183  " .. cells[4])
  end
  if #rows > TV.CHAT_ROWS then NS.print("  ... and " .. num(#rows - TV.CHAT_ROWS) .. " more") end
end
-- with the shell: /candle table alone shows the view (state:setView, then the window opened)
function TV.openView()
  local W = NS.Window
  local st = isTable(W) and W.state or nil
  if not (TV.registered and isTable(st) and isFn(st.setView)) then return false end
  local ok, err = pcall(st.setView, st, TV.KEY)
  if not ok then caught("/candle table", err) return false end
  if isFn(W.toggle) then
    local okT, errT = pcall(W.toggle, true)
    if not okT then caught("/candle table", errT) end
  end
  return true
end
function TV.chatCommand(rest)
  local q = Q()
  if not q then NS.print("the query is not loaded.") return end
  rest = type(rest) == "string" and rest:gsub("^%s+", ""):gsub("%s+$", "") or ""
  if rest == "" and TV.openView() then return end
  local key, desc = TV.sort()
  local spec = { filters = rest ~= "" and { text = rest } or {}, sort = { key = key, desc = desc } }
  local env = (isTable(NS.Panel) and isFn(NS.Panel.env) and NS.Panel.env()) or {}
  if not TV.registered then NS.print(TV.TITLE .. ": " .. TV.why) end
  local job = q.start(spec, env, { keep = true })
  if chatJob and chatJob.job then pcall(chatJob.job.cancel, chatJob.job) end
  -- ONE frame of ours for every use (review V16: a new one each time before)
  local okF, fr = TV.chatFrame ~= nil, TV.chatFrame
  if not okF and isFn(CreateFrame) then
    okF, fr = pcall(CreateFrame, "Frame")
    if okF and isTable(fr) then TV.chatFrame = fr end
  end
  if okF and isTable(fr) and isFn(fr.SetScript) then
    NS.print("judging " .. (rest ~= "" and ("quests with \"" .. rest .. "\"") or "every quest") .. " ...")
    chatJob = { job = job, frame = fr }
    fr:SetScript("OnUpdate", function(me)
      local ok, done = pcall(job.step, job, budget())
      if not ok then caught("/candle table", done) me:SetScript("OnUpdate", nil) return end
      if done then
        me:SetScript("OnUpdate", nil)
        guarded("/candle table", chatLines, job, spec, env)
      end
    end)
  else
    while not job:step(budget()) do end
    chatLines(job, spec, env)
  end
end
if isFn(NS.command) then
  NS.command("table", function(rest) TV.chatCommand(rest) end, "Quest index (without the window's views: its first rows in chat; table <text>: only quests with that text, in chat)")
end

-- (M1-236) the small face taken late: every table that was laid out lays itself out again at the size it was last
-- given. Its filter bar's chips were placed by the fall back's widths (the bar is laid out first, the table under
-- its new height) and a row with a reputation cell was as tall as the fall back's letters made it. A table never
-- laid out does nothing; a hidden one is laid out all the same, so it is right when it shows.
do
  local Sk = K()
  if isTable(Sk) and isFn(Sk.onSmallFace) then
    Sk.onSmallFace(function()
      for _, v in pairs(TV.instances) do
        if v.inner then guarded("All quests: the small face", v.Layout, v, v.w, v.h) end
      end
    end)
  end
end

TV.register()
if isFn(NS.onStart) then NS.onStart(function() TV.register(); TV.listenNames() end) end

return TV
