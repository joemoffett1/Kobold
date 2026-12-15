-- tests/lua/hub_fade_scenes.lua: the fade while the character moves (owner 2026-12-14; notes/window.md "The fade").
-- The whole window (Scenes.hubWhole, the hub on, the real data) over a busy stand-in "world" of ours drawn behind
-- it (bands and blocks in the game world's sort of colours, a figure where the character would stand), with the
-- character moving (a stand-in GetUnitSpeed) and the fade's ticks run until it settles. Not seen in game: how the
-- game's world reads through 40 % is for the owner to judge in game.
return function(Scenes)
  local function world(pc, o)
    local W, H = o.screen.w, o.screen.h
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("BACKGROUND")
    f:SetAllPoints(UIParent)
    local function rect(x, y, w, h, r, g, b)
      local t = f:CreateTexture(nil, "BACKGROUND")
      t:SetColorTexture(r, g, b, 1)
      t:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
      t:SetSize(w, h)
    end
    rect(0, 0, W, H * 0.45, 0.42, 0.62, 0.86)                      -- sky
    rect(0, H * 0.45, W, H * 0.55, 0.30, 0.46, 0.20)               -- grass
    for i = 0, 11 do                                               -- hills, trees, a road: something to see through
      rect(i * W / 12, H * 0.30 + (i % 3) * 18, W / 14, H * 0.15, 0.20 + (i % 4) * 0.08, 0.32, 0.18)
      rect(i * W / 12 + 20, H * 0.52 + (i % 5) * 30, 26, 80, 0.36, 0.22, 0.10)
      rect(i * W / 12 + 8, H * 0.47 + (i % 5) * 30, 50, 46, 0.12, 0.40 + (i % 3) * 0.06, 0.12)
    end
    rect(W * 0.46, H * 0.45, W * 0.08, H * 0.55, 0.62, 0.52, 0.36) -- the road ahead
    rect(W * 0.49, H * 0.70, 26, 60, 0.75, 0.15, 0.15)              -- the character
    rect(W * 0.49 + 5, H * 0.70 - 22, 16, 22, 0.90, 0.75, 0.60)
  end

  local function faded(pc, o, spec)
    spec = spec or {}
    local after = spec.after
    spec.after = function(NS)
      if after then after(NS) end
      world(pc, o)
      rawset(_G, "GetUnitSpeed", function() return 7 end)
      local Win = NS.Window
      if spec.strength then Win.setFade(true, spec.strength) end
      if spec.even then Win.setFade(nil, nil, false) end
      for _ = 1, 20 do Win.fadeTick(0.05, true) end
    end
    spec.say = function(NS)
      local L = NS.Window.fadeLog
      return ("faded to %.2f (moving read by %s; %s; marks: %s)"):format(NS.Window.fadeAlpha(), tostring(L.how),
        tostring(L.busy), tostring(NS.Window.fadeLift.way))
    end
    return Scenes.hubWhole(pc, o, spec)
  end

  Scenes.add("hub-fade", "the one window faded to the ground (25 %) while the character moves, the arrow and the held quests' marks kept bright, other marks at 60 %, over a busy stand-in world (2026-12-14)", function(pc, o)
    faded(pc, o)
  end)
  Scenes.add("hub-fade-full", "full screen, faded while the character moves, marks kept bright (2026-12-14)", function(pc, o)
    faded(pc, o, { screen = { w = 2140, h = 1200, scale = 1 }, at = { x = 350, y = 150 }, unsized = true,
      after = function(NS) NS.Window.setFull(true) end })
  end)
  Scenes.add("hub-fade-even", "the even fade (/candle fade marks off): the whole window at 25 %, marks and arrow too (2026-12-14)", function(pc, o)
    faded(pc, o, { even = true })
  end)
  Scenes.add("hub-fade-60", "the one window at 60 % (/candle fade 60), for comparison (2026-12-14)", function(pc, o)
    faded(pc, o, { strength = 60 })
  end)
end
