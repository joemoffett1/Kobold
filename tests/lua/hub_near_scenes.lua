-- tests/lua/hub_near_scenes.lua: the neighbouring zones' marks on Candle's map (owner, 2026-12-14; Marks.nearJob,
-- notes/neighbours.md). Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that
-- takes Scenes.
--   python tools/picture.py hub-near          (and hub-near-off, hub-near-old, hub-near-dim, hub-near-tirisfal; the
--   hover's lines: neighbours_mock.lua,
--   the picture tool does not draw the game's tooltip)
-- The window with the hub on at the mock-up's place on a 1360 x 880 screen; a Horde character of level 34 in Alterac
-- Mountains holding two Hillsbrad Foothills quests and one Western Plaguelands quest, all tracked, whose objectives the
-- data puts in the parts of those zones that Alterac's picture shows. Not seen in game.
return function(Scenes)
  local TRACKED = { [556] = true, [552] = true, [5098] = true }
  local function boot(pc, o, hub, at)
    o.screen = Scenes.HUB_SCREEN
    local NS = Scenes.boot(pc, o, function(S)
      S.player.side, S.player.race, S.player.raceFile, S.player.level = "Horde", "Undead", "Scourge", 34
      S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
      S.maps[1416] = { name = "Alterac Mountains", mapType = 3, parent = 1415 }
      S.maps[1420] = { name = "Tirisfal Glades", mapType = 3, parent = 1415 }
      S.map, S.pos, S.zoneText, S.subZoneText = 1416, { 0.40, 0.55 }, "Alterac Mountains", ""
      if at == 1420 then S.map, S.pos, S.zoneText = 1420, { 0.60, 0.60 }, "Tirisfal Glades" end
      S.log = {
        { header = true, title = "Hillsbrad Foothills" },
        { id = 556, title = "Stone Tokens", level = 33 },
        { id = 552, title = "Helcular's Revenge", level = 33 },
        { header = true, title = "Western Plaguelands" },
        { id = 5098, title = "All Along the Watchtowers", level = 56 },
      }
      S.quests[556] = { title = "Stone Tokens", level = 33 }
      S.quests[552] = { title = "Helcular's Revenge", level = 33 }
      S.quests[5098] = { title = "All Along the Watchtowers", level = 56 }
    end)
    -- the game's tracked state (the tracked rule: a held quest's places show while it is tracked)
    C_QuestLog.GetQuestWatchType = function(id) return TRACKED[id] and 0 or nil end
    pc.client.fire("QUEST_LOG_UPDATE")
    if hub ~= false then NS.Hub.set(true) end
    pc.client.slash("look")
    local f = NS.Window.frame()
    if f then
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", Scenes.HUB_AT.x, -Scenes.HUB_AT.y)
    end
    o.window = f
    pc.client.tick(0.3)
    -- the neighbours' job: one neighbour a frame (PC.settle runs every shown frame's OnUpdate once)
    for _ = 1, 40 do if pc.settle then pc.settle(0.02) end end
    return NS
  end

  local function note(NS, o, how)
    local n = NS.Window.view.near
    local by = {}
    for _, s in ipairs(n and n.spots or {}) do by[s.zoneName] = (by[s.zoneName] or 0) + 1 end
    local parts = {}
    for k, v in pairs(by) do parts[#parts + 1] = k .. " " .. v end
    table.sort(parts)
    o.note = how .. "; switch " .. tostring(NS.WorldMap.nearZones()) .. "; job " .. tostring(n and n.done) .. "; drawn "
      .. tostring(n and n.drawn) .. " (spots: " .. table.concat(parts, ", ") .. "; givers " .. tostring(n and #n.givers)
      .. "); cut " .. tostring(n and n.cut) .. "; own spots " .. tostring(#(NS.Window.view.places or {}))
      .. "; own givers " .. tostring(#(NS.Window.view.markers or {})) .. "; look " .. tostring(NS.Window.NEAR_LOOK)
  end

  Scenes.add("hub-near", "Alterac Mountains with Neighbouring zones on: the objective spots of the Hillsbrad and Western Plaguelands quests and the givers of the zones around, where they fall inside Alterac's picture, drawn at 70% in a thin dark ring, under Alterac's own", function(pc, o)
    local NS = boot(pc, o)
    note(NS, o, "hub on")
  end)

  Scenes.add("hub-near-off", "Alterac Mountains with Neighbouring zones switched off in the Marks menu: only Alterac's own marks", function(pc, o)
    local NS = boot(pc, o)
    NS.WorldMap.setNearZones(false)
    pc.client.tick(0.1)
    note(NS, o, "hub on, switched off")
  end)

  Scenes.add("hub-near-dim", "The same map with the other look tried (plain 55%, no ring): kept for the comparison", function(pc, o)
    local NS = boot(pc, o)
    NS.Window.NEAR_LOOK = "dim"
    NS.Window.forgetMarks()
    NS.Window.paint()
    for _ = 1, 5 do if pc.settle then pc.settle(0.02) end end
    note(NS, o, "hub on, look dim")
  end)

  Scenes.add("hub-near-tirisfal", "Tirisfal Glades: Undercity is a city (no map reveal pieces in the data), so none of its people are drawn; the outdoor zones around are", function(pc, o)
    local NS = boot(pc, o, true, 1420)
    local n = NS.Window.view.near
    local city = 0
    for _, g in ipairs(n and n.givers or {}) do if g.zoneName == "Undercity" then city = city + 1 end end
    note(NS, o, "hub on, Tirisfal; neighbours " .. table.concat(n and n.zones or {}, ", ") .. "; Undercity people " .. city)
  end)

  Scenes.add("hub-near-old", "Alterac Mountains with the hub off (the window as used today): the same marks across the border", function(pc, o)
    local NS = boot(pc, o, false)
    note(NS, o, "hub off")
  end)
end
