-- tests/lua/hub_suggest_scenes.lua: the suggestions under the hub's search box (slice S14, ticket M1-073, 2026-12-14;
-- notes/hub-suggest.md). The whole window of hub_whole_scenes.lua (Scenes.hubWhole: the real data, hub on, the
-- mock-up's size and place) with letters typed in the box. No mock-up picture of the open list exists: compare with
-- hub-a-spec.md part 5 and acceptance line 58 (the plan's 7.2). Loaded by Scenes.loadHub; this chunk returns a
-- function that takes Scenes.
--   python tools/picture.py hub-suggest
-- The picture tool's edit box never has the keyboard (HasFocus answers false): the scene says it has, as the player's
-- click would, and types through the box's own OnTextChanged with userInput true. Not seen in game.
return function(Scenes)
  local function typed(text)
    return function(NS)
      local B = NS.HubBar.built()
      local box = B and B.box
      if not box then return end
      box.HasFocus = function() return true end         -- the player clicked the box
      box:SetText(text)
      local fn = box:GetScript("OnTextChanged")
      if fn then fn(box, true) end
      NS.HubSuggest.settle()
    end
  end
  local function say(NS)
    local v = NS.HubSuggest.view
    local parts = {}
    for _, l in ipairs(v.lines or {}) do
      parts[#parts + 1] = l.kind == "head" and (l.title .. " " .. l.n) or l.kind
    end
    return ("suggestions for \"%s\": shown %s, %s x %s, lines: %s"):format(tostring(v.text), tostring(NS.HubSuggest.shown()),
      tostring(v.width), tostring(v.height), table.concat(parts, ", "))
  end
  local function whole(pc, o, spec)
    spec.say = say
    return Scenes.hubWhole(pc, o, spec)
  end

  Scenes.add("hub-suggest", "S14: \"scar\" typed in the hub's search box over the whole window: a few of each kind, each kind with its count, then \"All results\"", function(pc, o)
    whole(pc, o, { after = typed("scar") })
  end)
  Scenes.add("hub-suggest-none", "S14: a text that matches nothing: one line", function(pc, o)
    whole(pc, o, { after = typed("qzxjv") })
  end)
  Scenes.add("hub-suggest-min", "S14: \"scar\" typed at the window's smallest size, 940 x 560: the list fits", function(pc, o)
    whole(pc, o, { w = 940, h = 560, after = typed("scar") })
  end)
  Scenes.add("hub-suggest-wide-font", "S14: \"scar\" with every text measured 50% wider (the owner's wider face)", function(pc, o)
    whole(pc, o, { wide = 1.5, after = typed("scar") })
  end)
end
