-- Kobold's Candle: the filter bar (wave C, FILTERS; notes/filters.md). One component any list of quests can hold:
-- a row of chips, one per filter of Query.lua, each with a menu; the spec it makes is Query's own and runs through
-- Query.run unchanged. It draws with the kit (Skin.lua) and makes no game call beyond frames and fonts; nothing is
-- saved here (the holder keeps the spec when it wants to).
--
--   NS.Filters.create(parent, opts) -> bar
--     opts.keys      the filter keys of Query.filters() to show, in order (default Filters.DEFAULT_KEYS); a key Query
--                    does not know is left out (bar.notes says so)
--     opts.onChange  fn(spec): once per change (a click, a cleared chip, typed numbers 0.3 s after the last key)
--     opts.spec      the spec shown at first (set() is not a change: onChange does not fire)
--     opts.env       a table or fn() -> env (the character's level for "around your level", the zone list); default
--                    NS.env()
--     opts.values    { [key] = list | fn(env) -> list } choices for a set filter Query gives none for (giver, hub,
--                    rewardItem, ...), shaped like Query.values: { {value, text [, group]} }
--     opts.onLayout  fn(height): the bar laid itself out again (a chip's text changed) and its height is this
--     opts.more      filter keys behind ONE "More filters" chip (after the chips): its menu lists those not on the
--                    bar; choosing one adds its chip (no change; a chip with a menu opens it). An added chip stays
--                    while set and has an x at all times, which clears it and takes it off the bar. A spec that sets
--                    a `more` filter shows its chip; clear() takes the added chips off. Absent: exactly as before.
--   bar.keys()                the chips on the bar now (the default set, then the added ones in `more` order)
--   bar.moreKeys() / bar.moreChip()
-- The keyboard (review F1): while a box of a menu holds it, only the player takes it away (a click elsewhere, a
-- menu line, Enter, Escape, the menu closing or hidden); no repaint, commit, set() or Layout() touches that box.
--   bar.frame                 the bar's frame (a child of parent; the holder anchors it)
--   bar.Layout(w) -> height   wraps the chips onto as many lines as needed at width w; the frame's size is set
--   bar.spec() -> spec        a copy: { filters = {...} } plus any other field of the spec given (sort, columns)
--   bar.set(spec)             shows that spec (no onChange)
--   bar.summary() -> text     Query.describe(spec, env): "Zone: Westfall · Level 10 to 18 · Can take"
--   bar.clear()               every filter off (one onChange when anything was set)
--   bar.open(key) / bar.close() / bar.menuKey() / bar.menuRows() / bar.view   (tests, holders)
-- Each may be called with a dot or a colon.
--
-- Menus are popups: NS.Window.popup(frame, onClose) when the window has it (it makes the menu a child of the
-- full-screen catcher, RULES.md); without it the menu is a plain child of the bar's parent, a level above the bar,
-- with a Close control (and the chip again) to close it. Each line of a menu is a box of its own, a level above the
-- menu's, with a HIGHLIGHT texture (PLAN.md 7, 2026-11-21: the proof in game that the mouse reaches it).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Filters = {}
NS.Filters = Filters

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end

-- The chips of a bar nobody chose keys for: level range, kind (Query's "labels": dungeon, raid, PvP, class,
-- profession, elite ... and the objective kinds), state, only chains (Query's "chain" set to true), zone.
Filters.DEFAULT_KEYS = { "level", "labels", "state", "chain", "zone" }
Filters.GAP = 6             -- between two chips on a line
Filters.LINE_GAP = 4        -- between two lines of chips
Filters.X_GAP = 3           -- between a set chip and its x
Filters.CHIP_PAD_X, Filters.CHIP_PAD_Y = 9, 4   -- Skin.chip's own padding (the hugger's)
Filters.MENU_W = 236
Filters.MENU_ROW = 22
Filters.MENU_ROWS = 14      -- lines shown before the menu scrolls
Filters.MENU_TOP = 26       -- the menu's title line
Filters.TYPE_WAIT = 0.3     -- typed numbers become a change this long after the last key
Filters.AROUND = 3          -- "around your level": that many levels either side
Filters.PRESETS = { { 1, 10 }, { 10, 20 }, { 20, 30 }, { 30, 40 }, { 40, 50 }, { 50, 60 } }
Filters.LEVEL_CAP = 60
Filters.MORE_TEXT = "More filters"
-- what an edit box takes: two digits for a level, seven for the number filters (XP, money in copper: review F3)
Filters.MAX_LETTERS = { range = 2, number = 7, text = 60 }
Filters.BOX_W = { range = 44, number = 64 }
-- Set filters Query reads `true` for (Query.lua: chain "true = in any chain", rep "true = any reputation"): with
-- no list of choices their chip is a toggle.
Filters.TRUE_OK = { chain = true, rep = true }

local function K() return NS.Skin end
local function Q() return NS.Query end

local function shallow(t)
  if not isTable(t) then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = isTable(v) and shallow(v) or v end
  return o
end

-- a set value as a list (Query's asSet takes a value or a list; extra named fields are kept)
local function asList(v)
  if v == nil or type(v) == "boolean" then return {} end   -- chain/rep true = "any", false = "none": not a member
  if isTable(v) then
    local o = {}
    for _, x in ipairs(v) do o[#o + 1] = x end
    return o
  end
  return { v }
end
local function named(v)
  local o = {}
  if isTable(v) then for k, x in pairs(v) do if type(k) ~= "number" then o[k] = shallow(x) end end end
  return o
end
local function has(list, x) for _, y in ipairs(list) do if y == x then return true end end return false end

-- deep equality of two filter values (review F7: no change, no onChange)
local function same(a, b)
  if a == b then return true end
  if not (isTable(a) and isTable(b)) then return false end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local function isOff(def, v)
  if v == nil then return true end
  -- false is "off" for a set filter (Query's asSet(false) is nil: rep = false is off, review F8), but a flag's
  -- "hide them" and chain's "in no chain" (Query.lua) are values
  if v == false then return def.kind ~= "flag" and def.key ~= "chain" end
  if def.kind == "set" then
    if v == true then return false end
    if isTable(v) then
      if #v > 0 then return false end
      return not (isTable(v.none) and #v.none > 0)
    end
    return false
  elseif def.kind == "range" then
    if type(v) == "number" then return false end
    if not isTable(v) then return true end
    return tonumber(v.min or v[1]) == nil and tonumber(v.max or v[2]) == nil
  elseif def.kind == "number" then
    if type(v) == "number" then return false end
    return not (isTable(v) and tonumber(v.min or v[1]))
  elseif def.kind == "text" then
    return type(v) ~= "string" or not v:find("%S")
  elseif def.kind == "flag" then
    return v ~= true and v ~= false and not isTable(v) and v ~= "all"
  end
  return false
end

local function rangeOf(v)
  if type(v) == "number" then return v, v end
  if not isTable(v) then return nil, nil end
  return tonumber(v.min or v[1]), tonumber(v.max or v[2])
end

local GROUP_TEXT = { objective = "Objective" }

---------------------------------------------------------------------------------------------------------------

function Filters.create(parent, opts)
  opts = isTable(opts) and opts or {}
  local Sk, Qy = K(), Q()
  if not (isTable(Sk) and isTable(Qy) and isFn(CreateFrame)) then return nil end
  local C = Sk.C
  local o = { filters = {}, extra = {}, w = 0, height = 0, chips = {}, defs = {}, keys = {}, notes = {},
    menuKey = false, menuOff = 0, pool = {}, boxes = {}, token = 0, pending = false, fired = 0, popup = false,
    syncing = false, boxText = {}, focus = false, base = {}, more = {}, isMore = {}, added = {} }
  local api = { notes = o.notes, view = { chips = {}, lines = 0 } }

  local function env()
    if isFn(opts.env) then
      local ok, e = pcall(opts.env)
      if ok and isTable(e) then return e end
    elseif isTable(opts.env) then
      return opts.env
    end
    if isFn(NS.env) then
      local ok, e = pcall(NS.env)
      if ok and isTable(e) then return e end
    end
    return {}
  end

  local function takeKeys(list, into)
    for _, key in ipairs(list) do
      local def = (opts.defs and opts.defs[key]) or Qy.filter(key)
      if def and not o.defs[key] then
        into[#into + 1] = key
        o.defs[key] = def
      else
        o.notes[#o.notes + 1] = def and ("filter \"" .. tostring(key) .. "\" asked for twice")
          or ("no filter \"" .. tostring(key) .. "\" in Query: left out")
      end
    end
  end
  takeKeys(isTable(opts.keys) and opts.keys or Filters.DEFAULT_KEYS, o.base)
  -- opts.more: filters behind ONE "More filters" chip; choosing one adds its chip to the bar (notes/filters.md)
  if isTable(opts.more) then takeKeys(opts.more, o.more) end
  for _, k in ipairs(o.more) do o.isMore[k] = true end
  -- o.keys = the chips on the bar now: the default set, then the added ones in the order of `more`
  local function rekey()
    local out = {}
    for _, k in ipairs(o.base) do out[#out + 1] = k end
    for _, k in ipairs(o.more) do if o.added[k] then out[#out + 1] = k end end
    o.keys = out
  end
  rekey()

  local frame = CreateFrame("Frame", nil, parent)
  api.frame = frame

  -- a click of ours never loses its error (NS.caught)
  local function safe(where, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and isFn(NS.caught) then NS.caught("the filter bar (" .. where .. ")", err) end
    return ok
  end

  ---------------------------------------------------------------- the spec
  local function specNow()
    local s = shallow(o.extra)
    s.filters = {}
    for k, v in pairs(o.filters) do s.filters[k] = shallow(v) end
    return s
  end

  local function fire()
    o.fired = o.fired + 1
    if isFn(opts.onChange) then safe("onChange", opts.onChange, specNow()) end
  end

  local relayout, paintMenu

  local function setValue(key, v, quiet)
    local def = o.defs[key] or Qy.filter(key)
    if def and isOff(def, v) then v = nil end
    if same(o.filters[key], v) then return false end     -- nothing changed: no repaint, no onChange (F7)
    o.filters[key] = v
    if v ~= nil and o.isMore[key] and not o.added[key] then o.added[key] = true; rekey() end
    relayout()
    if o.menuKey then paintMenu() end
    if not quiet then fire() end
    return true
  end

  ---------------------------------------------------------------- typed numbers, coalesced
  local function flush()
    if not o.pending then return end
    local p = o.pending
    o.pending = false
    o.token = o.token + 1
    setValue(p.key, p.value)
  end
  local function typed(key, value)
    o.pending = { key = key, value = value }
    o.token = o.token + 1
    local mine = o.token
    local later = isFn(NS.after) and NS.after(Filters.TYPE_WAIT, function()
      if o.token == mine then safe("typing", flush) end
    end)
    if not later then flush() end
  end

  ---------------------------------------------------------------- the chips
  local function chipText(key)
    local def = o.defs[key]
    local v = o.filters[key]
    if v == nil then return def.title, false end
    local sp = { filters = { [key] = v } }
    if key == "hub" and o.filters.zone ~= nil then sp.filters.zone = o.filters.zone end   -- hub names come from the zones
    local ok, text, parts = pcall(Qy.describe, sp, env())
    if ok and isTable(parts) then
      for _, p in ipairs(parts) do if p.key == key and type(p.text) == "string" and p.text ~= "" then return p.text, true end end
    end
    return def.title, true
  end

  local press, clearKey
  local all = {}
  for _, k in ipairs(o.base) do all[#all + 1] = k end
  for _, k in ipairs(o.more) do all[#all + 1] = k end
  for _, key in ipairs(all) do
    local c = { key = key }
    c.b = Sk.chip(frame, o.defs[key].title, function() press(key) end)
    c.fs = Sk.state[c.b] and Sk.state[c.b].fs
    call(c.b, "RegisterForClicks", "AnyUp")
    c.x, c.xfs = Sk.link(frame, "chip", C.dim, function() clearKey(key) end)
    call(c.xfs, "SetText", "x")
    call(c.x, "Hide"); call(c.xfs, "Hide")
    if isFn(c.x.SetScript) then
      c.x:SetScript("OnEnter", function(me) safe("tip", Sk.tipShow, me, { { text = (o.isMore[key] and o.filters[key] == nil)
        and ("Take " .. o.defs[key].title .. " off the bar") or ("Clear " .. o.defs[key].title) } }) end)
      c.x:SetScript("OnLeave", function() safe("tip", Sk.tipHide) end)
    end
    call(c.b, "Hide"); call(c.fs, "Hide")    -- Layout shows the chips on the bar
    o.chips[key] = c
  end
  -- the "More filters" chip (only with opts.more)
  if #o.more > 0 then
    local mc = { key = "more" }
    mc.b = Sk.chip(frame, Filters.MORE_TEXT, function() press("more") end)
    mc.fs = Sk.state[mc.b] and Sk.state[mc.b].fs
    call(mc.b, "RegisterForClicks", "AnyUp")
    o.moreC = mc
  end
  o.clearB, o.clearFs = Sk.link(frame, "chip", C.gold, function() api.clear() end)
  call(o.clearFs, "SetText", "Clear all")
  call(o.clearB, "Hide"); call(o.clearFs, "Hide")

  local function anySet() for _ in pairs(o.filters) do return true end return false end

  function relayout()
    local h0 = o.height
    if o.w > 0 then api.Layout(o.w) end
    if o.height ~= h0 and isFn(opts.onLayout) then safe("onLayout", opts.onLayout, o.height) end
  end

  local function measure(fs) return (Sk.textWidth(fs, "chip")) end

  function api.Layout(a, b)
    local w = tonumber(a == api and b or a) or o.w or 0
    o.w = w
    local padX, padY = Filters.CHIP_PAD_X, Filters.CHIP_PAD_Y
    local rowH = floor(Sk.textHeight(o.chips[o.keys[1] or ""] and o.chips[o.keys[1]].fs or o.clearFs, "chip") + 2 * padY + 0.5)
    local x, y, lines = 0, 0, 1
    local view = { chips = {}, lines = 1, rowH = rowH, w = w, menu = api.view and api.view.menu }
    local function put(width)
      if x > 0 and x + width > w then
        x, y, lines = 0, y + rowH + Filters.LINE_GAP, lines + 1
      end
      local at = x
      x = x + width + Filters.GAP
      return at, y
    end
    local onBar = {}
    for _, key in ipairs(o.keys) do onBar[key] = true end
    for key, c in pairs(o.chips) do
      if not onBar[key] then call(c.b, "Hide"); call(c.fs, "Hide"); call(c.x, "Hide"); call(c.xfs, "Hide") end
    end
    for _, key in ipairs(o.keys) do
      local c = o.chips[key]
      local text, set = chipText(key)
      Sk.setLabel(c.b, text)
      Sk.setOn(c.b, set)
      if c.cut then call(c.fs, "SetWidth", 0); c.cut = false end
      local withX = set or o.isMore[key] == true     -- an added chip's x takes it off the bar again
      local xw = withX and (Filters.X_GAP + measure(c.xfs) + 4) or 0
      local cw = measure(c.fs) + 2 * padX
      if cw + xw > w and w > 0 then        -- wider than the bar: the text is cut to fit (the client adds "...")
        local room = max(20, w - xw - 2 * padX)
        call(c.fs, "SetWidth", room)
        c.cut = true
        cw = room + 2 * padX
      end
      local cx, cy = put(cw + xw)
      Sk.place(c.b, "TOPLEFT", frame, "TOPLEFT", cx, -cy)
      call(c.b, "Show"); call(c.fs, "Show")
      if withX then
        call(c.xfs, "ClearAllPoints")
        call(c.xfs, "SetPoint", "LEFT", c.b, "RIGHT", Filters.X_GAP + 2, 0)   -- beside its chip, anchored to it
        call(c.x, "Show"); call(c.xfs, "Show")
      else
        call(c.x, "Hide"); call(c.xfs, "Hide")
      end
      view.chips[#view.chips + 1] = { key = key, text = text, on = set, x = cx, y = cy, w = cw, xw = xw, line = lines }
    end
    local mc = o.moreC
    if mc then
      local left = false
      for _, k in ipairs(o.more) do if not o.added[k] then left = true end end
      if left then
        if mc.cut then call(mc.fs, "SetWidth", 0); mc.cut = false end
        local cw = measure(mc.fs) + 2 * padX
        if cw > w and w > 0 then
          local room = max(20, w - 2 * padX)
          call(mc.fs, "SetWidth", room)
          mc.cut, cw = true, room + 2 * padX
        end
        local cx, cy = put(cw)
        Sk.setOn(mc.b, o.menuKey == "more")
        Sk.place(mc.b, "TOPLEFT", frame, "TOPLEFT", cx, -cy)
        call(mc.b, "Show"); call(mc.fs, "Show")
        view.more = { x = cx, y = cy, w = cw, line = lines }
      else
        call(mc.b, "Hide"); call(mc.fs, "Hide")
      end
    end
    if anySet() then
      local cw = measure(o.clearFs) + 4
      local cx, cy = put(cw)
      call(o.clearFs, "ClearAllPoints")
      call(o.clearFs, "SetPoint", "LEFT", frame, "TOPLEFT", cx + 2, -cy - rowH / 2)
      call(o.clearB, "Show"); call(o.clearFs, "Show")
      view.clear = { x = cx, y = cy, w = cw, line = lines }
    else
      call(o.clearB, "Hide"); call(o.clearFs, "Hide")
    end
    local h = lines * rowH + (lines - 1) * Filters.LINE_GAP
    view.lines, view.h = lines, h
    o.height = h
    call(frame, "SetSize", max(w, 1), h)
    api.view = view
    api.height = h
    return h
  end
  -- (M1-236) the small face taken late: every chip was placed by its label's width in the fall back's letters, so
  -- the bar lays itself out again at the width it was last given, and tells its holder when its height changed.
  -- Nothing for a bar never laid out (the two rails below place the chips themselves). An open menu hangs on its
  -- chip and moves with it.
  if isFn(Sk.onSmallFace) then Sk.onSmallFace(function() if o.w > 0 then relayout() end end) end

  ---------------------------------------------------------------- the menus' model
  local function valuesFor(key)
    local src = isTable(opts.values) and opts.values[key]
    if isFn(src) then
      local ok, l = pcall(src, env())
      if ok and isTable(l) then return l end
    elseif isTable(src) then
      return src
    end
    local ok, l = pcall(Qy.values, key, env())
    if ok and isTable(l) then return l end
    return nil
  end

  -- the kind of control a chip is: "menu" or "toggle"
  local function chipKind(key)
    local def = o.defs[key]
    if def.kind == "flag" then return "toggle" end
    if def.kind == "set" and Filters.TRUE_OK[key] and not valuesFor(key) then return "toggle" end
    return "menu"
  end

  local function toggleValue(key, x)
    local v = o.filters[key]
    if opts.single and opts.single[key] then
      api.close()
      setValue(key, x)
      return
    end
    local list = asList(v)
    local keep = named(v)
    local out = {}
    local found = false
    for _, y in ipairs(list) do if y == x then found = true else out[#out + 1] = y end end
    if not found then out[#out + 1] = x end
    for k, y in pairs(keep) do out[k] = y end
    setValue(key, out)
  end

  -- a line of a box menu was clicked (a preset, Any): the player chose it over what was being typed, so the typed
  -- value is dropped (review F6), the keyboard goes back (the player clicked elsewhere), and the boxes are written
  local dropBoxFocus
  local function choose(key, v)
    o.pending = false
    o.token = o.token + 1
    dropBoxFocus()
    o.boxSync = true
    if not setValue(key, v) and o.menuKey then paintMenu() end   -- unchanged: still write the boxes back
  end

  local function rangeRows(key, rows)
    local lo, hi = rangeOf(o.filters[key])
    rows[#rows + 1] = { kind = "box", key = key, two = true, labels = { "From", "to" } }
    local e = env()
    local function preset(text, a, b)
      rows[#rows + 1] = { kind = "value", text = text, on = lo == a and hi == b, act = function()
        choose(key, { min = a, max = b })
      end }
    end
    if type(e.level) == "number" and e.level > 0 then
      local a, b = max(1, e.level - Filters.AROUND), min(Filters.LEVEL_CAP, e.level + Filters.AROUND)
      preset("Around your level (" .. a .. " to " .. b .. ")", a, b)
    end
    for _, p in ipairs(Filters.PRESETS) do preset(p[1] .. " to " .. p[2], p[1], p[2]) end
    rows[#rows + 1] = { kind = "value", text = "Any", on = lo == nil and hi == nil, act = function()
      choose(key, nil)
    end }
  end

  -- -> rows { kind = "head" | "value" | "box" | "note", text, on, act, group }
  local addChip
  local function menuRows(key)
    local def = o.defs[key]
    local rows = {}
    if key == "more" then
      for _, k in ipairs(o.more) do
        if not o.added[k] then
          local d = o.defs[k]
          rows[#rows + 1] = { kind = "value", plain = true, key = k, text = d.title, on = false,
            act = function() addChip(k) end }
        end
      end
      return rows
    end
    if not def then return rows end
    local v = o.filters[key]
    if def.kind == "range" then
      rangeRows(key, rows)
    elseif def.kind == "number" or def.kind == "text" then
      rows[#rows + 1] = { kind = "box", key = key, two = false,
        labels = { def.kind == "number" and "At least" or "Contains" }, numeric = def.kind == "number" }
      rows[#rows + 1] = { kind = "value", text = "Any", on = v == nil, act = function() choose(key, nil) end }
    else
      local list = asList(v)
      local any = opts.anyText and opts.anyText[key] or "Any"
      rows[#rows + 1] = { kind = "value", text = any, on = isOff(def, v), act = function() setValue(key, nil) end }
      local values = valuesFor(key)
      if values and type(v) == "boolean" then
        -- chain / rep given as true (any) or false (none) alongside a list: one ticked line to take it off (F8)
        rows[#rows + 1] = { kind = "value", text = (chipText(key)), on = true, act = function() setValue(key, nil) end }
      end
      if not values then
        -- no fixed choices (giver, hub, reward item ...): what is set can be taken off here; it is chosen elsewhere
        rows[#rows + 1] = { kind = "note", text = "Chosen from a quest's page or a list" }
        if v == true then rows[#rows + 1] = { kind = "value", text = chipText(key), on = true, act = function() setValue(key, nil) end } end
        for _, x in ipairs(list) do
          local one = Qy.describe({ filters = { [key] = x } }, env())
          rows[#rows + 1] = { kind = "value", text = one, on = true, value = x, act = function() toggleValue(key, x) end }
        end
      else
        local groups, lastG = {}, {}
        for _, e in ipairs(values) do if e.group ~= nil then groups[e.group] = true end end
        local grouped = next(groups) ~= nil
        local first = true
        for _, e in ipairs(values) do
          if grouped and (first or e.group ~= lastG[1]) then
            rows[#rows + 1] = { kind = "head", text = e.group ~= nil and (GROUP_TEXT[e.group] or tostring(e.group)) or def.title }
          end
          first, lastG[1] = false, e.group
          local x = e.value
          rows[#rows + 1] = { kind = "value", text = tostring(e.text or x), on = has(list, x), value = x, group = e.group,
            act = function() toggleValue(key, x) end }
        end
      end
    end
    return rows
  end

  ---------------------------------------------------------------- the menu's frame
  local menu
  local function buildMenu()
    if menu then return menu end
    local m = CreateFrame("Frame", nil, parent)
    menu = { frame = m }
    call(m, "Hide")
    call(m, "EnableMouse", true)
    call(m, "EnableMouseWheel", true)
    call(m, "SetClipsChildren", true)
    call(Sk.rect(m, C.panel, "BACKGROUND"), "SetAllPoints", m)
    Sk.edge(m, C.edge)
    menu.close, menu.closeFs = Sk.link(m, "small", C.dim, function() api.close() end)
    call(menu.closeFs, "SetText", "Close")
    call(menu.closeFs, "SetPoint", "TOPRIGHT", m, "TOPRIGHT", -8, -7)
    menu.title = Sk.text(m, "chip", C.gold)
    call(menu.title, "SetPoint", "TOPLEFT", m, "TOPLEFT", 10, -7)
    call(menu.title, "SetPoint", "RIGHT", menu.closeFs, "LEFT", -8, 0)   -- never under Close: anchored to it
    menu.thumb = Sk.rect(m, C.scroll, "ARTWORK")
    call(menu.thumb, "SetWidth", 3)
    call(menu.thumb, "Hide")
    if isFn(m.SetScript) then
      m:SetScript("OnMouseWheel", function(_, d) safe("wheel", function()
        local n = menu.count or 0
        local most = max(0, n - Filters.MENU_ROWS)
        o.menuOff = max(0, min(most, o.menuOff - (tonumber(d) or 0) * 3))
        paintMenu()
      end) end)
    end
    return menu
  end

  local function menuLevel()
    local ok, lv = call(menu.frame, "GetFrameLevel")
    return (ok and type(lv) == "number") and lv or nil
  end

  local function poolRow(i)
    local r = o.pool[i]
    if r then return r end
    local m = menu.frame
    local b = CreateFrame("Button", nil, m)
    r = { b = b }
    call(b, "EnableMouse", true)
    call(b, "RegisterForClicks", "AnyUp")
    local okH, hl = pcall(b.CreateTexture, b, nil, "HIGHLIGHT")
    if okH and isTable(hl) then
      call(hl, "SetAllPoints", b)
      call(hl, "SetColorTexture", 1, 0.82, 0.3, 0.14)
      r.hl = hl
    end
    r.box = Sk.rect(b, C.input, "ARTWORK")
    call(r.box, "SetSize", 12, 12)
    call(r.box, "SetPoint", "LEFT", b, "LEFT", 8, 0)
    r.boxEdge = Sk.edge(b, C.chipEdge, "ARTWORK", 1)
    for _, t in pairs(r.boxEdge) do call(t, "ClearAllPoints") end
    call(r.boxEdge.top, "SetPoint", "TOPLEFT", r.box, "TOPLEFT", 0, 0); call(r.boxEdge.top, "SetPoint", "TOPRIGHT", r.box, "TOPRIGHT", 0, 0)
    call(r.boxEdge.bottom, "SetPoint", "BOTTOMLEFT", r.box, "BOTTOMLEFT", 0, 0); call(r.boxEdge.bottom, "SetPoint", "BOTTOMRIGHT", r.box, "BOTTOMRIGHT", 0, 0)
    call(r.boxEdge.left, "SetPoint", "TOPLEFT", r.box, "TOPLEFT", 0, 0); call(r.boxEdge.left, "SetPoint", "BOTTOMLEFT", r.box, "BOTTOMLEFT", 0, 0)
    call(r.boxEdge.right, "SetPoint", "TOPRIGHT", r.box, "TOPRIGHT", 0, 0); call(r.boxEdge.right, "SetPoint", "BOTTOMRIGHT", r.box, "BOTTOMRIGHT", 0, 0)
    r.tick = Sk.rect(b, C.chipOn, "OVERLAY")
    call(r.tick, "SetSize", 8, 8)
    call(r.tick, "SetPoint", "CENTER", r.box, "CENTER", 0, 0)
    r.fs = Sk.text(b, "small", C.text)
    if isFn(b.SetScript) then
      b:SetScript("OnClick", function()
        local row = r.row
        if row and isFn(row.act) then safe("a menu line", row.act) end
      end)
    end
    o.pool[i] = r
    return r
  end

  -- the edit boxes of a "box" line (made once, reused by every menu)
  local function boxFor(i)
    local bx = o.boxes[i]
    if bx then return bx end
    local m = menu.frame
    bx = { label = Sk.text(m, "small", C.dim) }
    bx.eb = Sk.editBox(m, "input", 44, 18)
    if bx.eb and isFn(bx.eb.SetScript) then
      local eb = bx.eb
      eb:SetScript("OnTextChanged", function(me) safe("typing", function()
        if o.syncing then return end
        local okT, t = call(me, "GetText")
        t = okT and type(t) == "string" and t or ""
        if t == o.boxText[i] then return end
        o.boxText[i] = t
        local key = o.menuKey
        if not key then return end
        local def = o.defs[key]
        if def.kind == "range" then
          local a = tonumber(o.boxText[1] or "")
          local b2 = tonumber(o.boxText[2] or "")
          typed(key, (a or b2) and { min = a, max = b2 } or nil)
        elseif def.kind == "number" then
          typed(key, tonumber(t))
        else
          typed(key, t)
        end
      end) end)
      eb:SetScript("OnEnterPressed", function(me) safe("typing", flush); call(me, "ClearFocus") end)
      eb:SetScript("OnEscapePressed", function(me) call(me, "ClearFocus") end)
      eb:SetScript("OnEditFocusGained", function() o.focus = i end)
      eb:SetScript("OnEditFocusLost", function()
        if o.focus == i then o.focus = false end
        safe("typing", flush)
      end)
    end
    o.boxes[i] = bx
    return bx
  end

  -- THE FOCUS RULE (review F1): while a box of ours holds the keyboard, nothing but the player takes it away
  -- (a click elsewhere, Enter, Escape, the menu closing). A repaint of the menu, the 0.3 s commit, the holder's
  -- set() or Layout() never hide, re-anchor, rewrite or unfocus that box: they update the rest around it.
  local function focused(i)
    local bx = o.boxes[i]
    if not (bx and bx.eb) then return false end
    local okF, f = call(bx.eb, "HasFocus")
    if okF and type(f) == "boolean" then return f end
    return o.focus == i
  end
  function dropBoxFocus()   -- the player's own act only (a menu line clicked, the menu closing)
    for i, bx in pairs(o.boxes) do if bx.eb and focused(i) then call(bx.eb, "ClearFocus") end end
    o.focus = false
  end

  local function syncBox(i, text, kind)
    local bx = o.boxes[i]
    if not (bx and bx.eb) then return end
    if focused(i) then return end            -- the text being typed is the player's
    call(bx.eb, "SetNumeric", kind ~= "text")
    call(bx.eb, "SetMaxLetters", Filters.MAX_LETTERS[kind] or 60)
    call(bx.eb, "SetWidth", Filters.BOX_W[kind] or (Filters.MENU_W - 90))
    o.syncing = true
    call(bx.eb, "SetText", text or "")
    o.syncing = false
    o.boxText[i] = text or ""
  end

  function paintMenu()
    if not (menu and o.menuKey) then return end
    local key = o.menuKey
    local def = o.defs[key]
    local rows = menuRows(key)
    menu.rows, menu.count = rows, #rows
    local m = menu.frame
    call(menu.title, "SetText", def and def.title or Filters.MORE_TEXT)
    local most = max(0, #rows - Filters.MENU_ROWS)
    if o.menuOff > most then o.menuOff = most end
    local shownN = min(#rows, Filters.MENU_ROWS)
    local RH, top0 = Filters.MENU_ROW, Filters.MENU_TOP
    call(m, "SetSize", Filters.MENU_W, top0 + shownN * RH + 8)
    local lv = menuLevel()
    local usedBox = {}          -- the boxes a drawn line uses; only the others are hidden (never the one typed in)
    local drawn = {}
    for n = 1, shownN do
      local row = rows[o.menuOff + n]
      local r = poolRow(n)
      r.row = row
      local top = top0 + (n - 1) * RH
      call(r.b, "ClearAllPoints")
      call(r.b, "SetPoint", "TOPLEFT", m, "TOPLEFT", 4, -top)
      call(r.b, "SetPoint", "TOPRIGHT", m, "TOPRIGHT", -8, -top)
      call(r.b, "SetHeight", RH)
      if lv then call(r.b, "SetFrameLevel", lv + 2) end
      call(r.fs, "ClearAllPoints")
      local isValue = row.kind == "value"
      local tickBox = isValue and not row.plain
      call(r.box, tickBox and "Show" or "Hide")
      for _, t in pairs(r.boxEdge) do call(t, tickBox and "Show" or "Hide") end
      call(r.tick, (tickBox and row.on) and "Show" or "Hide")
      if isValue and row.plain then         -- a line with no tick box (the More filters list)
        call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", 10, 0)
        call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -6, 0)
        Sk.font(r.fs, "small")
        Sk.ink(r.fs, C.text)
        call(r.fs, "SetText", row.text)
      elseif isValue then
        call(r.fs, "SetPoint", "LEFT", r.box, "RIGHT", 8, 0)
        call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -6, 0)
        Sk.font(r.fs, "small")
        Sk.ink(r.fs, row.on and C.gold or C.text)
        call(r.fs, "SetText", row.text)
      elseif row.kind == "head" then
        call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", 6, 0)
        call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -6, 0)
        Sk.ink(r.fs, C.dim)
        call(r.fs, "SetText", tostring(row.text):upper())
      elseif row.kind == "note" then
        call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", 8, 0)
        call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -6, 0)
        Sk.ink(r.fs, C.faint)
        call(r.fs, "SetText", row.text)
      else   -- box: label, box[, label, box], each anchored to the one before it
        call(r.fs, "SetText", "")
        local lo, hi = rangeOf(o.filters[key])
        local texts
        if row.two then texts = { lo and tostring(lo) or "", hi and tostring(hi) or "" }
        else
          local v = o.filters[key]
          texts = { type(v) == "number" and tostring(v) or (isTable(v) and tostring(v.min or v[1] or "")) or (type(v) == "string" and v) or "" }
        end
        local prev = nil
        for i, label in ipairs(row.labels) do
          local bx = boxFor(i)
          call(bx.label, "ClearAllPoints")
          if prev then call(bx.label, "SetPoint", "LEFT", prev, "RIGHT", 8, 0)
          else call(bx.label, "SetPoint", "LEFT", r.b, "LEFT", 8, 0) end
          call(bx.label, "SetText", label)
          call(bx.label, "Show")
          usedBox[i] = true
          if bx.eb then
            if not focused(i) then           -- the box being typed in stays exactly as it is
              call(bx.eb, "ClearAllPoints")
              call(bx.eb, "SetPoint", "LEFT", bx.label, "RIGHT", 6, 0)
              if lv then call(bx.eb, "SetFrameLevel", lv + 3) end
              if o.boxSync or o.boxText[i] == nil then syncBox(i, texts[i], def.kind) end
              local okS, s = call(bx.eb, "IsShown")
              if not (okS and s == true) then call(bx.eb, "Show") end
            end
            prev = bx.eb
          else
            prev = bx.label
          end
        end
        o.boxSync = false
      end
      call(r.b, "EnableMouse", isValue)
      call(r.b, "Show"); call(r.fs, "Show")
      drawn[#drawn + 1] = { kind = row.kind, text = row.text, on = row.on, top = top }
    end
    for n = shownN + 1, #o.pool do call(o.pool[n].b, "Hide") end
    for i, bx in pairs(o.boxes) do
      if not usedBox[i] then call(bx.label, "Hide"); if bx.eb then call(bx.eb, "Hide") end end
    end
    -- the scroll thumb: where the lines shown sit in the whole list
    if #rows > Filters.MENU_ROWS then
      local H = shownN * RH
      local th = max(12, floor(H * shownN / #rows))
      local ty = floor((H - th) * o.menuOff / most + 0.5)
      call(menu.thumb, "ClearAllPoints")
      call(menu.thumb, "SetPoint", "TOPRIGHT", m, "TOPRIGHT", -3, -(top0 + ty))
      call(menu.thumb, "SetHeight", th)
      call(menu.thumb, "Show")
    else
      call(menu.thumb, "Hide")
    end
    api.view.menu = { key = key, rows = #rows, shown = shownN, off = o.menuOff, lines = drawn, popup = o.popup }
  end

  ---------------------------------------------------------------- opening and closing
  local function closed()
    -- the menu went away (Close, the chip, a click outside, Escape): typed numbers are taken at once
    flush()
    for _, bx in pairs(o.boxes) do if bx.eb then call(bx.eb, "ClearFocus") end end
    o.focus = false
    local wasMore = o.menuKey == "more"
    o.menuKey = false
    o.boxText = {}
    api.view.menu = nil
    if wasMore and o.moreC then Sk.setOn(o.moreC.b, false) end
  end

  function api.close()
    if not o.menuKey then return false end
    local W = NS.Window
    if o.popup and isTable(W) and isFn(W.popupClose) then
      local okS, s = call(menu.frame, "IsShown")
      if okS and s == true then pcall(W.popupClose, menu.frame, "closed") end     -- only when it is still the popup
    end
    call(menu.frame, "Hide")
    if o.menuKey then closed() end
    return true
  end

  function api.open(a, b)
    local key = (a == api) and b or a
    if key == "more" then
      if not o.moreC then return false end
    elseif not o.defs[key] then
      return false
    end
    if opts.beforeOpen then opts.beforeOpen() end
    if o.menuKey then api.close() end
    if o.isMore[key] and not o.added[key] then o.added[key] = true; rekey(); relayout() end
    buildMenu()
    if not menu.hideHooked and isFn(menu.frame.HookScript) then
      -- hidden by anything (the window closing, its owner): the menu is closed and the keyboard given back
      menu.hideHooked = true
      pcall(menu.frame.HookScript, menu.frame, "OnHide", function() if o.menuKey then safe("closing", closed) end end)
    end
    o.menuKey, o.menuOff, o.boxSync, o.boxText = key, 0, true, {}
    local c = key == "more" and o.moreC or o.chips[key]
    if key == "more" then Sk.setOn(c.b, true) end
    call(menu.frame, "ClearAllPoints")
    if opts.alignRight and opts.alignRight[key] then
      call(menu.frame, "SetPoint", "TOPRIGHT", c.b, "BOTTOMRIGHT", 0, -4)
    elseif opts.beside then
      call(menu.frame, "SetPoint", "TOPRIGHT", frame, "TOPLEFT", -4, 0)
    else
      call(menu.frame, "SetPoint", "TOPLEFT", c.b, "BOTTOMLEFT", 0, -4)
    end
    local W = NS.Window
    local ok = false
    if isTable(W) and isFn(W.popup) then
      local okP, r = pcall(W.popup, menu.frame, function()
        if o.menuKey == key then safe("closing", closed) end
      end)
      ok = okP and r ~= false and r ~= nil
    end
    o.popup = ok
    if not ok then
      -- no popup in this window: a plain child of the bar's parent, a level above the bar (RULES.md's fall back)
      local okL, lv = call(frame, "GetFrameLevel")
      if okL and type(lv) == "number" then call(menu.frame, "SetFrameLevel", lv + 20) end
    end
    paintMenu()
    call(menu.frame, "Show")
    return true
  end

  function press(key)
    if key ~= "more" and chipKind(key) == "toggle" then
      if o.menuKey then api.close() end
      setValue(key, o.filters[key] == nil and true or nil)
      return
    end
    if o.menuKey == key then api.close() return end
    api.open(key)
  end

  -- a filter chosen in the More filters menu: its chip joins the bar (no change of the spec); one with a menu opens it
  function addChip(key)
    if not o.isMore[key] then return end
    api.close()
    if not o.added[key] then o.added[key] = true; rekey(); relayout() end
    if chipKind(key) == "menu" then api.open(key) end
  end

  function clearKey(key)
    if o.menuKey == key then
      o.pending = false; o.token = o.token + 1; o.boxSync = true
      dropBoxFocus()
    end
    local drop = o.isMore[key] and o.added[key]      -- an added chip's x also takes it off the bar
    if drop then
      if o.menuKey == key then api.close() end
      o.added[key] = nil
      rekey()
    end
    if o.filters[key] == nil then
      if drop then relayout() end
      return
    end
    setValue(key, nil)
  end

  ---------------------------------------------------------------- the rest of the api
  function api.spec() return specNow() end

  function api.set(a, b)
    local spec = (a == api) and b or a
    spec = isTable(spec) and spec or {}
    o.pending = false
    o.token = o.token + 1
    o.extra = {}
    for k, v in pairs(spec) do if k ~= "filters" then o.extra[k] = shallow(v) end end
    -- the added chips after set(): those the player added and has not used yet, and every `more` filter the spec sets
    local keep = {}
    for k in pairs(o.added) do if o.filters[k] == nil then keep[k] = true end end
    o.filters = {}
    for k, v in pairs(isTable(spec.filters) and spec.filters or {}) do
      local def = Qy.filter(k)
      if not (def and isOff(def, v)) then o.filters[k] = shallow(v) end
    end
    for k in pairs(o.isMore) do if o.filters[k] ~= nil then keep[k] = true end end
    o.added = keep
    rekey()
    o.boxSync = true
    relayout()
    if o.menuKey then paintMenu() end
  end

  function api.summary()
    local ok, text = pcall(Qy.describe, specNow(), env())
    return ok and text or ""
  end

  function api.clear()
    o.pending = false
    o.token = o.token + 1
    local hadAdded = next(o.added) ~= nil
    if hadAdded then
      if o.menuKey and o.isMore[o.menuKey] then api.close() end
      o.added = {}
      rekey()
    end
    if not anySet() then
      if hadAdded then relayout() end
      return false
    end
    o.filters = {}
    o.boxSync = true
    relayout()
    if o.menuKey then paintMenu() end
    fire()
    return true
  end

  function api.menuKey() return o.menuKey or nil end
  function api.menuRows() return o.menuKey and menuRows(o.menuKey) or nil end
  function api.keys() local out = {} for i, k in ipairs(o.keys) do out[i] = k end return out end
  function api.fired() return o.fired end
  function api.chip(key) return o.chips[key] end          -- { b, fs, x, xfs } (tests)
  function api.menuFrame() return menu and menu.frame or nil end
  function api.closeControl() if menu then return menu.close, menu.closeFs end return nil end
  function api.menuLine(i) return o.pool[i] end           -- { b, fs, hl, row } (tests)
  function api.box(i) return o.boxes[i] and o.boxes[i].eb or nil end
  function api.moreChip() return o.moreC end              -- { b, fs } of the More filters chip, or nil (tests)
  function api.moreKeys() local out = {} for i, k in ipairs(o.more) do out[i] = k end return out end

  if isTable(opts.spec) then api.set(opts.spec) end
  return api
end

-- Field Guide A. The index uses the same scrollable popup and multiple-choice
-- controls as the detailed filter bar. The search and numeric fields stay visible.
function Filters.questIndex(parent)
  local Sk, C = K(), K().C
  local frame = CreateFrame("Frame", nil, parent)
  local rail = { frame = frame, edits = {}, labels = {} }
  local values, data, pending, syncing, token = {}, nil, nil, false, nil
  local function apply(v)
    pending = nil
    local current = NS.Wiki.current()
    if data and current and (current.kind == "quests" or current.kind == "questProgress") then NS.Wiki.pick("index", v) end
  end
  local function flush()
    if pending then apply(pending) end
  end
  local function release()
    for _, entry in pairs(rail.edits) do
      if entry.focus then
        call(entry.eb, "ClearFocus")
        entry.focus = false
      end
    end
    flush()
  end
  local menus = Filters.create(frame, {
    beforeOpen = release,
    keys = { "zone", "side", "labels", "state", "reward", "rep" },
    defs = { reward = { key = "reward", title = "Reward", kind = "set" } },
    single = { zone = true, side = true, reward = true, rep = true },
    values = values, beside = true,
    onChange = function(spec)
      -- An option pressed before the typing timer fires keeps the new text.
      if pending then
        for key in pairs(rail.edits) do spec.filters[key] = pending[key] end
      end
      apply(spec.filters)
    end,
  })
  call(menus.frame, "SetAllPoints", frame)
  rail.menus = menus
  values.side = { { value = "mine", text = "My character" }, { value = "H", text = "Horde and both" }, { value = "A", text = "Alliance and both" },
    { value = "both", text = "Both only" } }
  values.state = Q().values("state")
  for _, row in ipairs(values.state) do
    if row.value == "done" then row.text = "Completed" end
  end
  values.labels = Q().values("labels")
  local rows = {
    { "Search", "find" }, { "Zone", "zone" }, { "Level", "lo", "hi" },
    { "Side", "side" }, { "Kind", "labels" }, { "Status", "state" },
    { "Reward", "reward" }, { "Faction", "rep" }, { "Item", "item" },
    { "Min XP", "xp" }, { "Min silver", "silver" },
  }
  local hints = { find = "Quest, ID or NPC", item = "Reward name", lo = "Min", hi = "Max", xp = "Base XP", silver = "Silver" }
  -- Arrow keys work only while the search has the keyboard. Back retains the
  -- picked row without ever assigning keyboard focus to an edit box.
  local function navigate(_, key)
    if data and rail.edits.find.focus and rail.results and not pending then rail.results:navigate(key) end
  end
  local function box(key)
    local holder = CreateFrame("Frame", nil, frame)
    call(holder, "SetHeight", 23)
    local eb = Sk.editBox(holder, "input", 100, 23)
    if not eb then return end
    call(eb, "SetAllPoints", holder)
    local numeric = key ~= "item" and key ~= "find"
    call(eb, "SetNumeric", numeric)
    call(eb, "SetMaxLetters", numeric and 7 or 60)
    local hint = Sk.text(eb, "small", C.dim)
    call(hint, "SetPoint", "LEFT", eb, "LEFT", 5, 0)
    call(hint, "SetPoint", "RIGHT", eb, "RIGHT", -3, 0)
    call(hint, "SetJustifyH", "LEFT")
    call(hint, "SetText", hints[key])
    local entry = { eb = eb, hint = hint, holder = holder }
    rail.edits[key] = entry
    call(eb, "SetScript", "OnTextChanged", function(me)
      if syncing or not data then return end
      local ok, s = call(me, "GetText")
      if not ok or type(s) ~= "string" then return end
      call(hint, s == "" and "Show" or "Hide")
      if not pending then pending = shallow(data.filters) end
      pending[key] = nil
      if numeric then pending[key] = tonumber(s)
      elseif s:find("%S") then pending[key] = s end
      local mine = {}
      token = mine
      if not (isFn(NS.after) and NS.after(Filters.TYPE_WAIT, function()
        if token == mine then flush() end
      end)) then flush() end
    end)
    if key == "find" then
      call(eb, "SetScript", "OnArrowPressed", navigate)
      call(eb, "SetScript", "OnKeyDown", function(me, k)
        if k ~= "UP" and k ~= "DOWN" then navigate(me, k) end
      end)
      call(eb, "SetScript", "OnTabPressed", function(me) navigate(me, "DOWN") end)
    end
    call(eb, "SetScript", "OnEnterPressed", function(me)
      local p = rail.results and rail.results:selected()
      local row = p and p.row
      local open = key == "find" and row and not pending
      flush()
      call(me, "ClearFocus")
      if open then rail.results.opts.onRow(row) end
    end)
    call(eb, "SetScript", "OnEscapePressed", function(me) call(me, "ClearFocus") end)
    call(eb, "SetScript", "OnEditFocusGained", function() entry.focus = true end)
    call(eb, "SetScript", "OnEditFocusLost", function()
      entry.focus = false
      if rail.results and rail.results.keyTip then rail.results:rowLeave() end
      flush()
    end)
  end
  for _, row in ipairs(rows) do
    local name, key = row[1], row[2]
    rail.labels[key] = Sk.text(frame, "pgBody", C.hubText)
    call(rail.labels[key], "SetText", name)
    if hints[key] then box(key) end
    if row[3] then box(row[3]) end
  end
  function rail.clear()
    pending = nil
    release()
    menus.close()
    apply({})
  end
  local clear = Sk.chip(frame, "Clear filters", rail.clear)
  local chain = Sk.chip(frame, "In a chain", function()
    release()
    local v = shallow(data.filters)
    v.chain = not v.chain or nil
    apply(v)
  end)
  local topZones = Sk.chip(frame, "Zones 40+", function()
    release()
    local v = shallow(data.filters)
    v.topZones = not v.topZones or nil
    apply(v)
  end)
  rail.chain, rail.reset, rail.topZones = chain, clear, topZones
  function rail.leave()
    if pending and data then data.bookmark.draft = pending end
    token, pending = nil, nil
    rail.hide()
  end
  function rail.hide()
    if not data then return end
    data, pending, rail.results = nil, nil, nil
    menus.close()
    release()
    call(frame, "Hide")
  end

  local function field(key, w, x, y)
    local entry = rail.edits[key]
    if not entry then return end
    call(entry.holder, "SetWidth", w)
    call(entry.holder, "ClearAllPoints")
    call(entry.holder, "SetPoint", "TOPLEFT", frame, "TOPLEFT", x, -y)
    if entry.focus then return end
    local s = tostring(data.filters[key] or "")
    call(entry.eb, "SetText", s)
    call(entry.hint, s == "" and "Show" or "Hide")
  end
  function rail.layout(model, x, y, w, h)
    if data and data.bookmark ~= model.bookmark then rail.hide() end
    data = model
    syncing = true
    local v = data.filters
    values.rep, values.reward = data.factions, data.rewards
    if not values.zone then
      values.zone = Q().values("zone", NS.WikiQuest.env())
      table.sort(values.zone, function(a, b) return a.text < b.text end)
      for _, row in ipairs(values.zone) do row.group = nil end
    end
    menus.set({ filters = v })
    call(frame, "ClearAllPoints")
    call(frame, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x, -y)
    call(frame, "SetSize", w, h)
    call(frame, "Show")
    local stacked = h >= 570
    local step = min(stacked and 55 or 35, floor((h - (data.byZone and 62 or 34)) / #rows))
    local left = stacked and 0 or 75
    local width = w - left
    for i, row in ipairs(rows) do
      local key = row[2]
      local top = (i - 1) * step
      local label = rail.labels[key]
      call(label, "ClearAllPoints")
      call(label, "SetPoint", "TOPLEFT", frame, "TOPLEFT", 0, -top - (stacked and 0 or 4))
      top = top + (stacked and 18 or 0)
      local chip = menus.chip(key)
      if chip then
        local selection = asList(v[key])
        local text = "Any"
        for _, option in ipairs(values[key] or {}) do
          if option.value == selection[1] then text = option.text break end
        end
        if #selection > 1 then text = text .. " +" .. (#selection - 1) end
        Sk.setLabel(chip.b, text)
        Sk.setOn(chip.b, #selection > 0 and selection[1] ~= "all")
        call(chip.fs, "SetWidth", width - 18)
        call(chip.fs, "SetJustifyH", "LEFT")
        call(chip.fs, "SetWordWrap", false)
        Sk.place(chip.b, "TOPLEFT", frame, "TOPLEFT", left, -top)
        call(chip.b, "Show")
        call(chip.fs, "Show")
      elseif row[3] then
        local half = floor((width - 4) / 2)
        field(key, half, left, top)
        field(row[3], half, left + half + 4, top)
      else
        field(key, width, left, top)
      end
    end
    call(topZones, data.byZone and "Show" or "Hide")
    if data.byZone then
      Sk.setOn(topZones, v.topZones == true)
      Sk.place(topZones, "TOPLEFT", frame, "TOPLEFT", 0, -#rows * step - 28)
    end
    Sk.setOn(chain, v.chain == true)
    Sk.setLabel(chain, v.chain and "Chains only" or "In a chain")
    Sk.place(chain, "TOPLEFT", frame, "TOPLEFT", 0, -#rows * step)
    Sk.place(clear, "TOPRIGHT", frame, "TOPRIGHT", 0, -#rows * step)
    syncing = false
  end
  return rail
end

-- Gear Finder (J). The search belongs to the list, including its keyboard
-- behavior. Keep these controls alive while an acquisition scan is in flight.
local slotArt = { Head=136516, Neck=136519, Shoulders=136526, Chest=136512, Wrists=136530, Hands=136515,
  Waist=136529, Legs=136517, Feet=136513, Finger=136514, Trinket=136528, Shirt=136525, Tabard=136527,
  ["Main hand"]=136518, ["Off hand"]=136524, Ranged=136520, ["One-hand"]="Interface\\Icons\\INV_Sword_04",
  ["Two-hand"]="Interface\\Icons\\INV_Axe_09", [""]="Interface\\Icons\\INV_Misc_Bag_10" }
local slotNames = { [""]="All", Finger="Rings", Trinket="Trinkets", ["One-hand"]="1H", ["Two-hand"]="2H" }
local armorOrder = { Cloth=1, Leather=2, Mail=3, Plate=4, Cosmetic=5 }

local function options(t, counts)
  local result = {}
  for key, value in pairs(t) do
    if key ~= "" then
      result[#result + 1] = { value = key, text = counts and (key .. "  " .. value) or value }
    end
  end
  table.sort(result, function(a,b)
    local x, y = armorOrder[a.value] or 6, armorOrder[b.value] or 6
    if x ~= y then return x < y end
    return a.text < b.text
  end)
  return result
end

function Filters.gearFinder(parent, C, backTexture)
  local Sk, G = K(), NS.GearSources
  local frame = CreateFrame("Frame", nil, parent)
  local rail = { slots = {}, types = {} }
  local data, results, menus, awaitingZone
  local values = { zone = {}, type = {}, quality = {},
    source = { { value="quick", text="Wearable quest rewards" }, { value="Quest", text="Quest rewards" },
      { value="Vendor", text="Vendors" }, { value="Drop", text="Drops" } },
    sort = { { value="required", text="Required level" }, { value="name", text="Item name" } } }
  for q = 0, 7 do values.quality[#values.quality + 1] = { value=q, text=NS.WikiItem.QUALITY[q] } end
  local function release()
    if results and results.typing then call(results.find, "ClearFocus") end
  end
  local function apply(p)
    if not data or not NS.Wiki.current() or NS.Wiki.current().kind ~= "gear" or NS.Wiki.model().gear ~= data then return end
    local b = results.opts.bookmark
    b.index, b.id, b.offset, b.visible = nil, nil, 0, false
    results:ScrollTo(0)
    NS.Wiki.pick("gear", p)
  end
  function rail.query(text)
    local p = shallow(data.picks)
    p.query = text
    apply(p)
  end
  function rail.sort(key, desc)
    local p = shallow(data.picks)
    p.sort, p.asc = key ~= "itemLevel" and key or nil, not desc
    apply(p)
  end
  local function toggle(key)
    return function()
      release()
      local p = shallow(data.picks)
      p[key] = not p[key] or nil
      apply(p)
    end
  end
  local titles = { zone="All zones & dungeons", source="All sources", type="All types", quality="Any quality",
    bounds="Required level", sort="Item level" }
  local keys = { "zone", "source", "type", "quality", "bounds", "sort" }
  local defs, single = {}, {}
  for _, key in ipairs(keys) do
    defs[key] = { key=key, title=titles[key], kind=key == "bounds" and "range" or "set" }
    single[key] = true
  end
  menus = Filters.create(frame, { keys=keys, defs=defs, single=single, values=values, anyText=titles,
    env=function() return data and data.env end,
    beforeOpen=function() release() awaitingZone = false end,
    alignRight={ sort=true, bounds=true }, onChange=function(spec)
      if not data then return end
      local v = spec.filters
      if v.source == "quick" or awaitingZone then
        awaitingZone = false
        local p = G.quick(v, data.env)
        if p then apply(p)
        else
          menus.set({ filters=data.picks })
          menus.open("zone")
          awaitingZone = true
        end
        return
      end
      local p = shallow(data.picks)
      if p.source ~= v.source then p.questLevel = nil end
      if p.sort ~= v.sort then p.asc = v.sort == "name" end
      p.zone, p.source, p.sort, p.type, p.quality = v.zone, v.source, v.sort, v.type, v.quality
      p.low, p.high = rangeOf(v.bounds)
      apply(p)
    end })
  rail.menus = menus
  call(menus.frame, "SetAllPoints", frame)
  for _, key in ipairs(keys) do
    local ch = menus.chip(key)
    local s = Sk.state[ch.b]
    function s.paint()
      Sk.fill(s.bg, s.hover and C.pgShade or C.pgPic)
      Sk.edgeColour(s.edge, s.on and C.pgGold or C.pgLine)
      Sk.ink(s.fs, s.on and C.pgGold or C.pgText)
    end
    for i=1,4 do
      local line = Sk.rect(ch.b, C.pgDim, "ARTWORK")
      call(line, "SetSize", 9 - 2*i, 1)
      call(line, "SetPoint", "RIGHT", ch.b, "RIGHT", -6 - i, 2 - i)
    end
  end

  local function place(obj, left, top, width, height)
    call(obj, "ClearAllPoints")
    call(obj, "SetPoint", "TOPLEFT", frame, "TOPLEFT", left, -top)
    if width then call(obj, "SetSize", width, height) end
  end
  local function menu(key, x, y, width, label)
    local ch = menus.chip(key)
    Sk.setLabel(ch.b, label or titles[key])
    Sk.setOn(ch.b, label ~= nil and key ~= "sort")
    call(ch.fs, "SetWidth", width - 18)
    call(ch.fs, "SetJustifyH", "LEFT")
    call(ch.fs, "SetWordWrap", false)
    Sk.place(ch.b, "TOPLEFT", menus.frame, "TOPLEFT", x, -y)
    call(ch.b, "Show")
    call(ch.fs, "Show")
  end
  local info = Sk.text(frame, "small", C.pgDim)
  local total = Sk.text(frame, "pgBody", C.pgGold)
  rail.total = total
  local title = Sk.text(frame, "pgBody", C.pgGold)
  call(title, "SetText", "Gear Finder")
  local shade = Sk.rect(frame, C.pgPic, "BACKGROUND")
  local function button(fn)
    local b, fs = Sk.link(frame, "small", C.pgText, fn)
    call(b, "ClearAllPoints")
    call(fs, "SetJustifyH", "CENTER")
    call(fs, "SetWordWrap", false)
    local fill = Sk.rect(b, C.pgShade, "BACKGROUND")
    call(fill, "SetAllPoints", b)
    local highlight = Sk.rect(b, C.pgGold, "HIGHLIGHT")
    call(highlight, "SetAllPoints", b)
    call(highlight, "SetAlpha", 0.18)
    local line = Sk.rect(b, C.pgGold, "ARTWORK")
    call(line, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    call(line, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    call(line, "SetHeight", 2)
    local function label(text, on, width)
      call(fs, "SetText", text)
      call(fs, "SetWidth", width or 0)
      Sk.ink(fs, on and C.pgGold or C.pgText)
      call(line, on and "Show" or "Hide")
      call(fill, on and "Show" or "Hide")
      call(b, "Show")
      return math.ceil(Sk.textWidth(fs, "small")) + 16
    end
    return b, fs, label
  end
  local function control(key, fn)
    local b, fs, label = button(fn)
    rail[key] = b
    call(fs, "SetPoint", "CENTER", b, "CENTER")
    return function(left, top, width, text, on)
      label(text, on, width)
      place(b, left, top, width, 24)
    end
  end
  local wear = control("wear", toggle("wearable"))
  local minimum = control("minimum", toggle("questLevel"))
  local function setAdvanced(on)
    data.book.advanced = on
    NS.Wiki.refresh()
  end
  local advanced = control("advanced", function()
    release()
    setAdvanced(not data.book.advanced)
  end)
  local reset = control("reset", function()
    release()
    data.book.advanced = false
    apply({})
  end)
  local direction = control("direction", toggle("asc"))
  local function canCount(job)
    return job.ready and not job.invalid and not job.missing.Items
  end
  local hoveredSlot
  local order, labels = { "" }, {}
  for _, name in ipairs(G.slots) do order[#order + 1] = name end
  for _, name in ipairs(order) do
    local b, fs, label = button(function()
      release()
      local p = shallow(data.picks)
      p.slot, p.type = name ~= "" and name ~= p.slot and name or nil, nil
      apply(p)
    end)
    rail.slots[name], labels[name] = b, label
    call(fs, "SetPoint", "BOTTOM", b, "BOTTOM", 0, 4)
    local file = slotArt[name]
    if name == "Back" then
      file = backTexture or "Interface\\Icons\\INV_Misc_Cape_11"
    end
    local _, icon = call(b, "CreateTexture", nil, "ARTWORK")
    call(icon, "SetTexture", file)
    call(icon, "SetPoint", "TOP", b, "TOP", 0, -3)
    call(icon, "SetSize", 24, 24)
    local function showSlot()
      if not data then return end
      hoveredSlot = showSlot
      local text = name == "Ranged" and "Ranged weapons, wands, thrown items and relics"
        or name == "Off hand" and "Off-hand weapons, shields and held items" or name == "" and "All slots" or name
      local job = data.job
      local detail = job.ready and results.opts.empty or "Loading..."
      if canCount(job) then
        local n = job.slotCounts[name] or 0
        detail = NS.Wiki.num(n) .. (n == 1 and " item" or " items")
      end
      Sk.tipShow(b, { text, detail })
    end
    call(b, "SetScript", "OnEnter", showSlot)
    local function leave()
      if hoveredSlot == showSlot then hoveredSlot = nil Sk.tipHide() end
    end
    call(b, "SetScript", "OnLeave", leave)
    call(b, "SetScript", "OnHide", leave)
  end

  local typeLabels = {}
  local function typeButton(name, text, on)
    if not rail.types[name] then
      local b, fs, label = button(function()
        release()
        local p = shallow(data.picks)
        if name == "more" then setAdvanced(true) return end
        p.type = name ~= "" and name ~= p.type and name or nil
        apply(p)
      end)
      rail.types[name], typeLabels[name] = b, label
      call(fs, "SetPoint", "CENTER", b, "CENTER")
    end
    return typeLabels[name](text, on)
  end
  function rail.hide()
    if not data then return end
    menus.close()
    if hoveredSlot then hoveredSlot = nil Sk.tipHide() end
    data, results = nil, nil
    call(frame, "Hide")
  end
  function rail.layout(model, list, x, y, w)
    data, results = model, list
    local p, job = data.picks, data.job
    local v = shallow(p)
    if v.sort == "itemLevel" then v.sort = nil end
    if v.low or v.high then v.bounds = { min=v.low, max=v.high } end
    local counted = canCount(job)
    if counted then
      values.zone, values.type = options(job.zones), options(job.typeCounts, true)
    else
      values.type = {}
      if job.missing.Items then values.zone = {} end
    end
    menus.set({ filters=v })
    call(frame, "ClearAllPoints")
    call(frame, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x, -y)
    call(frame, "Show")
    place(title, 0, 7)
    local start = math.ceil(Sk.textWidth(title, "pgBody")) + 14
    place(list.find, start, 0, w - start - 162, 27)
    if not list.typing then call(list.find, "SetText", p.query or "") end
    call(list.hint, "SetText", "Search gear, IDs, quests, creatures or zones")
    call(list.hint, (not p.query or p.query == "") and "Show" or "Hide")
    advanced(w - 155, 0, 92, "Advanced", data.book.advanced or p.quality or v.bounds)
    reset(w - 57, 0, 57, "Reset")
    local source = ({ Quest="Quest rewards", Drop="Drops", Vendor="Vendors" })[p.source]
    local zone = p.zone and (job.zones[p.zone] or "Current zone")
    local width = min(238, floor(w * 0.29))
    menu("zone", 0, 33, width, zone)
    menu("source", width + 5, 33, 151, source)
    wear(width + 160, 33, 131, (p.wearable and "[x]" or "[ ]") .. " Can equip now")
    if p.source == "Quest" then
      minimum(width + 295, 33, 160, (p.questLevel and "[x]" or "[ ]") .. " Quest min at my level")
    else call(rail.minimum, "Hide") end
    local top = 62
    if data.book.advanced then
      menu("type", 0, top, width, p.type)
      menu("quality", width + 5, top, 148, NS.WikiItem.QUALITY[p.quality])
      menu("bounds", width + 158, top, 172, v.bounds and
        ("Req. " .. tostring(v.low or 0) .. " to " .. tostring(v.high or "any")))
      top = top + 30
    else
      for _, key in ipairs({ "type", "quality", "bounds" }) do call(menus.chip(key).b, "Hide") end
    end
    local per = w >= 1190 and 20 or 10
    local stripH = 48 * (#order / per)
    place(shade, 0, top, w, stripH)
    for i, name in ipairs(order) do
      local j = (i - 1) % per
      local left = floor(w * j / per)
      local cell = floor(w * (j + 1) / per) - left
      labels[name](slotNames[name] or name, (p.slot or "") == name, cell - 2)
      place(rail.slots[name], left, top + floor((i - 1) / per) * 48, cell, 47)
    end
    top = top + stripH + 6
    local left = 0
    for _, b in pairs(rail.types) do call(b, "Hide") end
    local function put(name, text, selected)
      local size = typeButton(name, text, selected)
      if left + size > w then top, left = top + 27, 0 end
      place(rail.types[name], left, top, size, 24)
      left = left + size + 3
    end
    if counted then
      put("", "All  " .. job.typeCounts[""], not p.type)
      for _, row in ipairs(values.type) do
        if p.slot or armorOrder[row.value] or p.type == row.value then put(row.value, row.text, row.value == p.type) end
      end
      if p.type and not job.typeCounts[p.type] then put(p.type, p.type .. "  0", true) end
      if not p.slot then put("more", "More...") end
    end
    if left + 285 > w then top = top + 27 end
    place(total, w - 285, top + 5, 102, 17)
    call(total, "SetJustifyH", "RIGHT")
    call(total, "SetText", counted and (NS.Wiki.num(#job.rows) .. (#job.rows == 1 and " item" or " items")) or "")
    -- The scan can finish without another mouse event.
    if hoveredSlot then hoveredSlot() end
    menu("sort", w - 171, top, 126, p.sort == "name" and "Item name" or p.sort == "required" and "Req. level" or nil)
    direction(w - 41, top, 41, p.asc and "Asc" or "Desc")
    local m = job.missing
    local partial = m.Quest or m.Drop or m.Vendor or m.shared
    local note = partial and not m.Items and "Some sources are unavailable."
    if p.questLevel then note = (note and note .. " " or "") .. "Other quest requirements may apply." end
    if note then
      top = top + 26
      place(info, 0, top)
      call(info, "SetText", note)
      call(info, "Show")
    else call(info, "Hide") end
    rail.height = top + (note and 21 or 31)
    call(frame, "SetSize", w, rail.height)
  end
  return rail
end

return Filters
