-- Kobold's Candle: the settings panel (wave C, SETTINGS; notes/settings.md; review U19: no setting was reachable
-- from the window). Built 2026-11-21, off-game tests only: NOTHING here is seen in game.
--
-- One panel, opened from the window: NS.Settings.open() / close() / toggle() (contract of notes/wave-c-d-plan.md
-- 3.1: the shell's settings button calls open when it exists) and /candle settings. It holds no setting of its own and
-- writes no saved key: every row reads its value from the file that owns the setting, each time the panel paints, and
-- every control writes through that file's own setter or command function. A row whose owner (or the owner's reader
-- or setter) is absent is not shown; Set.statusLines() names it and the call it waits for (read by the tests).
--
-- Where it sits (RULES.md, "Popups"; PLAN.md 7, 2026-11-21: a popup that was a child of the window with a strata of
-- its own did not get the mouse): through NS.Window.popup(frame, onClose) when the shell offers it (the frame becomes
-- a child of the window's full-screen catcher; a click outside or Escape closes it). Without it, a plain child of
-- Candle's window (no strata of its own, a frame level above the window's contents) with a Close control; its name is
-- in UISpecialFrames, so Escape closes it (and, as the game does with every frame in that list, the window with it).
-- Taller than the window: it scrolls (the mouse wheel; a bar at its right edge shows where).
--
-- Each section is a header and rows; a row is its own box (a background, an edge and a highlight in the HIGHLIGHT
-- layer, a frame level above the panel's), a label, a control and one quiet line of explanation. Controls are the
-- kit's (Skin.lua): a switch is a small box with a tick drawn by rects (no art), a choice is a row of chips with one
-- "on", an action is a kit button. A switch's whole row is its click target; every click goes through NS.caught.
--
--   NS.Settings.open() / close() / toggle() / shown()
--   NS.Settings.model() -> { { key, title, sub, rows = { row ... } } ... }   every section and row, shown or not
--     row = { key, label, kind = "switch" | "choice" | "multi" | "info" | "buttons", shown = bool, need = what is absent,
--             read = "the owner call that gives the value", set = "the owner call a change goes through",
--             value, text (the value in words), line (the explanation), grey (why it cannot be changed now, or nil),
--             values = { { v, text } } (choice), actions = { { text, run } } (buttons) }
--   NS.Settings.change(rowKey, value) -> ok, why    what a control does (the tests and the status use it too)
--   NS.Settings.paint([sectionKey])   NS.Settings.scroll(y | "foot" | "top")   NS.Settings.view (what was drawn)
--   NS.Settings.statusLines()         every row and the call behind it (the tests; /candle settings status went 2026-12-13)
--
-- Owners and their calls (every one looked up when it is used, behind type() and pcall):
--   Keys.lua      Keys.settings(), Keys.set(which, on), Keys.view.confirmed, Keys.wayBack(which), Keys.inCombat(),
--                 Keys.cannot()
--   Tips.lua      Tips.on(), Tips.set(on)
--   WorldMap.lua  WM.layer(key, host), WM.on(), WM.set(key, v), WM.LAYERS, WM.soon(), WM.setSoon(n) (else
--                 WM.cycleSoon() until the value), WM.SOON_STEPS
--   People.lua    People.on() / setOn(v), People.layer(key) / setLayer(key, on), People.LAYERS, People.names() and
--                 People.setNames(v) when it exists, else the owner's command (/candle people names <v>, one chat line)
--   MiniMarks.lua MiniMarks.on() / set(on); the mark size through MiniMarks.size() / setSize(px) when they exist, else
--                 the owner's command (/candle mini size <px>, one chat line) and its saved value read as it reads it
--   Panel.lua     Panel.rowSize() and Panel.setRowSize(v) (builder LIST's; absent: no row)
--   Alerts.lua    Alerts.on() and Alerts.set(on) (Alerts.set does not exist today: no row until it does)
--   Skin.lua      Skin.marksMode(), Skin.setMarksMode(k), then Window.paint() when the window is shown (as
--                 /candle marks does, without its chat line)
--   DB.lua        DB.meta (the data's build stamp, read only)
--   Core.lua      /candle reset through NS.slash("reset"), after the panel asked
--   HubCardsData.lua  (M1-237) what the quest column beside the map shows: show(key) / setShow(key, on), level() /
--                 setLevel(k) (Everything, Quiet, Bare), rewards() / setRewards(v), SHOW_GROUPS, LEVELS, REWARDS,
--                 SHOW_ALWAYS, onShow(fn). A row of kind "multi" is a row of chips lit or dark each on its own
--                 (value = { [key] = bool }, change(rowKey, chipKey) flips one, change(rowKey, { chipKey, on }) sets
--                 it); a row with `within` is drawn inside the row it names (the choice "Shown on")

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Set = type(NS.Settings) == "table" and NS.Settings or {}
NS.Settings = Set

local type, pairs, ipairs, pcall, tostring, tonumber, select, rawget = type, pairs, ipairs, pcall, tostring, tonumber,
  select, rawget
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function say(text) if isFn(NS.print) then NS.print(text) end end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end
-- f(...) in pcall: -> ok, first answer
local function try(f, ...)
  if not isFn(f) then return false end
  return pcall(f, ...)
end
local function owner(name) local t = NS[name] return isTable(t) and t or nil end
local function onOff(v) return v and "on" or "off" end
local function cap(s) s = tostring(s or "") return (s:gsub("^%l", string.upper)) end

Set.W = 560              -- the panel's width, at most (the window less 40 when narrower)
Set.PAD = 14             -- inside the panel's edge
Set.HEAD_H = 44          -- the title bar
Set.ROW_H = 44           -- a row: label and control, then the quiet line
Set.ROW_GAP = 4
Set.SEC_H = 30           -- a section's header
Set.SUB_H = 16           -- its quiet line, when it has one
Set.CHIP_LINE = 23       -- (M1-237) a row of several chips: each further line of chips
Set.CHIP_GAP = 4         -- between two of its chips
Set.CHIP_PAD = 7         -- a small chip's padding left and right (Skin.chip's small form)
Set.BAR_W = 8            -- the scroll bar
Set.WHEEL = 60           -- units a wheel step scrolls
Set.NAME = "KoboldsCandleSettings"
Set.RESET_ASK = "Clear settings and window layout? Characters, goals and collected readings are kept."
Set.COMBAT = "In combat: the keys can be changed when the fight is over."

---------------------------------------------------------------------------------------------------------------
-- The model: what each row reads and what a change calls. Logic only (no frame); every owner call in pcall.
---------------------------------------------------------------------------------------------------------------

local why = {}            -- row key -> the owner's refusal of the last change (shown on the row until a change works)
local asking = false      -- key of the one row asking for confirmation, or false
local askedAt = nil       -- GetTime() when it asked: clicks on that row are ignored for Set.ASK_GUARD (review F2)
local hush = false        -- true while "soon" is stepped: the owners' signals do not repaint (review F10)
local defs = {}           -- row key -> its definition (built by model())

Set.ASK_GUARD = 0.4       -- seconds after a question during which the row takes no click

local function clock()
  local f = rawget(_G, "GetTime")
  if not isFn(f) then return nil end
  local ok, t = pcall(f)
  return (ok and type(t) == "number") and t or nil
end

-- one row's definition: d.get() -> value; d.apply(v) -> ok, why; d.present() -> bool, need
local function def(d) defs[d.key] = d return d end

local function keysRow(which, label)
  return def({
    key = "keys." .. which, label = label, kind = "switch",
    read = "Keys.settings()", set = "Keys.set(\"" .. which .. "\", on)",
    present = function()
      local K = owner("Keys")
      if not (K and isFn(K.settings) and isFn(K.set)) then return false, "Keys.settings / Keys.set" end
      return true
    end,
    get = function()
      local K = owner("Keys")
      -- (M1-245, review) on by default but left to the game (no spare key for the game's window): shown off, so the
      -- switch says what the key does; switching it on gives the key to Candle anyway (Keys.set: a saved true)
      if isFn(K.left) then
        local okL, lw = try(K.left, which)
        if okL and lw then return false end
      end
      local q, m = K.settings()
      if which == "quest" then return q == true end
      return m == true
    end,
    grey = function()
      local K = owner("Keys")
      if isFn(K.cannot) then
        local ok, c = try(K.cannot)
        if ok and type(c) == "string" then return "Not on this client: " .. c .. "." end
      end
      if isFn(K.inCombat) then
        local ok, c = try(K.inCombat)
        if ok and c == true then return Set.COMBAT end
      end
      return nil
    end,
    line = function(v)
      local K = owner("Keys")
      local game = isTable(K.GAME) and K.GAME[which] or (which == "map" and "the game's map" or "the game's quest log")
      local parts = {}
      local okL, lw = false, nil
      if isFn(K.left) then okL, lw = try(K.left, which) end
      if okL and type(lw) == "string" then
        -- (M1-245, review) "M stays the game's map: no key + modifier was free to give it one."
        return cap(lw) .. ". Switch on to give the key to Candle anyway (" .. game .. " then has no key of its own)."
      elseif v then
        local conf = isTable(K.view) and isTable(K.view.confirmed) and K.view.confirmed[which] == true
        parts[#parts + 1] = conf and "Confirmed: a press reached Candle." or "Not confirmed yet: press the key once."
      else
        parts[#parts + 1] = "Off: the key is the game's."
      end
      if isFn(K.wayBack) then
        local ok, key, whyNot = try(K.wayBack, which)
        if ok and type(key) == "string" and key ~= "" then
          parts[#parts + 1] = cap(game) .. " opens with: " .. key .. "."
        elseif ok and v and whyNot then
          parts[#parts + 1] = cap(game) .. ": no key (" .. tostring(whyNot) .. ")."
        end
      end
      return table.concat(parts, " ")
    end,
    apply = function(v)
      local K = owner("Keys")
      if isFn(K.inCombat) then
        local ok, c = try(K.inCombat)
        if ok and c == true then return false, Set.COMBAT end
      end
      local ok, done, whyNot = try(K.set, which, v == true)
      if not ok then return false, "Keys.set failed: " .. tostring(done) end
      if done == false then return false, tostring(whyNot or "refused") end
      return true
    end,
  })
end

local function switchRow(key, label, ownerName, getName, setName, line, extra)
  local d = {
    key = key, label = label, kind = "switch",
    read = ownerName .. "." .. getName .. "()", set = ownerName .. "." .. setName .. "(on)",
    present = function()
      local o = owner(ownerName)
      if not (o and isFn(o[getName]) and isFn(o[setName])) then return false, ownerName .. "." .. getName .. " / " .. setName end
      return true
    end,
    get = function() return owner(ownerName)[getName]() == true end,
    line = line,
    apply = function(v)
      local ok, err = try(owner(ownerName)[setName], v == true)
      if not ok then return false, ownerName .. "." .. setName .. " failed: " .. tostring(err) end
      return true
    end,
  }
  if isTable(extra) then for k, x in pairs(extra) do d[k] = x end end
  return def(d)
end

-- the layers of the marks (WorldMap.lua's saved switches; host "window" = Candle's own map's defaults)
local LAYER_LINE = {
  take = "The givers of quests you can take now (!).",
  log = "Where the quests in your log are handed in (?).",
  spots = "Where the objectives of tracked quests are.",
  notyet = "Quests you cannot take yet, as padlocks.",
  done = "Quests this character has done.",
  unsure = "Quests whose requirements are not known.",
  low = "Show quests with grey levels. Quests in your log keep their usual marks.",
}
local function layerRow(host, l)
  return def({
    key = (host == "window" and "cmap." or "gmap.") .. l.key, label = l.label, kind = "switch",
    read = "WorldMap.layer(\"" .. l.key .. "\", \"" .. host .. "\")", set = "WorldMap.set(\"" .. l.key .. "\", on)",
    present = function()
      local WM = owner("WorldMap")
      if not (WM and isFn(WM.layer) and isFn(WM.set)) then return false, "WorldMap.layer / WorldMap.set" end
      return true
    end,
    get = function() return owner("WorldMap").layer(l.key, host) == true end,
    grey = host == "game" and function()
      local WM = owner("WorldMap")
      if isFn(WM.on) then
        local ok, on = try(WM.on)
        if ok and on == false then return "Candle's marks are off on the game's map (above)." end
      end
      return nil
    end or nil,
    line = function() return LAYER_LINE[l.key] or "" end,
    apply = function(v)
      local ok, done = try(owner("WorldMap").set, l.key, v == true)
      if not ok then return false, "WorldMap.set failed: " .. tostring(done) end
      if done == false then return false, "WorldMap.set refused the layer " .. l.key end
      return true
    end,
  })
end

local PEOPLE_LINE = {
  group = "A class-coloured dot for each member of your party or raid.",
  graves = "Shown only while you are dead.",
  flight = "The ones you know bright, the rest dimmer.",
  places = "Towns, and the entrances of dungeons and raids.",
}
local function peopleRow(l)
  return def({
    key = "people." .. l.key, label = l.label, kind = "switch",
    read = "People.layer(\"" .. l.key .. "\")", set = "People.setLayer(\"" .. l.key .. "\", on)",
    present = function()
      local P = owner("People")
      if not (P and isFn(P.layer) and isFn(P.setLayer)) then return false, "People.layer / People.setLayer" end
      return true
    end,
    get = function() return owner("People").layer(l.key) == true end,
    grey = function()
      local P = owner("People")
      if isFn(P.on) then
        local ok, on = try(P.on)
        if ok and on == false then return "People and places are off (above)." end
      end
      return nil
    end,
    line = function() return PEOPLE_LINE[l.key] or "" end,
    apply = function(v)
      local ok, done = try(owner("People").setLayer, l.key, v == true)
      if not ok then return false, "People.setLayer failed: " .. tostring(done) end
      if done == false then return false, "People.setLayer refused " .. l.key end
      return true
    end,
  })
end

-- the minimap marks' size: MiniMarks has no reader of its own today; its saved value is read as it reads it
local MINI_SIZES = { 10, 12, 14, 16, 20 }
local function miniSize()
  local MM = owner("MiniMarks")
  if isFn(MM.size) then
    local ok, v = try(MM.size)
    if ok and tonumber(v) then return tonumber(v) end
  end
  local s = isFn(NS.settings) and select(2, try(NS.settings))
  local m = isTable(s) and s.miniMarks
  local v = isTable(m) and tonumber(m.size)
  if v and v >= 6 and v <= 40 then return v end
  return tonumber(MM.MARK_PX) or 14
end

local ROW_SIZES = { { "compact", "Compact" }, { "normal", "Normal" }, { "roomy", "Roomy" } }

local function stamp()
  local DB = owner("DB")
  local m = DB and DB.meta
  if not isTable(m) then return nil end
  return m
end

local function combatLogActions(state)
  if state == "on" or state == "restore" then
    return { { text = state == "on" and "Stop" or "Restore", run = function()
      return NS.Game.setCombatLog(false)
    end } }
  end
  if state ~= "off" then return {} end
  if asking == "data.combatLog" then
    return { { text = "Cancel", run = function() asking = false return true end },
      { text = "Start", run = function()
        asking = false
        return NS.Game.setCombatLog(true)
      end } }
  end
  return { { text = "Record...", run = function()
    asking = "data.combatLog" askedAt = clock() return true
  end } }
end

-- (M1-237) "Your quests": what the column beside the map shows. The owner is HubCardsData.lua (the saved answers and
-- the list of elements, its SHOW_GROUPS); the panel only reads and asks. "How quiet" is the quick start (one chip lit,
-- or none for the player's own mix); a group of several elements is one row of chips, each lit or dark on its own
-- (kind "multi"); a group of one is a switch; "Shown on" is a choice drawn inside the row "What a quest gives".
local function cardsData()
  local D = owner("HubCardsData")
  if D and isFn(D.show) and isFn(D.setShow) and isFn(D.level) and isFn(D.setLevel) and isFn(D.rewards)
      and isFn(D.setRewards) and isTable(D.SHOW_GROUPS) and isTable(D.LEVELS) and isTable(D.REWARDS) then
    return D
  end
  return nil
end
-- shown only where the column is: the window's new layout (NS.Hub.on). The old layout has no quest column, and a
-- section of switches that act on nothing would be noise of its own.
local function cardsPresent()
  if not cardsData() then return false, "HubCardsData.show / setShow / level / setLevel" end
  local Hub = owner("Hub")
  if not (Hub and isFn(Hub.on)) then return false, "Hub.on" end
  local ok, on = try(Hub.on)
  if not (ok and on == true) then return false, "the quest column (the window's new layout is off)" end
  return true
end
local function cardRows()
  local rows = {}
  local D = cardsData()
  local levels = {}
  for _, l in ipairs(D and D.LEVELS or {}) do levels[#levels + 1] = { l.key, l.label } end
  rows[#rows + 1] = def({
    key = "cards.level", label = "How quiet", kind = "choice", values = levels, tall = true,
    read = "HubCardsData.level()", set = "HubCardsData.setLevel(k)",
    present = cardsPresent,
    get = function() return cardsData().level() or "mix" end,
    words = function(v)
      for _, c in ipairs(levels) do if c[1] == v then return c[2] end end
      return "your own mix"
    end,
    line = function(v)
      if v == "mix" then return "Your own mix of the switches below." end
      return "A quick start. Every switch below can still be changed on its own."
    end,
    apply = function(v)
      local ok, done, whyNot = try(cardsData().setLevel, v)
      if not ok then return false, "HubCardsData.setLevel failed: " .. tostring(done) end
      if done ~= true then return false, tostring(whyNot or "refused") end
      return true
    end,
  })
  for _, g in ipairs(D and D.SHOW_GROUPS or {}) do
    local els = isTable(g.el) and g.el or {}
    if #els == 1 then
      local el = els[1][1]
      rows[#rows + 1] = def({
        key = "cards." .. tostring(g.key), label = g.label, kind = "switch", tall = true,
        read = "HubCardsData.show(\"" .. el .. "\")", set = "HubCardsData.setShow(\"" .. el .. "\", on)",
        present = cardsPresent,
        get = function() return cardsData().show(el) == true end,
        line = function() return g.line end,
        apply = function(v)
          local ok, done, whyNot = try(cardsData().setShow, el, v == true)
          if not ok then return false, "HubCardsData.setShow failed: " .. tostring(done) end
          if done ~= true then return false, tostring(whyNot or "refused") end
          return true
        end,
      })
    elseif #els > 1 then
      local values = {}
      for i, e in ipairs(els) do values[i] = { e[1], e[2] } end
      rows[#rows + 1] = def({
        key = "cards." .. tostring(g.key), label = g.label, kind = "multi", values = values, tall = true,
        read = "HubCardsData.show(key)", set = "HubCardsData.setShow(key, on)",
        present = cardsPresent,
        get = function()
          local Dn, t = cardsData(), {}
          for _, c in ipairs(values) do t[c[1]] = Dn.show(c[1]) == true end
          return t
        end,
        line = function() return g.line end,
        -- v: a chip's key (flipped), or { key, on }
        apply = function(v)
          local Dn = cardsData()
          local key, on = v, nil
          if isTable(v) then key, on = v[1], v[2] == true else on = not (Dn.show(v) == true) end
          local mine = false
          for _, c in ipairs(values) do if c[1] == key then mine = true end end
          if not mine then return false, "no chip " .. tostring(key) end
          local ok, done, whyNot = try(Dn.setShow, key, on)
          if not ok then return false, "HubCardsData.setShow failed: " .. tostring(done) end
          if done ~= true then return false, tostring(whyNot or "refused") end
          return true
        end,
      })
      -- (M1-243) the quest colours, drawn inside "Beside a quest's name" where "Name in the level's colour" was: Name
      -- colour (Yellow, By level) and Level colour (By level, Yellow), side by side on the row's last line
      if g.key == "name" and isTable(D.COLOURS) and isFn(D.nameColour) and isFn(D.setNameColour)
          and isFn(D.levelColour) and isFn(D.setLevelColour) then
        for _, c in ipairs(D.COLOURS) do
          local get = c.key == "nameColour" and "nameColour" or "levelColour"
          local put = c.key == "nameColour" and "setNameColour" or "setLevelColour"
          rows[#rows + 1] = def({
            key = "cards." .. c.key, label = c.label, kind = "choice", values = c.values, within = "cards.name",
            read = "HubCardsData." .. get .. "()", set = "HubCardsData." .. put .. "(v)",
            present = cardsPresent,
            get = function() return cardsData()[get]() end,
            line = function(v)
              local what = c.key == "nameColour" and "A quest's name" or "A quest's level"
              if v == "yellow" then return what .. " in the game's quest yellow." end
              return what .. " in the game's colour for its level against yours."
            end,
            apply = function(v)
              local ok, done, whyNot = try(cardsData()[put], v)
              if not ok then return false, "HubCardsData." .. put .. " failed: " .. tostring(done) end
              if done ~= true then return false, tostring(whyNot or "refused") end
              return true
            end,
          })
        end
      end
      if g.key == "gives" then
        rows[#rows + 1] = def({
          key = "cards.rewards", label = "Shown on", kind = "choice", values = D.REWARDS, within = "cards.gives",
          read = "HubCardsData.rewards()", set = "HubCardsData.setRewards(v)",
          present = cardsPresent,
          get = function() return cardsData().rewards() end,
          line = function(v)
            if v == "ready" then return "Only on the quests ready to hand in." end
            return "On every quest."
          end,
          apply = function(v)
            local ok, done, whyNot = try(cardsData().setRewards, v)
            if not ok then return false, "HubCardsData.setRewards failed: " .. tostring(done) end
            if done ~= true then return false, tostring(whyNot or "refused") end
            return true
          end,
        })
      end
    end
  end
  return rows, D and type(D.SHOW_ALWAYS) == "string" and D.SHOW_ALWAYS or nil
end

local function build()
  defs = {}
  local secs = {}
  local function section(key, title, sub, rows, note)
    secs[#secs + 1] = { key = key, title = title, sub = sub, rows = rows, note = note }
  end

  -- 0. Your quests (M1-237): first, as the round's picture has it
  local cards, cardsNote = cardRows()
  section("cards", "Your quests", "The column beside the map. Whatever is switched off here stays in the quest's hover and on its page.",
    cards, cardsNote)

  -- 1. Keys
  section("keys", "Keys", "Candle takes the key only while switched on; the key with a modifier stays the game's.", {
    keysRow("quest", "The quest log key opens Candle"),
    keysRow("map", "The map key opens Candle"),
  })

  -- 2. Tooltips
  section("tips", "Tooltips", nil, {
    switchRow("tips.on", "Quests and item effects in tooltips", "Tips", "on", "set", function(v)
      return v and "Show quest needs, quest starters and how often item effects trigger."
        or "Off: Candle adds nothing to the game's tooltips."
    end),
  })

  -- 3. Candle's map
  local WM = owner("WorldMap")
  local cmap = {
    switchRow("cmap.sounds", "Map sounds", "Window", "mapSounds", "setMapSounds", function()
      return "Play the game's map sounds when Candle opens and closes."
    end),
  }
  local layers = WM and isTable(WM.LAYERS) and WM.LAYERS or (owner("Marks") and owner("Marks").LAYERS) or {}
  for _, l in ipairs(layers) do cmap[#cmap + 1] = layerRow("window", l) end
  cmap[#cmap + 1] = switchRow("people.on", "People and places", "People", "on", "setOn", function(v)
    return v and "Group members, spirit healers, flight masters, towns and entrances on Candle's map."
      or "Off: none of the four below is drawn."
  end, { read = "People.on()", set = "People.setOn(on)" })
  local P = owner("People")
  for _, l in ipairs(P and isTable(P.LAYERS) and P.LAYERS or {}) do cmap[#cmap + 1] = peopleRow(l) end
  cmap[#cmap + 1] = def({
    key = "people.names", label = "Names beside group members", kind = "choice",
    values = { { "auto", "Auto" }, { "on", "On" }, { "off", "Off" } },
    read = "People.names()", set = "People.setNames(v), else /candle people names <v>",
    present = function()
      local Pp = owner("People")
      if not (Pp and isFn(Pp.names)) then return false, "People.names" end
      if not (isFn(Pp.setNames) or isFn(NS.slash)) then return false, "People.setNames (or /candle)" end
      return true
    end,
    get = function() return owner("People").names() end,
    line = function(v)
      if v == "auto" then return "Auto: in a party, not in a raid." end
      if v == "on" then return "Always, raids too." end
      return "Never: the name is in the hover text only."
    end,
    apply = function(v)
      local Pp = owner("People")
      if isFn(Pp.setNames) then
        local ok, err = try(Pp.setNames, v)
        if not ok then return false, "People.setNames failed: " .. tostring(err) end
        return true
      end
      local ok, err = try(NS.slash, "people names " .. tostring(v))
      if not ok then return false, "/candle people names failed: " .. tostring(err) end
      return true
    end,
  })
  section("cmap", "Candle's map", "The layers are saved once for both maps: one switched here is switched on the game's map too.", cmap)

  -- 4. The game's map
  local gmap = {
    switchRow("gmap.on", "Candle's marks on the game's map", "WorldMap", "on", "set", function(v)
      return v and "Givers, turn-ins, objective places and enabled pins on the game's map." or "Candle's marks and pins are hidden on the game's map."
    end, {
      set = "WorldMap.set(\"on\", on)",
      apply = function(v)
        local ok, done = try(owner("WorldMap").set, "on", v == true)
        if not ok then return false, "WorldMap.set failed: " .. tostring(done) end
        return true
      end,
    }),
  }
  for _, l in ipairs(layers) do gmap[#gmap + 1] = layerRow("game", l) end
  section("gmap", "The game's map", "The same layers as Candle's map; only \"Not yet\" starts off here.", gmap)

  -- 5. Minimap
  section("mini", "Minimap", nil, {
    switchRow("mini.on", "Quest marks around the minimap", "MiniMarks", "on", "set", function(v)
      return v and "Givers, turn-ins and tracked quests' places near you, inside the minimap's edge."
        or "Off: nothing of Candle's on the minimap."
    end),
    def({
      key = "mini.size", label = "Mark size on the minimap", kind = "choice",
      values = (function() local t = {} for _, px in ipairs(MINI_SIZES) do t[#t + 1] = { px, px .. "" } end return t end)(),
      read = "MiniMarks.size(), else its saved size", set = "MiniMarks.setSize(px), else /candle mini size <px>",
      present = function()
        local MM = owner("MiniMarks")
        if not MM then return false, "MiniMarks" end
        if not (isFn(MM.setSize) or isFn(MM.command)) then return false, "MiniMarks.setSize (or MiniMarks.command)" end
        return true
      end,
      get = function() return miniSize() end,
      line = function(v) return "A giver's mark, " .. tostring(v) .. " px; places a little smaller." end,
      apply = function(v)
        local MM = owner("MiniMarks")
        if isFn(MM.setSize) then
          local ok, err = try(MM.setSize, v)
          if not ok then return false, "MiniMarks.setSize failed: " .. tostring(err) end
          return true
        end
        local ok, err = try(MM.command, "size " .. tostring(v))
        if not ok then return false, "/candle mini size failed: " .. tostring(err) end
        return true
      end,
    }),
  })

  -- 6. The list
  local soonValues = {}
  for _, n in ipairs(WM and isTable(WM.SOON_STEPS) and WM.SOON_STEPS or {}) do soonValues[#soonValues + 1] = { n, tostring(n) } end
  section("list", "The list", nil, {
    def({
      key = "list.rows", label = "Row size", kind = "choice", values = ROW_SIZES,
      read = "Panel.rowSize()", set = "Panel.setRowSize(v)",
      present = function()
        local Pn = owner("Panel")
        if not (Pn and isFn(Pn.setRowSize) and (isFn(Pn.rowSize) or isFn(Pn.getRowSize))) then
          return false, "Panel.rowSize / Panel.setRowSize"
        end
        return true
      end,
      get = function()
        local Pn = owner("Panel")
        return (Pn.rowSize or Pn.getRowSize)()
      end,
      line = function(v)
        if v == "compact" then return "One line a quest, closer together." end
        if v == "roomy" then return "Two lines a quest: the giver or objective under the name." end
        return "One line a quest, the objective or giver dim at its end."
      end,
      apply = function(v)
        local ok, err = try(owner("Panel").setRowSize, v)
        if not ok then return false, "Panel.setRowSize failed: " .. tostring(err) end
        return true
      end,
    }),
    def({
      -- ticket P2-055 (the owner's ruling P3-051-D2): one switch shows the quests that are not in the game yet
      key = "list.notInGame", label = "Show quests that are not in the game yet", kind = "switch",
      read = "WorldMap.showNotInGame()", set = "WorldMap.setShowNotInGame(on)",
      present = function()
        local W = owner("WorldMap")
        if not (W and isFn(W.showNotInGame) and isFn(W.setShowNotInGame)) then
          return false, "WorldMap.showNotInGame / setShowNotInGame"
        end
        return true
      end,
      get = function() return owner("WorldMap").showNotInGame() == true end,
      line = function(v)
        local n = ""
        local D = owner("DB")
        local okM, m = try(D and D.notInGameMeta)
        if okM and isTable(m) and type(m.certain) == "number" and type(m.likely) == "number" then
          n = " (" .. (m.certain + m.likely) .. " quests)"
        end
        if v then return "On: they show everywhere, like any other quest" .. n .. "." end
        return "Off hides them from maps, lists and name searches" .. n .. ". Find a quest by number."
      end,
      apply = function(v)
        local ok, got = try(owner("WorldMap").setShowNotInGame, v == true)
        if not ok then return false, "WorldMap.setShowNotInGame failed: " .. tostring(got) end
        if got ~= (v == true) then return false, "the setting could not be saved" end
        return true
      end,
    }),
    def({
      key = "list.soon", label = "\"Soon\": levels ahead", kind = "choice", values = soonValues,
      read = "WorldMap.soon()", set = "WorldMap.setSoon(n), else WorldMap.cycleSoon() until the value",
      present = function()
        local W = owner("WorldMap")
        if not (W and isFn(W.soon) and isFn(W.cycleSoon) and #soonValues > 0) then return false, "WorldMap.soon / cycleSoon" end
        return true
      end,
      get = function() return tonumber(owner("WorldMap").soon()) end,
      line = function(v) return "A quest up to " .. tostring(v) .. " level" .. (v == 1 and "" or "s") .. " above you counts as soon." end,
      apply = function(v)
        -- the owner's setter steps to the next value; it is called until it reaches this one (at most one round)
        local W = owner("WorldMap")
        if isFn(W.setSoon) then                   -- a direct setter, once the owner has one
          local ok, got = try(W.setSoon, v)
          if not ok then return false, "WorldMap.setSoon failed: " .. tostring(got) end
          if got ~= v then return false, "WorldMap.setSoon kept " .. tostring(got) end
          return true
        end
        -- stepping: the panel is not repainted between the steps (hush), once at the end (review F10). The
        -- window's own listener still hears each step: only WorldMap.setSoon removes those (notes/settings.md).
        local okS, now = try(W.soon)
        if okS and now == v then return true end
        local done, whyNot = false, nil
        hush = true
        for _ = 1, #soonValues + 1 do
          local ok, err = try(W.cycleSoon)
          if not ok then whyNot = "WorldMap.cycleSoon failed: " .. tostring(err) break end
          okS, now = try(W.soon)
          if okS and now == v then done = true break end
        end
        hush = false
        if Set.shown() then Set.paint() end
        if done then return true end
        return false, whyNot or ("WorldMap.cycleSoon did not reach " .. tostring(v))
      end,
    }),
    switchRow("list.levelup", "Level-up line in chat", "Alerts", "on", "set", function(v)
      return v and "On a level up: \"Level 27: 5 more quests open to you\"." or "Off: nothing is said on a level up."
    end),
  })

  -- 7. Look
  section("look", "Look", nil, {
    def({
      key = "look.marks", label = "Quest marks drawn as", kind = "choice",
      values = { { "art", "The game's art" }, { "glyph", "Glyphs" } },
      read = "Skin.marksMode()", set = "Skin.setMarksMode(k), then Window.paint()",
      present = function()
        local Sk = owner("Skin")
        if not (Sk and isFn(Sk.marksMode) and isFn(Sk.setMarksMode)) then return false, "Skin.marksMode / setMarksMode" end
        return true
      end,
      get = function() return owner("Skin").marksMode() end,
      line = function(v)
        if v == "glyph" then return "Candle's own ! and ?, for a client without the game's pictures." end
        return "The game's own quest pictures, where the client has them."
      end,
      apply = function(v)
        local ok, done = try(owner("Skin").setMarksMode, v)
        if not ok then return false, "Skin.setMarksMode failed: " .. tostring(done) end
        if done == false then return false, "Skin.setMarksMode refused " .. tostring(v) end
        local Win = owner("Window")
        if Win and isFn(Win.frame) and isFn(Win.paint) then
          local okF, f = try(Win.frame)
          local okS, s = call(okF and f or nil, "IsShown")
          if okS and s == true then pcall(Win.paint) end
        end
        return true
      end,
    }),
    -- the fade while the character moves (Window.lua, "The fade"; owner 2026-12-14): off, or how much of full
    def({
      key = "look.fade", label = "See-through while you move", kind = "choice",
      values = (function()
        local t, cur = { { "off", "Off" } }, nil
        local W = owner("Window")
        if W and isFn(W.fadeSetting) then local ok, on, n = try(W.fadeSetting) if ok and on then cur = n end end
        local seen = false
        for _, n in ipairs({ 15, 25, 40, 55, 70 }) do
          if cur and not seen and cur < n then t[#t + 1] = { cur, cur .. "%" } seen = true end
          if n == cur then seen = true end
          t[#t + 1] = { n, n .. "%" }
        end
        if cur and not seen then t[#t + 1] = { cur, cur .. "%" } end
        return t
      end)(),
      read = "Window.fadeSetting()", set = "Window.setFade(on, strength)",
      present = function()
        local W = owner("Window")
        if not (W and isFn(W.fadeSetting) and isFn(W.setFade)) then return false, "Window.fadeSetting / setFade" end
        return true
      end,
      get = function()
        local on, n = owner("Window").fadeSetting()
        return on and n or "off"
      end,
      line = function(v)
        if v == "off" then return "Off: the window stays solid while you move." end
        return "While you move, the window shows at " .. tostring(v) .. "% so you see the way; solid again when you stop or point at it."
      end,
      apply = function(v)
        local W = owner("Window")
        local ok, on, n
        if v == "off" then ok, on, n = try(W.setFade, false, nil)
        else ok, on, n = try(W.setFade, true, v) end
        if not ok then return false, "Window.setFade failed: " .. tostring(on) end
        if (v == "off" and on ~= false) or (v ~= "off" and (on ~= true or n ~= v)) then return false, "Window.setFade kept " .. tostring(on) .. " " .. tostring(n) end
        return true
      end,
    }),
    -- the marks kept bright while see-through (owner in game, 2026-12-14: "a poe map style view"); on at first
    def({
      key = "look.fadeMarks", label = "Keep marks bright while see-through", kind = "switch",
      read = "Window.fadeSetting() (3rd)", set = "Window.setFade(nil, nil, on)",
      present = function()
        local W = owner("Window")
        if not (W and isFn(W.fadeSetting) and isFn(W.setFade)) then return false, "Window.fadeSetting / setFade" end
        return true
      end,
      get = function() local _, _, m = owner("Window").fadeSetting() return m == true end,
      grey = function()
        local W = owner("Window")
        if isFn(W.fadeCanLift) then
          local ok, can = try(W.fadeCanLift)
          if ok and can == false then return "Not available in this client: the whole window fades evenly." end
        end
        local on = W.fadeSetting()
        if not on then return "The window does not fade: switch the row above on first." end
        return nil
      end,
      line = function(v)
        local W = owner("Window")
        if isFn(W.fadeCanLift) then
          local ok, can = try(W.fadeCanLift)
          if ok and can == false then return "This client cannot keep marks bright: the whole window fades evenly." end
        end
        return v and "Your arrow and your quests' marks stay bright; the rest of the window goes faint."
          or "Off: the whole window fades evenly."
      end,
      apply = function(v)
        local ok, _, _, m = try(owner("Window").setFade, nil, nil, v == true)
        if not ok then return false, "Window.setFade failed" end
        if m ~= (v == true) then return false, "Window.setFade kept " .. tostring(m) end
        return true
      end,
    }),
    -- the quest giver's picture on the quest page (QuestSheet.lua, P2-037): on unless switched off
    switchRow("look.giver", "A picture of the quest giver", "QuestSheet", "pictureOn", "setPicture", function(v)
      return v and "On the quest page, when the game has that person loaded (as a rule: in your zone)."
        or "Off: the quest page shows no picture."
    end),
  })

  -- 8. Data
  section("data", "Data", nil, {
    def({
      key = "data.built", label = "The quest data was built", kind = "info",
      read = "DB.meta.built", set = "(read only)",
      present = function()
        if not stamp() then return false, "DB.meta" end
        return true
      end,
      get = function() local m = stamp() return m.built ~= nil and tostring(m.built) or "not stamped" end,
      line = function() return "Build date of the installed quest data." end,
    }),
    def({
      key = "data.credits", label = "Credits", kind = "buttons",
      read = "DB.credits()", set = "Show credits",
      present = function()
        return isTable(NS.Credits) and isTable(NS.DB) and isFn(NS.DB.credits) and #NS.DB.credits() > 0, "DB.credits"
      end,
      get = function() return "" end,
      line = function() return "Data sources and contributors to Kobold DB." end,
      actions = function()
        return { { text = "View credits", run = function()
          asking = false
          Set.view.returnOffset, Set.view.off = Set.view.off, 0
          return true, nil, "all"
        end } }
      end,
    }),
    def({
      key = "data.combatLog", label = "Advanced combat logging", kind = "buttons",
      read = "Game.combatLogState()", set = "Start or stop through Settings",
      present = function()
        local g = owner("Game")
        return g and isFn(g.combatLogState) and isFn(g.setCombatLog), "Game combat logging"
      end,
      get = function()
        local state = NS.Game.combatLogState()
        if state ~= "off" and asking == "data.combatLog" then asking = false end
        if state == "other" or state == "manual" then why["data.combatLog"] = nil end
        return state
      end,
      line = function(state)
        if asking == "data.combatLog" then return "Records player names and realms on disk. The file can grow large." end
        if state == "on" then return "Recording. Stop before /reload or advanced logging may stay on." end
        if state == "other" then return "Already recording outside Candle. Use /combatlog to stop." end
        if state == "restore" then return "Recording stopped. Restore your previous setting." end
        if state == "manual" then return NS.Game.COMBAT_LOG_HELP end
        return "Off. Record a fight to a local file with advanced logging enabled."
      end,
      actions = combatLogActions,
    }),
    def({
      key = "data.reset", label = "Settings and window layout", kind = "buttons",
      read = "(an action)", set = "/candle reset (NS.slash), after asking",
      present = function()
        if not isFn(NS.slash) then return false, "NS.slash" end
        return true
      end,
      get = function() return asking == "data.reset" and "asking" or "" end,
      line = function()
        if asking == "data.reset" then return Set.RESET_ASK end
        return "Back to the defaults; type /reload afterwards. Characters, goals and readings stay."
      end,
      actions = function()
        if asking == "data.reset" then
          return { { text = "Keep them", run = function() asking = false return true end },
            { text = "Clear", run = function()
              asking = false
              local ok, err = try(NS.slash, "reset")
              if not ok then return false, "/candle reset failed: " .. tostring(err) end
              return true, nil, "all"
            end } }
        end
        return { { text = "Clear...", run = function() asking = "data.reset" askedAt = clock() return true end } }
      end,
    }),
  })
  return secs
end

-- the row as the panel and the status see it now
local function readRow(d)
  local r = { key = d.key, label = d.label, kind = d.kind, read = d.read, set = d.set, values = d.values,
    within = d.within, tall = d.tall }
  local okP, shown, need = pcall(d.present)
  r.shown = okP and shown == true
  if not okP then need = "its owner raised: " .. tostring(shown) end
  r.need = need
  if not r.shown then return r end
  local okG, v = pcall(d.get)
  if okG then r.value = v else r.err = tostring(v) end
  if d.kind == "switch" then r.text = r.value == nil and "?" or onOff(r.value)
  elseif d.kind == "choice" then
    r.text = tostring(r.value)
    for _, c in ipairs(d.values or {}) do if c[1] == r.value then r.text = c[2] end end
  elseif d.kind == "multi" then
    -- several chips, each lit or dark: the words name what is dark
    local off = {}
    for _, c in ipairs(d.values or {}) do
      if not (isTable(r.value) and r.value[c[1]] == true) then off[#off + 1] = c[2] end
    end
    r.text = #off == 0 and "all on" or ("off: " .. table.concat(off, ", "))
  elseif d.kind == "info" then r.text = tostring(r.value)
  else r.text = asking == d.key and "asking" or "" end
  if isFn(d.words) and okG then
    local okW, w = pcall(d.words, r.value)
    if okW and type(w) == "string" then r.text = w end
  end
  if isFn(d.grey) then
    local okY, g = pcall(d.grey)
    if okY and type(g) == "string" then r.grey = g end
  end
  if isFn(d.line) then
    local okL, l = pcall(d.line, r.value)
    r.line = okL and tostring(l or "") or ""
  end
  if why[d.key] and not r.grey then r.why = why[d.key] end
  if d.kind == "buttons" and asking == d.key then r.ask = true end
  if isFn(d.actions) then
    local okA, a = pcall(d.actions, r.value)
    r.actions = okA and isTable(a) and a or {}
  end
  return r
end

function Set.model()
  local secs = build()
  for _, s in ipairs(secs) do
    for i, d in ipairs(s.rows) do s.rows[i] = readRow(d) end
  end
  return secs
end

-- What a control does: through the owner. -> ok, why
function Set.change(key, value)
  local d = defs[key]
  if not d then build() d = defs[key] end
  if not d then return false, "no row " .. tostring(key) end
  local okP, present = pcall(d.present)
  if not (okP and present) then return false, "its owner is not there" end
  if isFn(d.grey) then
    local okY, g = pcall(d.grey)
    if okY and type(g) == "string" then why[key] = nil return false, g end
  end
  if d.kind == "buttons" then
    local a = readRow(d).actions[value]
    if not (isTable(a) and isFn(a.run)) then return false, "no action " .. tostring(value) end
    local ok, done, whyNot, scope = pcall(a.run)
    if not ok then why[key] = tostring(done) return false, why[key] end
    if done == false then why[key] = tostring(whyNot) return false, why[key] end
    why[key] = nil
    return true, nil, scope
  end
  local ok, done, whyNot = pcall(d.apply, value)
  if not ok then why[key] = tostring(done) return false, why[key] end
  if done == false then why[key] = tostring(whyNot or "refused") return false, why[key] end
  why[key] = nil
  return true
end

-- every row, its value and the call behind it (the tests read it)
function Set.statusLines()
  local out = {}
  local W = owner("Window")
  out[#out + 1] = "settings panel: " .. (Set.shown() and "open" or "closed") .. "; held by "
    .. (Set.view.popup and "NS.Window.popup (a child of the window's catcher)" or (Set.view.parent or "nothing yet"))
    .. "; NS.Window.popup " .. ((W and isFn(W.popup)) and "exists" or "absent (a plain child of the window, Escape through UISpecialFrames)")
    .. (Set.view.contentH and ("; content " .. Set.view.contentH .. " high, shown " .. tostring(Set.view.clipH) .. ", scrolled " .. tostring(Set.view.off)) or "") .. "."
  local hidden = 0
  for _, s in ipairs(Set.model()) do
    out[#out + 1] = s.title .. ":"
    for _, r in ipairs(s.rows) do
      if r.shown then
        out[#out + 1] = "  " .. r.label .. ": " .. (r.kind == "buttons" and "(a button)" or tostring(r.text)) .. " (reads " .. tostring(r.read)
          .. "; sets " .. tostring(r.set) .. ")" .. (r.grey and (" greyed: " .. r.grey) or "") .. (r.why and (" last refused: " .. r.why) or "")
          .. (r.err and (" read failed: " .. r.err) or "")
      else
        hidden = hidden + 1
        out[#out + 1] = "  not shown: " .. r.label .. " (" .. tostring(r.need or "absent") .. " absent)"
      end
    end
  end
  out[#out + 1] = hidden .. " row" .. (hidden == 1 and "" or "s") .. " not shown."
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------------------------------------------

Set.view = { rows = {}, sections = {}, off = 0, popup = false, opened = 0, closed = 0, paints = 0 }
local p = nil             -- the built frames
local usedPopup = false   -- this showing went through NS.Window.popup

local function K() return NS.Skin end

-- the panel's name, unless a frame already took it (a build tried again after a failure)
local function freeName()
  if rawget(_G, "KoboldsCandleSettings") == nil then return Set.NAME end
  return nil
end
local function warn() local Q = K().QCOLOUR return Q and Q.orange or K().C.gold end

-- the tick: two strokes of small squares (no art, no rotation)
local TICK = { { 3, 7 }, { 4, 8 }, { 5, 9 }, { 6, 10 }, { 7, 9 }, { 8, 8 }, { 9, 7 }, { 10, 6 }, { 11, 5 }, { 12, 4 } }

local function level(f)
  local ok, l = call(f, "GetFrameLevel")
  if ok and type(l) == "number" then return l end
  return nil
end

local function windowFrame()
  local Win = owner("Window")
  if not (Win and isFn(Win.frame)) then return nil end
  local ok, f = try(Win.frame)
  if ok and isTable(f) then return f end
  return nil
end

local function newRow(content)
  local Sk, C = K(), K().C
  local b = CreateFrame("Button", nil, content)
  local r = { b = b, chips = {}, buttons = {}, tick = {} }
  r.bg = Sk.rect(b, C.card, "BACKGROUND")
  call(r.bg, "SetAllPoints", b)
  r.edge = Sk.edge(b, C.cardEdge)
  r.hl = Sk.rect(b, C.cardHover, "HIGHLIGHT")
  call(r.hl, "SetAllPoints", b)
  r.label = Sk.text(b, "body", C.text)
  r.line = Sk.text(b, "small", C.dim)
  call(r.line, "SetPoint", "TOPLEFT", b, "TOPLEFT", 12, -27)
  call(r.line, "SetPoint", "TOPRIGHT", b, "TOPRIGHT", -12, -27)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function()
      local ok, err = pcall(function()
        local spec = r.spec
        if spec and spec.kind == "switch" and spec.shown and not spec.grey then
          Set.change(spec.key, not (spec.value == true))
          Set.paint(r.section)
        end
      end)
      if not ok and isFn(NS.caught) then NS.caught("a settings row's click", err) end
    end)
  end
  return r
end

local function switchParts(r)
  if r.box then return end
  local Sk, C = K(), K().C
  local box = CreateFrame("Frame", nil, r.b)
  r.box = box
  call(box, "SetSize", 16, 16)
  call(box, "SetPoint", "TOPRIGHT", r.b, "TOPRIGHT", -12, -8)
  r.boxBg = Sk.rect(box, C.input, "ARTWORK")
  call(r.boxBg, "SetAllPoints", box)
  r.boxEdge = Sk.edge(box, C.chipEdge, "OVERLAY")
  for i, xy in ipairs(TICK) do
    local t = Sk.rect(box, C.chipOn, "OVERLAY", 1)
    call(t, "SetSize", 2, 2)
    call(t, "SetPoint", "TOPLEFT", box, "TOPLEFT", xy[1], -xy[2])
    r.tick[i] = t
  end
  r.state = Sk.text(r.b, "chip", C.dim)
  call(r.state, "SetJustifyH", "RIGHT")
  call(r.state, "SetPoint", "TOPRIGHT", box, "TOPLEFT", -6, -1)
end

local function chipsFor(r, spec)
  local Sk = K()
  for i, c in ipairs(spec.values or {}) do
    local chip = r.chips[i]
    if not chip then
      chip = Sk.chip(r.b, c[2], function()
        local s = r.spec
        if not (s and s.shown) or s.grey then return end
        Set.change(s.key, s.values[i][1])
        Set.paint(r.section)
      end)
      r.chips[i] = chip
    end
    Sk.setLabel(chip, c[2])
  end
  local n = #(spec.values or {})
  for i = n, 1, -1 do
    local chip = r.chips[i]
    if i == n then Sk.place(chip, "TOPRIGHT", r.b, "TOPRIGHT", -12, -8)
    else Sk.place(chip, "RIGHT", r.chips[i + 1], "LEFT", -6, 0) end
  end
  for i = n + 1, #r.chips do call(r.chips[i], "Hide") end
  return r.chips[1]
end

---------------------------------------------------------------------------------------------------------------
-- (M1-237) Rows that are taller than one line of chips: a row of several chips ("multi") flows its chips onto as many
-- lines as they need, and a `tall` row's quiet line may wrap. Every width and height that decides it is the client's
-- own measure of the text (GetStringWidth / GetStringHeight on a hidden font string of the same face, as HubCards'
-- measurer; ASSUMED as there: a hidden font string measures as a shown one). A client that answers nothing gets the
-- chips four to a line and the quiet line on one line. The chips are then placed against each other (anchors).
---------------------------------------------------------------------------------------------------------------

local measured, measuredAt = {}, nil
local function measurer(role, wrap)
  p.meas = p.meas or {}
  local k = role .. (wrap and ":h" or ":w")
  local fs = p.meas[k]
  if not fs then
    fs = K().text(p.frame, role)
    call(fs, "SetPoint", "TOPLEFT", p.frame, "TOPLEFT", 0, 0)
    call(fs, "SetJustifyV", "TOP")
    call(fs, "SetWordWrap", wrap == true)
    call(fs, "Hide")
    p.meas[k] = fs
  end
  -- the small face taken late (Skin.faceEpoch): what was measured in the fall back's letters is forgotten
  local epoch = K().faceEpoch
  if measuredAt ~= epoch then measured, measuredAt = {}, epoch end
  return fs
end
-- the width of one line of text -> a number, or nil when the client answers nothing
local function widthOf(role, text)
  if not p or type(text) ~= "string" or text == "" then return nil end
  local fs = measurer(role, false)
  local k = role .. "\1" .. text
  local hit = measured[k]
  if hit == nil then
    call(fs, "SetText", text)
    local ok, w = call(fs, "GetStringWidth")
    hit = (ok and type(w) == "number" and w > 0) and w or false
    measured[k] = hit
  end
  return hit or nil
end
-- the height of a text wrapped at this width -> a number, or nil
local function heightOf(role, text, width)
  if not p or type(text) ~= "string" or text == "" or not (type(width) == "number" and width > 0) then return nil end
  local fs = measurer(role, true)
  local k = role .. "\1" .. floor(width + 0.5) .. "\1" .. text
  local hit = measured[k]
  if hit == nil then
    call(fs, "SetWidth", width)
    call(fs, "SetText", text)
    local ok, h = call(fs, "GetStringHeight")
    hit = (ok and type(h) == "number" and h > 0) and h or false
    measured[k] = hit
  end
  return hit or nil
end

-- the chips of a "multi" row, by line: { { 1, 2, 3 }, { 4, 5 } } (indexes into spec.values)
local function flowOf(spec)
  local n = #(spec.values or {})
  local lines = {}
  local cw = Set.view.contentW
  local lw = widthOf("body", spec.label)
  local ws, known = {}, lw ~= nil and type(cw) == "number"
  for i, c in ipairs(spec.values or {}) do
    local w = known and widthOf("small", c[2]) or nil
    if not w then known = false break end
    ws[i] = w + 2 * Set.CHIP_PAD
  end
  if known then
    -- the room beside the label: the row less its two margins, the label and the gap after it
    local room = cw - 24 - lw - 14
    local line, used = {}, 0
    for i = 1, n do
      local need = ws[i] + (#line > 0 and Set.CHIP_GAP or 0)
      if #line > 0 and used + need > room then
        lines[#lines + 1] = line
        line, used, need = {}, 0, ws[i]
      end
      line[#line + 1] = i
      used = used + need
    end
    if #line > 0 then lines[#lines + 1] = line end
  else
    for i = 1, n do
      if (i - 1) % 4 == 0 then lines[#lines + 1] = {} end
      local line = lines[#lines]
      line[#line + 1] = i
    end
  end
  if #lines == 0 then lines[1] = {} end
  return lines
end

-- A row's shape: its chips by line (a "multi" row), how many lines of controls it has, where its quiet line starts
-- and how high the row is. A row that is not `tall` is Set.ROW_H, as every row was before M1-237.
local function shapeOf(spec)
  local shape = { lines = 1, lineY = 27, h = Set.ROW_H }
  if spec.kind == "multi" then
    shape.flow = flowOf(spec)
    shape.lines = #shape.flow
  end
  if spec.more then shape.lines = shape.lines + 1 end      -- the choice drawn inside this row, on a line of its own
  shape.lineY = 27 + (shape.lines - 1) * Set.CHIP_LINE
  shape.h = Set.ROW_H + (shape.lines - 1) * Set.CHIP_LINE
  if spec.tall and type(Set.view.contentW) == "number" then
    local words = spec.grey or spec.why or spec.line or ""
    local one, all = heightOf("small", "X", 1000), heightOf("small", words, Set.view.contentW - 24)
    if one and all and all > one * 1.5 then shape.h = shape.h + floor(all - one + 0.5) end
  end
  return shape
end

-- the rows drawn as boxes: a row with `within` is not one of them, it rides on the row it names (spec.more)
local function topRows(rows)
  local out, byKey = {}, {}
  for _, r in ipairs(rows) do
    if r.shown and not r.within then
      out[#out + 1] = r
      byKey[r.key] = r
      r.more, r.mores = nil, nil                         -- (the same rows can be walked twice: made again each time)
    end
  end
  -- (M1-243) a row may hold several: `mores` in their order ("Name colour", then "Level colour"); `more` is the first
  for _, r in ipairs(rows) do
    local host = r.shown and r.within and byKey[r.within]
    if host then
      host.mores = host.mores or {}
      host.mores[#host.mores + 1] = r
      host.more = host.more or r
    end
  end
  return out
end

-- a "multi" row's chips: each lit or dark on its own, a press flips that one. -> the first chip (the label ends
-- against it)
local function multiFor(r, spec, shape)
  local Sk = K()
  r.multi = r.multi or {}
  local grey = spec.grey ~= nil
  for i, c in ipairs(spec.values or {}) do
    local chip = r.multi[i]
    if not chip then
      chip = Sk.chip(r.b, c[2], function()
        local sp = r.spec
        if not (sp and sp.shown) or sp.grey then return end
        Set.change(sp.key, sp.values[i][1])
        Set.paint(r.section)
      end, true)
      r.multi[i] = chip
    end
    Sk.setLabel(chip, c[2])
    Sk.setOn(chip, isTable(spec.value) and spec.value[c[1]] == true)
    call(chip, "SetAlpha", grey and 0.45 or 1)
    call(chip, "EnableMouse", not grey)
    call(chip, "Show")
  end
  for i = #(spec.values or {}) + 1, #r.multi do call(r.multi[i], "Hide") end
  for li, line in ipairs(shape.flow) do
    for k = #line, 1, -1 do
      local chip = r.multi[line[k]]
      if k == #line then Sk.place(chip, "TOPRIGHT", r.b, "TOPRIGHT", -12, -(8 + (li - 1) * Set.CHIP_LINE))
      else Sk.place(chip, "RIGHT", r.multi[line[k + 1]], "LEFT", -Set.CHIP_GAP, 0) end
    end
  end
  return r.multi[(shape.flow[1] or {})[1] or 1]
end

-- the choice drawn inside a row (spec.more: "Shown on"), on the row's last line of controls: its words, then its
-- chips, one lit
-- (M1-243) A row may hold several such choices (spec.mores: "Name colour" and "Level colour" in "Beside a quest's
-- name"): they share that one line, the last at the right edge, each one's chips against its own words and its words
-- Set.MORE_GAP right of the choice before it (anchored, no width estimated). The first one's chips and words stay
-- r.more / r.moreLabel; each further one is r.moreSets[k] = { chips, label } (r.moreSets[1] is the first).
Set.MORE_GAP = 14
local function moreFor(r, spec, shape)
  local Sk, C = K(), K().C
  local mores = spec and (spec.mores or (spec.more and { spec.more })) or {}
  r.more = r.more or {}
  r.moreSets = r.moreSets or {}
  r.moreSets[1] = r.moreSets[1] or { chips = r.more }
  for k = #mores + 1, #r.moreSets do
    local set = r.moreSets[k]
    for _, chip in ipairs(set.chips) do call(chip, "Hide") end
    if set.label then call(set.label, "Hide") end
  end
  local rightOf = nil                                 -- what the choice to the right starts at (its words)
  for k = #mores, 1, -1 do
    local more = mores[k]
    local set = r.moreSets[k]
    if not set then set = { chips = {} } r.moreSets[k] = set end
    local chips = set.chips
    local n = #(more.values or {})
    for i, c in ipairs(more.values or {}) do
      local chip = chips[i]
      if not chip then
        chip = Sk.chip(r.b, c[2], function()
          local all = r.spec and (r.spec.mores or (r.spec.more and { r.spec.more })) or {}
          local sp = all[k]
          if not (sp and sp.shown) or sp.grey then return end
          Set.change(sp.key, sp.values[i][1])
          Set.paint(r.section)
        end, true)
        chips[i] = chip
      end
      Sk.setLabel(chip, c[2])
      Sk.setOn(chip, c[1] == more.value)
      call(chip, "Show")
    end
    for i = n + 1, #chips do call(chips[i], "Hide") end
    for i = n, 1, -1 do
      if i == n then
        if rightOf then Sk.place(chips[i], "RIGHT", rightOf, "LEFT", -Set.MORE_GAP, 0)
        else Sk.place(chips[i], "TOPRIGHT", r.b, "TOPRIGHT", -12, -(8 + (shape.lines - 1) * Set.CHIP_LINE)) end
      else Sk.place(chips[i], "RIGHT", chips[i + 1], "LEFT", -Set.CHIP_GAP, 0) end
    end
    if not set.label then
      set.label = Sk.text(r.b, "small", C.dim)
      call(set.label, "SetJustifyH", "RIGHT")
    end
    call(set.label, "SetText", more.label or "")
    call(set.label, "ClearAllPoints")
    if chips[1] then call(set.label, "SetPoint", "RIGHT", chips[1], "LEFT", -8, 0) end
    call(set.label, n > 0 and "Show" or "Hide")
    rightOf = set.label
  end
  r.moreLabel = r.moreSets[1].label
  if #mores == 0 then
    for _, chip in ipairs(r.more) do call(chip, "Hide") end
    if r.moreLabel then call(r.moreLabel, "Hide") end
  end
end

local function buttonsFor(r, spec)
  local Sk = K()
  local acts = spec.actions or {}
  for i, a in ipairs(acts) do
    local b = r.buttons[i]
    if not b then
      b = Sk.button(r.b, a.text, function()
        local s = r.spec
        if not (s and s.shown) then return end
        -- just asked: the second click of a double click lands here and is dropped (review F2)
        if s.ask and askedAt then
          local t = clock()
          if t and t - askedAt < Set.ASK_GUARD then return end
        end
        local _, _, scope = Set.change(s.key, i)
        Set.paint(scope == "all" and nil or r.section)
      end)
      r.buttons[i] = b
    end
    Sk.setLabel(b, a.text)
    call(b, "Show")
  end
  -- right to left from the first action: the first sits at the row's right edge, where the button clicked to ask
  -- was, so the question's first answer ("Keep them") is under the cursor (review F2)
  local n = #acts
  r.order = {}
  for i = 1, n do
    if i == 1 then Sk.place(r.buttons[i], "TOPRIGHT", r.b, "TOPRIGHT", -12, -7)
    else Sk.place(r.buttons[i], "RIGHT", r.buttons[i - 1], "LEFT", -8, 0) end
    r.order[i] = acts[i].text
  end
  for i = n + 1, #r.buttons do call(r.buttons[i], "Hide") end
  return r.buttons[n] or r.buttons[1]      -- the leftmost: the label's right edge is anchored to it
end

-- one row's look from its model row
local function paintRow(r, spec)
  local Sk, C = K(), K().C
  r.spec = spec
  local grey = spec.grey ~= nil
  call(r.label, "SetText", spec.label)
  Sk.ink(r.label, grey and C.faint or C.text)
  local lineText = spec.grey or spec.why or spec.line or ""
  call(r.line, "SetText", lineText)
  Sk.ink(r.line, (spec.grey or spec.why) and warn() or (spec.ask and C.gold or C.dim))
  -- the control, and the label's right edge anchored to its left (never an estimated width)
  local left, dy = nil, 0
  local isSwitch = spec.kind == "switch"
  if isSwitch then switchParts(r) end
  if r.box then
    call(r.box, isSwitch and "Show" or "Hide")
    call(r.state, isSwitch and "Show" or "Hide")
  end
  if isSwitch then
    local on = spec.value == true
    for _, t in ipairs(r.tick) do call(t, on and "Show" or "Hide") end
    Sk.edgeColour(r.boxEdge, grey and C.line or (on and C.chipOn or C.chipEdge))
    call(r.state, "SetText", on and "On" or "Off")
    Sk.ink(r.state, grey and C.faint or (on and C.gold or C.dim))
    left, dy = r.state, 0
  end
  if spec.kind == "choice" then
    left, dy = chipsFor(r, spec), -1
    for i, c in ipairs(spec.values or {}) do
      local chip = r.chips[i]
      call(chip, "Show")
      Sk.setOn(chip, c[1] == spec.value)
      call(chip, "SetAlpha", grey and 0.45 or 1)
      call(chip, "EnableMouse", not grey)
    end
  else
    for _, chip in ipairs(r.chips) do call(chip, "Hide") end
  end
  if spec.kind == "buttons" then left, dy = buttonsFor(r, spec), -2
  else for _, b in ipairs(r.buttons) do call(b, "Hide") end end
  -- (M1-237) several chips, each on its own; a choice inside the row; a quiet line that may wrap, under the last
  -- line of controls. A row that is none of these is drawn as it always was.
  if spec.kind == "multi" or spec.more or spec.tall or r.shaped then
    local shape = shapeOf(spec)
    r.shaped = true
    if spec.kind == "multi" then left, dy = multiFor(r, spec, shape), -1
    else for _, chip in ipairs(r.multi or {}) do call(chip, "Hide") end end
    moreFor(r, spec, shape)
    call(r.line, "ClearAllPoints")
    call(r.line, "SetPoint", "TOPLEFT", r.b, "TOPLEFT", 12, -shape.lineY)
    call(r.line, "SetPoint", "TOPRIGHT", r.b, "TOPRIGHT", -12, -shape.lineY)
    call(r.line, "SetJustifyV", "TOP")
    call(r.line, "SetWordWrap", spec.tall == true)
  end
  if spec.kind == "info" then
    if not r.value then
      r.value = Sk.text(r.b, "body", C.gold)
      call(r.value, "SetJustifyH", "RIGHT")
      call(r.value, "SetPoint", "TOPRIGHT", r.b, "TOPRIGHT", -12, -9)
    end
    call(r.value, "SetText", spec.text or "")
    call(r.value, "Show")
    left, dy = r.value, 0
  elseif r.value then call(r.value, "Hide") end
  call(r.label, "ClearAllPoints")
  call(r.label, "SetPoint", "TOPLEFT", r.b, "TOPLEFT", 12, -9)
  if left then call(r.label, "SetPoint", "TOPRIGHT", left, "TOPLEFT", -10, dy)
  else call(r.label, "SetPoint", "TOPRIGHT", r.b, "TOPRIGHT", -12, -9) end
end


local function sectionHead(key)
  local h = p.heads[key]
  if h then return h end
  local Sk, C = K(), K().C
  h = {}
  h.title = Sk.text(p.content, "name", C.gold)
  h.sub = Sk.text(p.content, "small", C.dim)
  h.rule = Sk.rect(p.content, C.line, "ARTWORK")
  call(h.rule, "SetHeight", 1)
  p.heads[key] = h
  return h
end

local function scrollBar()
  local v = Set.view
  local track, thumb = p.track, p.thumb
  local need = v.contentH > v.clipH
  call(track, need and "Show" or "Hide")
  call(thumb, need and "Show" or "Hide")
  if not need then return end
  local th = max(24, floor(v.clipH * v.clipH / v.contentH))
  local room = v.clipH - th
  local y = room * (v.off / max(1, v.contentH - v.clipH))
  call(thumb, "ClearAllPoints")
  call(thumb, "SetPoint", "TOPRIGHT", track, "TOPRIGHT", 0, -floor(y))
  call(thumb, "SetSize", Set.BAR_W, th)
end

local function place()
  local v = Set.view
  local body = v.returnOffset and p.creditBody or p.content
  call(body, "ClearAllPoints")
  call(body, "SetPoint", "TOPLEFT", p.clip, "TOPLEFT", 0, v.off)
  call(body, "SetSize", v.contentW, max(1, v.contentH))
  scrollBar()
end

-- sizes from the window, worked out here (nothing is read back but the window's own size)
local function sizes()
  local wf = windowFrame()
  local ww, wh = 1100, 660
  local okW, fw = call(wf, "GetWidth")
  local okH, fh = call(wf, "GetHeight")
  if okW and type(fw) == "number" and fw > 100 then ww = fw end
  if okH and type(fh) == "number" and fh > 100 then wh = fh end
  local pw = min(Set.W, floor(ww - 40))
  return pw, floor(wh - 40)
end

-- (M1-237) Where the panel stands: the middle of the window, as it always has; with the quest column beside the map
-- (the hub) it stands as far left as clears that column, never nearer the window's edge than Set.SIDE_GAP: a switch of
-- "Your quests" flipped here is seen to act at once. -> the offset from the middle (0 or less); Set.view.shift
Set.SIDE_GAP = 8
local function shiftLeft()
  local Hub, Win = owner("Hub"), owner("Window")
  if not (Hub and Win and isFn(Hub.on)) then return 0 end
  local ok, on = try(Hub.on)
  if not (ok and on == true) then return 0 end
  local wf = windowFrame()
  local okW, ww = call(wf, "GetWidth")
  if not (okW and type(ww) == "number" and ww > 100) then return 0 end
  -- the column's rectangle for the window's size NOW (the window's own cut, Win.hubRects: while the window is
  -- changing size its frames follow a moment later, so what was last put on them can be the size before); a shell
  -- without that call: the rectangles last put on the frames
  local R = nil
  local okH, wh = call(wf, "GetHeight")
  if isFn(Win.hubRects) and okH and type(wh) == "number" then
    local okR, r = try(Win.hubRects, ww, wh)
    if okR and isTable(r) then R = r end
  end
  if not R then R = isTable(Win.view) and Win.view.hubRects or nil end
  local side = isTable(R) and R.side or nil
  if not (isTable(side) and type(side.x) == "number" and type(side.w) == "number" and side.w > 0) then return 0 end
  if side.x < ww / 2 then return 0 end              -- a column that is not at the right: nothing to clear
  local pw = sizes()
  local mid = (ww - pw) / 2
  local left = max(Set.SIDE_GAP, min(mid, side.x - Set.SIDE_GAP - pw))
  return min(0, floor(left - mid))
end

local function layout(model)
  local v = Set.view
  local pw, maxH = sizes()
  v.contentW = pw - 2 * Set.PAD - Set.BAR_W - 6
  local y = 0
  v.rows, v.sections = {}, {}
  local seen = {}
  for _, s in ipairs(model) do
    local shownRows = topRows(s.rows)
    local h = sectionHead(s.key)
    if #shownRows == 0 then
      call(h.title, "Hide") call(h.sub, "Hide") call(h.rule, "Hide")
      if h.note then call(h.note, "Hide") end
    else
      call(h.title, "Show")
      call(h.title, "ClearAllPoints")
      call(h.title, "SetPoint", "TOPLEFT", p.content, "TOPLEFT", 2, -y - 8)
      call(h.title, "SetText", s.title)
      local top = y
      y = y + Set.SEC_H
      if s.sub then
        call(h.sub, "Show")
        call(h.sub, "ClearAllPoints")
        call(h.sub, "SetPoint", "TOPLEFT", p.content, "TOPLEFT", 2, -y + 4)
        call(h.sub, "SetPoint", "TOPRIGHT", p.content, "TOPRIGHT", -2, -y + 4)
        call(h.sub, "SetText", s.sub)
        y = y + Set.SUB_H
      else call(h.sub, "Hide") end
      call(h.rule, "Show")
      call(h.rule, "ClearAllPoints")
      call(h.rule, "SetPoint", "TOPLEFT", p.content, "TOPLEFT", 0, -y + 2)
      call(h.rule, "SetPoint", "TOPRIGHT", p.content, "TOPRIGHT", 0, -y + 2)
      y = y + 4
      v.sections[s.key] = { y = top, rows = #shownRows }
      for _, spec in ipairs(shownRows) do
        local r = p.rows[spec.key]
        if not r then r = newRow(p.content) p.rows[spec.key] = r end
        r.section = s.key
        seen[spec.key] = true
        call(r.b, "ClearAllPoints")
        call(r.b, "SetPoint", "TOPLEFT", p.content, "TOPLEFT", 0, -y)
        call(r.b, "SetPoint", "TOPRIGHT", p.content, "TOPRIGHT", 0, -y)
        local rowH = shapeOf(spec).h
        call(r.b, "SetHeight", rowH)
        local cl = level(p.content)
        if cl then call(r.b, "SetFrameLevel", cl + 2) end
        call(r.b, "Show")
        paintRow(r, spec)
        v.rows[spec.key] = { y = y, h = rowH, value = spec.value, text = spec.text, grey = spec.grey, why = spec.why, line = spec.line,
          kind = spec.kind, section = s.key, label = spec.label }
        -- a row drawn inside this one (spec.more): recorded at the row that holds it
        for _, more in ipairs(spec.mores or (spec.more and { spec.more }) or {}) do
          v.rows[more.key] = { y = y, h = rowH, value = more.value, text = more.text, line = more.line, kind = more.kind,
            section = s.key, label = more.label, within = spec.key }
        end
        y = y + rowH + Set.ROW_GAP
      end
      -- (M1-237) a section's note: what its rows do not cover, in quiet words under them (wrapped; its height the
      -- client's own measure, two lines kept where the client answers nothing)
      if s.note then
        if not h.note then
          h.note = K().text(p.content, "small", K().C.faint)
          call(h.note, "SetJustifyV", "TOP")
          call(h.note, "SetWordWrap", true)
        end
        call(h.note, "ClearAllPoints")
        call(h.note, "SetPoint", "TOPLEFT", p.content, "TOPLEFT", 2, -y - 1)
        call(h.note, "SetPoint", "TOPRIGHT", p.content, "TOPRIGHT", -2, -y - 1)
        call(h.note, "SetText", s.note)
        call(h.note, "Show")
        y = y + floor((heightOf("small", s.note, v.contentW - 4) or 28) + 0.5) + 6
      elseif h.note then call(h.note, "Hide") end
      y = y + 8
    end
  end
  for key, r in pairs(p.rows) do if not seen[key] then call(r.b, "Hide") end end
  v.contentH = y
  local h = min(maxH, Set.HEAD_H + y + Set.PAD)
  v.w, v.h = pw, h
  v.clipH = h - Set.HEAD_H - Set.PAD
  call(p.frame, "SetSize", pw, h)
  v.off = max(0, min(v.off or 0, v.contentH - v.clipH))
  place()
end

local function doPaint(sectionKey)
  if not p then return end
  local v = Set.view
  v.paints = v.paints + 1
  call(p.content, v.returnOffset and "Hide" or "Show")
  call(p.back, v.returnOffset and "Show" or "Hide")
  call(p.title, "SetText", v.returnOffset and "Credits" or "Candle settings")
  if v.returnOffset then
    if not p.creditBody then p.creditBody = CreateFrame("Frame", nil, p.clip) end
    call(p.creditBody, "Show")
    v.contentH = NS.Credits.layout(p, v.contentW, call)
    v.off = max(0, min(v.off, v.contentH - v.clipH))
    place()
    return
  end
  if p.creditBody then call(p.creditBody, "Hide") end
  local model = Set.model()
  -- one section only when its rows are the same ones as last time; else everything is laid out again
  if sectionKey and v.sections[sectionKey] then
    for _, s in ipairs(model) do
      if s.key == sectionKey then
        local n, same = 0, true
        local tops = topRows(s.rows)
        for _, r in ipairs(tops) do
          n = n + 1
          if not (p.rows[r.key] and v.rows[r.key]) then same = false
          elseif (r.tall or r.more or r.kind == "multi") and shapeOf(r).h ~= v.rows[r.key].h then same = false end
        end
        if same and n == v.sections[sectionKey].rows then
          for _, r in ipairs(tops) do
            paintRow(p.rows[r.key], r)
            local vr = v.rows[r.key]
            vr.value, vr.text, vr.grey, vr.why, vr.line = r.value, r.text, r.grey, r.why, r.line
            for _, more in ipairs(r.mores or (r.more and { r.more }) or {}) do
              local vm = v.rows[more.key]
              if vm then vm.value, vm.text, vm.line = more.value, more.text, more.line end
            end
          end
          v.lastPaint = sectionKey
          return
        end
      end
    end
  end
  v.lastPaint = "all"
  layout(model)
end

function Set.paint(sectionKey)
  local ok, err = pcall(doPaint, sectionKey)
  if not ok then
    Set.view.err = tostring(err)
    if isFn(NS.caught) then NS.caught("the settings panel", err) end
  end
end

-- y: a number of units from the top, "top" or "foot"
function Set.scroll(y)
  local v = Set.view
  if y == "foot" then y = math.huge elseif y == "top" then y = 0 end
  y = tonumber(y) or 0
  v.off = floor(max(0, min(y, (v.contentH or 0) - (v.clipH or 0))))
  if p then place() end
  return v.off
end

local function made()
  if p then return p end
  if not (isFn(CreateFrame) and isTable(K()) and isFn(K().rect)) then return nil end
  local Sk, C = K(), K().C
  local wf = windowFrame()
  local parent = wf or rawget(_G, "UIParent")
  local f = CreateFrame("Frame", freeName(), parent)
  p = { frame = f, rows = {}, heads = {} }
  call(f, "Hide")
  call(f, "SetSize", Set.W, 400)
  call(f, "EnableMouse", true)
  call(f, "EnableMouseWheel", true)
  local wl = level(wf)
  if wl then call(f, "SetFrameLevel", wl + 500) end
  p.bg = Sk.rect(f, C.panel, "BACKGROUND")
  call(p.bg, "SetAllPoints", f)
  p.bar = Sk.rect(f, C.bar, "BORDER")
  call(p.bar, "SetPoint", "TOPLEFT", f, "TOPLEFT", 1, -1)
  call(p.bar, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -1, -1)
  call(p.bar, "SetHeight", Set.HEAD_H - 8)
  p.edge = Sk.edge(f, C.edge, "OVERLAY")
  p.title = Sk.text(f, "title", C.gold)
  call(p.title, "SetPoint", "TOPLEFT", f, "TOPLEFT", Set.PAD, -10)
  call(p.title, "SetText", "Candle settings")
  p.close = Sk.button(f, "Close", function() Set.close() end)
  Sk.place(p.close, "TOPRIGHT", f, "TOPRIGHT", -Set.PAD + 4, -5)
  p.back = Sk.button(f, "Back", function()
    Set.view.off, Set.view.returnOffset = Set.view.returnOffset or 0, nil
    Set.paint()
  end)
  Sk.place(p.back, "RIGHT", p.close, "LEFT", -8, 0)
  p.clip = CreateFrame("Frame", nil, f)
  call(p.clip, "SetPoint", "TOPLEFT", f, "TOPLEFT", Set.PAD, -Set.HEAD_H)
  call(p.clip, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", -(Set.PAD + Set.BAR_W + 6), Set.PAD)
  call(p.clip, "SetClipsChildren", true)
  p.content = CreateFrame("Frame", nil, p.clip)
  p.track = Sk.rect(f, C.track, "ARTWORK")
  call(p.track, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -Set.PAD + 4, -Set.HEAD_H)
  call(p.track, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", -Set.PAD + 4, Set.PAD)
  call(p.track, "SetWidth", Set.BAR_W)
  p.thumb = Sk.rect(f, C.scroll, "OVERLAY")
  if isFn(f.SetScript) then
    f:SetScript("OnMouseWheel", function(_, d)
      local ok, err = pcall(function() Set.scroll((Set.view.off or 0) - (tonumber(d) or 0) * Set.WHEEL) end)
      if not ok and isFn(NS.caught) then NS.caught("the settings panel's wheel", err) end
    end)
    f:SetScript("OnHide", function()
      if Set.view.shownNow then
        Set.view.shownNow = false
        Set.view.closed = Set.view.closed + 1
      end
      asking = false
      usedPopup = false
    end)
  end
  return p
end

function Set.frames() return p end          -- the built frames (the tests read them)

function Set.shown()
  if not p then return false end
  local ok, s = call(p.frame, "IsShown")
  return ok and s == true
end

-- the popup's own close (a click outside, Escape): the panel is already hidden by the shell
local onDone
local function closedByShell(why)
  usedPopup = false
  if Set.view.shownNow then
    Set.view.shownNow = false
    Set.view.closed = Set.view.closed + 1
  end
  asking = false
  local done = onDone
  onDone = nil
  if done and why == "closed" then done() end
end

-- (M1-237) Where the panel stands, set again: the window's middle, moved left by shiftLeft().
local function stand()
  local wf = windowFrame()
  local v = Set.view
  call(p.frame, "ClearAllPoints")
  v.shift = shiftLeft()
  call(p.frame, "SetPoint", "CENTER", wf or rawget(_G, "UIParent"), "CENTER", v.shift, 0)
end

-- (M1-237) The window changing size under the open panel. A resize does not close the panel, and the usual ways to
-- resize cannot be pressed while it is open: the corner grip and the full-screen button lie under the popup's catcher,
-- so a press there closes the panel first. What is left changes the size with the panel standing: "/candle window
-- full" typed in chat, the screen's own size changing. The panel then takes its size (never taller than the window)
-- and its place (clear of the quest column) for the new window, its scroll kept. Heard by a hook on our own window's
-- frame, made once per frame, the first time the panel opens on it.
local sizeHeard = setmetatable({}, { __mode = "k" })
Set.view.resized = 0
local function hearSize(wf)
  if not isTable(wf) or sizeHeard[wf] or not isFn(wf.HookScript) then return end
  local ok = pcall(wf.HookScript, wf, "OnSizeChanged", function()
    if not (p and Set.shown()) then return end
    local okP, err = try(function()
      Set.paint()                                -- the panel's own size from the window's (layout)
      stand()
      Set.view.resized = Set.view.resized + 1
    end)
    if not okP and isFn(NS.caught) then NS.caught("the settings panel on a resize", err) end
  end)
  if ok then sizeHeard[wf] = true end
end

function Set.open(rowKey, done)
  local Win = owner("Window")
  -- /candle settings with the window closed: the window first (the panel belongs to it)
  if Win and isFn(Win.frame) and isFn(Win.toggle) then
    local f = windowFrame()
    local okS, s = call(f, "IsShown")
    if not (okS and s == true) then try(Win.toggle, true) end
  end
  if not made() then say("the settings panel cannot be made on this client.") return false end
  local f, wf = p.frame, windowFrame()
  local v = Set.view
  v.popup = false
  if Win and isFn(Win.popup) then
    local ok, r = try(Win.popup, f, closedByShell)
    v.popup = ok and r ~= false
    if not ok then v.popupErr = tostring(r) end
  end
  usedPopup = v.popup
  if not v.popup then
    -- a plain child of the window (never a strata of its own), above everything the window holds
    if wf then
      call(f, "SetParent", wf)
      local wl = level(wf)
      if wl then call(f, "SetFrameLevel", wl + 500) end
    end
    local list = rawget(_G, "UISpecialFrames")
    if isTable(list) and rawget(_G, "KoboldsCandleSettings") == f then
      local listed = false
      for _, n in ipairs(list) do if n == Set.NAME then listed = true end end
      if not listed then table.insert(list, Set.NAME) end
      v.escape = "UISpecialFrames"
    end
  end
  v.parent = v.popup and "the window's catcher" or (wf and "Candle's window" or "UIParent")
  stand()
  hearSize(wf)
  v.off, v.returnOffset = 0, nil
  call(f, "Show")
  v.shownNow = true
  v.opened = v.opened + 1
  Set.paint()
  local row = rowKey and v.rows[rowKey]
  if row then Set.scroll(row.y - Set.ROW_GAP) end
  onDone = isFn(done) and done or nil
  return true
end

function Set.close()
  if not p then return false end
  local Win = owner("Window")
  if usedPopup and Win and isFn(Win.popupClose) then
    try(Win.popupClose, p.frame, "closed")      -- only when the panel is still the popup (a later one stays)
  end
  call(p.frame, "Hide")
  closedByShell()
  return true
end

function Set.toggle()
  if Set.shown() then return Set.close() end
  return Set.open()
end

---------------------------------------------------------------------------------------------------------------
-- Repaints when an owner's value changes elsewhere (a command, the Marks menu, combat)
---------------------------------------------------------------------------------------------------------------

local function repaint(section) if not hush and Set.shown() then Set.paint(section) end end
if isFn(NS.on) then
  pcall(NS.on, "PLAYER_REGEN_DISABLED", function() repaint("keys") end)
  pcall(NS.on, "PLAYER_REGEN_ENABLED", function() repaint("keys") end)
  pcall(NS.on, "UPDATE_BINDINGS", function()
    if not Set.shown() then return end
    if not (isFn(NS.after) and NS.after(0.4, function() repaint("keys") end)) then repaint("keys") end
  end)
end
local function hear()
  local WM = owner("WorldMap")
  if WM and isFn(WM.listen) then pcall(WM.listen, function(w) if w == "settings" then repaint() end end) end
  local P = owner("People")
  if P and isFn(P.listen) then pcall(P.listen, function() repaint("cmap") end) end
  local D = owner("HubCardsData")
  if D and isFn(D.onShow) then pcall(D.onShow, function() repaint("cards") end) end
end
if isFn(NS.onStart) then NS.onStart(hear) else pcall(hear) end
if isFn(NS.onReset) then pcall(NS.onReset, function() asking = false repaint() end) end

---------------------------------------------------------------------------------------------------------------
-- /candle settings
---------------------------------------------------------------------------------------------------------------

function Set.command(rest)
  rest = (type(rest) == "string" and rest or ""):lower():match("^%s*(.-)%s*$")
  if rest == "open" then Set.open() return end
  if rest == "close" then Set.close() return end
  if rest == "" then Set.toggle() return end
  say("/candle settings [open | close]: the settings panel.")
end

if isFn(NS.command) then
  NS.command("settings", function(rest) Set.command(rest) end, "settings [open | close]: the settings panel")
end
