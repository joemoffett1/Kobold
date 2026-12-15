-- Stand-in widgets shared by the Lua tests (ledger_mock, extras_mock, ui_test).
--   local widget = dofile("tests/lua/widgets.lua")(frames)
--   widget(kind, name, parent, template) -> a table that remembers text, scripts, visibility, size, value, checked
--   and enabled state. Every OTHER key answers with a no-op function, and most getters return nil, exactly the
--   traps the real code must survive: a template child such as f.Inset is a function here, never a table.
return function(frames)
  local widget
  local function noop() end
  local methods = {
    SetText = function(self, s) self.text = s end, GetText = function(self) return self.text end,
    SetScript = function(self, k, fn) self.scripts[k] = fn end, GetScript = function(self, k) return self.scripts[k] end,
    HookScript = function(self, k, fn)
      local old = self.scripts[k]
      self.scripts[k] = old and function(...) old(...) fn(...) end or fn
    end,
    Show = function(self)
      local was = self.shown
      self.shown = true
      if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end,
    Hide = function(self)   -- like the game: OnHide runs when a shown widget is hidden
      local was = self.shown
      self.shown = false
      if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end,
    IsShown = function(self) return self.shown end,
    SetShown = function(self, v) if v then self:Show() else self:Hide() end end,
    SetSize = function(self, w, h) self.width, self.height = w, h or self.height end,
    SetWidth = function(self, w) self.width = w end, GetWidth = function(self) return self.width end,
    SetHeight = function(self, h) self.height = h end, GetHeight = function(self) return self.height end,
    RegisterEvent = function(self, e) self.events[e] = true end, UnregisterEvent = function(self, e) self.events[e] = nil end,
    GetName = function(self) return self.name end, GetParent = function(self) return self.parent end,
    CreateFontString = function(self) return widget("FontString", nil, self) end,
    CreateTexture = function(self) return widget("Texture", nil, self) end,
    SetTexture = function(self, t) self.texture = t end, GetTexture = function(self) return self.texture end,
    SetPoint = function(self, ...) self.point = { ... } end,
    SetFrameLevel = function(self, l) self.frameLevel = l end,     -- kept for the tests; GetFrameLevel: see below
    AddLine = function(self, s) self.lines = self.lines or {} self.lines[#self.lines + 1] = s end,
    AddDoubleLine = function(self, a, b) self.lines = self.lines or {} self.lines[#self.lines + 1] = tostring(a) .. " " .. tostring(b) end,
    SetOwner = function(self) self.lines = {} end,
    SetMinMaxValues = function(self, a, b) self.min, self.max = a, b end,
    GetMinMaxValues = function(self) return self.min, self.max end,
    SetValue = function(self, v)   -- like the game: the script runs only when the value changes
      local was = self.value
      self.value = v
      if was ~= v and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
    end,
    GetValue = function(self) return self.value end,
    SetChecked = function(self, v) self.checked = v and true or false end, GetChecked = function(self) return self.checked end,
    Enable = function(self) self.enabled = true end, Disable = function(self) self.enabled = false end,
    SetEnabled = function(self, v) self.enabled = v and true or false end, IsEnabled = function(self) return self.enabled end,
    Click = function(self, button) if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end end,
    GetLeft = function() return 100 end, GetTop = function() return 500 end,
    -- Added 2026-11-19 (the map review's fixes), OFF unless a test sets the global KC_WIDGET_LEVELS = true before
    -- the frames are used: then GetFrameLevel answers the level set (else the parent's) and SetScale / GetScale
    -- remember the frame's own scale. Without the switch they answer nothing, as the no-op did.
    GetFrameLevel = function(self)
      if rawget(_G, "KC_WIDGET_LEVELS") ~= true then return nil end
      if type(self.frameLevel) == "number" then return self.frameLevel end
      local p = self.parent
      local fn = type(p) == "table" and p.GetFrameLevel or nil
      if type(fn) == "function" then
        local ok, v = pcall(fn, p)
        if ok and type(v) == "number" then return v end
      end
      return nil
    end,
    SetScale = function(self, v) if rawget(_G, "KC_WIDGET_LEVELS") == true then self.scale = v end end,
    GetScale = function(self) if rawget(_G, "KC_WIDGET_LEVELS") == true then return self.scale or 1 end end,
  }
  function widget(kind, name, parent, template)
    local w = { kind = kind, name = name, parent = parent, template = template, scripts = {}, events = {}, shown = true, text = "",
      width = 0, height = 0, enabled = true }
    return setmetatable(w, { __index = function(_, k) return methods[k] or noop end })
  end
  return widget
end
