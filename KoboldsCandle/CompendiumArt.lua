-- Shared cast preview. The only source is cast-403, converted by tools/prepare_cast.py.
-- Pool one per preview area. The selected spell owns its tooltip, icon and rank.
KoboldsCandleNS = KoboldsCandleNS or {}
local Art = {}
KoboldsCandleNS.CompendiumArt = Art

local function call(obj, key, ...)
  local fn = obj and obj[key]
  if type(fn) == "function" then
    local ok, result = pcall(fn, obj, ...)
    if ok then return result end
  end
end

local function load(tex)
  if type(tex.SetTexture) ~= "function" then return false end
  local ok, result = pcall(tex.SetTexture, tex,
    "Interface\\AddOns\\KoboldsCandle\\Art\\Compendium\\LightningBolt.tga")
  return ok and result ~= false
end

function Art.preview(parent)
  if not parent or type(CreateFrame) ~= "function" then return end
  local ok, f = pcall(CreateFrame, "Button", nil, parent)
  if not ok or not f then return end
  call(f, "SetAllPoints", parent)
  local tex = call(f, "CreateTexture", nil, "ARTWORK")
  if not tex then return end
  local playable = load(tex)
  local ratio = playable and 400 / 164 or 1
  local caption
  local function fit()
    local w, h = call(f, "GetWidth"), call(f, "GetHeight")
    if w and h and w > 0 and h > 0 then
      local height = math.min(w / ratio, h)
      call(tex, "SetSize", height * ratio, height)
      if caption then call(caption, w >= 300 and "Show" or "Hide") end
    end
  end
  call(tex, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  call(f, "SetScript", "OnSizeChanged", fit)
  fit()
  if not playable then
    call(f, "EnableMouse", false)
    call(tex, "SetTexture", "Interface\\Icons\\Spell_Nature_Lightning")
    return f
  end

  local skin = KoboldsCandleNS.Skin
  local control
  if skin and skin.text then
    local bar = f:CreateTexture(nil, "OVERLAY")
    bar:SetColorTexture(0.035, 0.025, 0.02, 0.78)
    bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    bar:SetHeight(21)
    control = skin.text(f, "small", {1, .9, .7}, "OVERLAY")
    control:SetPoint("LEFT", bar, "LEFT", 9, 0)
    caption = skin.text(f, "small", {.83, .74, .61}, "OVERLAY")
    caption:SetPoint("RIGHT", bar, "RIGHT", -9, 0)
    caption:SetText("ILLUSTRATED PREVIEW")
    fit()
  end
  local elapsed, last, paused = 0, -1, false
  local function label()
    if control then
      control:SetText(string.format("%s    0:0%d / 0:04", paused and "Play" or "Pause", math.floor(last / 15)))
    end
  end
  local function tick(_, dt)
    elapsed = (elapsed + dt) % 4
    local i = math.floor(elapsed * 15 + 0.000001) % 60
    if i == last then return end
    local second = math.floor(last / 15)
    last = i
    if second ~= math.floor(i / 15) then label() end
    local x, y = (i % 5) * 408 + 4, math.floor(i / 5) * 170 + 2
    call(tex, "SetTexCoord", x / 2048, (x + 400) / 2048, y / 2048, (y + 164) / 2048)
  end
  local function begin()
    tick(f, 0)
    if not paused then call(f, "SetScript", "OnUpdate", tick) end
  end
  call(f, "SetScript", "OnClick", function()
    paused = not paused
    if paused then call(f, "SetScript", "OnUpdate", nil) else begin() end
    label()
  end)
  call(f, "SetScript", "OnShow", begin)
  call(f, "SetScript", "OnHide", function() call(f, "SetScript", "OnUpdate", nil) end)
  if call(f, "IsVisible") ~= false then begin() end
  return f
end

return Art
