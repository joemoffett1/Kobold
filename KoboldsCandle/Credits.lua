-- Credits in Candle settings. Only this view renders the generated source and contributor list.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Credits = {}
NS.Credits = Credits

-- Settings owns the clip, mouse wheel, Back and Close. Keep the text on a separate child so
-- returning to the controls only needs to restore their previous scroll position.
function Credits.layout(panel, width, call)
  local skin, y = NS.Skin, 6
  local function paragraph(fs, text, gap)
    call(fs, "ClearAllPoints")
    call(fs, "SetPoint", "TOPLEFT", panel.creditBody, "TOPLEFT", 6, -y)
    call(fs, "SetWidth", width - 12)
    call(fs, "SetWordWrap", true)
    call(fs, "SetJustifyV", "TOP")
    call(fs, "SetText", text)
    local ok, h = call(fs, "GetStringHeight")
    -- Keep a little room for rounding and font substitutions on long wrapped paragraphs.
    local measured = ok and tonumber(h) or 20
    local height = math.ceil(measured * 1.15)
    if #text > 65 then height = math.max(height, math.ceil(measured) + 16) end
    call(fs, "SetHeight", height)
    y = y + height + gap
  end
  panel.credits = panel.credits or {}
  for i, pair in ipairs(NS.DB.credits()) do
    local c = panel.credits[i]
    if not c then
      c = { title = skin.text(panel.creditBody, "body", skin.C.gold),
            detail = skin.text(panel.creditBody, "body", skin.C.text) }
      panel.credits[i] = c
    end
    paragraph(c.title, pair[1], 4)
    paragraph(c.detail, pair[2], 18)
  end
  return y
end
