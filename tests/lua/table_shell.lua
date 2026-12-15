-- A stand-in of the window's shell for TableView's test and pictures (wave C: SHELL builds the real one in
-- Window.lua; it is not in this copy). It plays the contracts of notes/wave-c-d-plan.md 3.1 and _agents/c/RULES.md:
--   NS.Window.registerView{ key, title, order, build, layout, paint, onShow, onHide }   a view is registered (the
--                                    shell's name for it since 2026-11-21: NS.Window.view is the table of what it drew)
--   NS.Window.state:setView(key), NS.Window.toggle(true)   recorded (shell.calls.setView, .toggle)
--   NS.Window.openQuest(id)          the quest box beside the view (a Panel of its own, 384 wide; the view gets narrower)
--   NS.Window.popup(frame, onClose) / NS.Window.popupClose()   the popup made a child of a full-screen catcher
-- NS.Window becomes a proxy over the real Window table (reads and writes pass through), so Window.lua's own table is
-- never changed. Nothing here is the real shell's layout: a bar of 46, the body, a status line of 22.
--   local shell = dofile("tests/lua/table_shell.lua")(NS, { w = 1100, h = 660, parent = UIParent })
--   shell.show("all") -> frame, shell.openQuest(id), shell.window, shell.body, shell.calls, shell.defs
return function(NS, opts)
  opts = opts or {}
  local K, C = NS.Skin, NS.Skin.C
  local S = { defs = {}, calls = { view = 0, openQuest = {}, popup = 0, popupClose = 0 }, W = opts.w or 1100, H = opts.h or 660 }
  local BAR, STATUS, SIDE = 46, 22, NS.Panel.SIZE.side
  local real = NS.Window
  local proxy = {}
  function proxy.registerView(def)
    S.calls.view = S.calls.view + 1
    assert(type(def) == "table" and def.key, "a view needs a key")
    S.defs[def.key] = def
  end
  function proxy.openQuest(id)
    S.calls.openQuest[#S.calls.openQuest + 1] = id
    if opts.failOpen then error("the stand-in shell refuses to open " .. tostring(id)) end
    S.openQuest(id)
  end
  function proxy.popup(frame, onClose)
    S.calls.popup = S.calls.popup + 1
    if S.popupOn then S.popupClose() end
    local cat = S.catcher
    if not cat then
      cat = CreateFrame("Button", nil, UIParent)
      cat:SetAllPoints(UIParent)
      cat:SetFrameStrata("DIALOG")
      cat:EnableMouse(true)
      cat:SetScript("OnClick", function() proxy.popupClose() end)
      S.catcher = cat
    end
    if type(real) == "table" and type(real.adoptPopup) == "function" then real.adoptPopup(frame, cat, S.window)
    else frame:SetParent(cat) end
    cat:Show()
    frame:Show()
    S.popupOn = { frame = frame, onClose = onClose }
    return true
  end
  function proxy.popupClose()
    S.calls.popupClose = S.calls.popupClose + 1
    local p = S.popupOn
    S.popupOn = nil
    if S.catcher then S.catcher:Hide() end
    if p then
      p.frame:Hide()
      if type(p.onClose) == "function" then p.onClose() end
    end
  end
  S.popupClose = proxy.popupClose
  S.calls.setView, S.calls.toggle = {}, {}
  proxy.state = { setView = function(_, key) S.calls.setView[#S.calls.setView + 1] = key end }
  function proxy.toggle(on) S.calls.toggle[#S.calls.toggle + 1] = on end
  NS.Window = setmetatable(proxy, { __index = real, __newindex = real })

  local win = CreateFrame("Frame", opts.name or "KoboldsCandleTableShell", opts.parent or UIParent)
  S.window = win
  win:SetSize(S.W, S.H)
  win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  K.rect(win, C.panel, "BACKGROUND"):SetAllPoints(win)
  K.edge(win, C.edge)
  local bar = CreateFrame("Frame", nil, win)
  bar:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -1)
  bar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -1, -1)
  bar:SetHeight(BAR)
  K.rect(bar, C.bar, "BACKGROUND"):SetAllPoints(bar)
  local title = K.text(bar, "title", C.gold)
  title:SetPoint("LEFT", bar, "LEFT", 14, 0)
  title:SetText("Kobold's Candle")
  local zoneChip = K.chip(bar, "Zone: Undercity", function() end)
  K.place(zoneChip, "LEFT", title, "RIGHT", 24, 0)
  local allChip = K.chip(bar, "All quests", function() end)
  local zs = K.state[zoneChip]
  K.place(allChip, "LEFT", zs.fs, "RIGHT", 22, 0)
  K.setOn(allChip, true)
  S.chips = { zone = zoneChip, all = allChip }
  local status = K.text(win, "status", C.dim)
  status:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, 5)
  status:SetText("Tallowby, level 36 Undead Paladin  \194\183  stand-in shell (SHELL builds the real one)")
  local body = CreateFrame("Frame", nil, win)
  body:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -(BAR + 1))
  body:SetSize(S.W - 2, S.H - BAR - STATUS - 2)
  S.body, S.bodyW, S.bodyH = body, S.W - 2, S.H - BAR - STATUS - 2

  local function viewW() return S.box and (S.bodyW - SIDE - 1) or S.bodyW end
  function S.show(key)
    local def = S.defs[key]
    assert(def, "no view " .. tostring(key))
    if not S.frames then S.frames = {} end
    local f = S.frames[key]
    if not f then
      f = def.build(body)
      S.frames[key] = f
      f:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    end
    S.current = key
    def.layout(f, viewW(), S.bodyH)
    f:Show()
    def.onShow(f)
    def.paint(f, nil, NS.Panel.env())
    return f
  end
  function S.hide(key)
    local def, f = S.defs[key], S.frames and S.frames[key]
    if def and f then f:Hide(); def.onHide(f) end
  end
  function S.openQuest(id)
    if not S.box then
      local box = CreateFrame("Frame", nil, body)
      box:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
      box:SetSize(SIDE, S.bodyH)
      K.rect(box, C.panel, "BACKGROUND"):SetAllPoints(box)
      S.box = box
      S.state = NS.State.new()
      S.panel = NS.Panel.create(box, { state = S.state, search = false })
      S.panel.frame:SetAllPoints(box)
      S.panel:Layout(SIDE, S.bodyH)
      local def, f = S.defs[S.current or ""], S.frames and S.frames[S.current or ""]
      if def and f then def.layout(f, viewW(), S.bodyH) end
    end
    S.state:openQuest(id)
  end
  return S
end
