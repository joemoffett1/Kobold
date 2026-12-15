-- tests/lua/hub_dungeon_scenes.lua: a dungeon in the one window (slice S26, ticket M1-077, 2026-12-14; notes/dungeon.md
-- "S26"). The whole window of S11's scenes (Scenes.hubWhole, tests/lua/hub_whole_scenes.lua: the whole addon, the real
-- shipped data, the made-up level 57 Undead) with the map turned to a dungeon or an open raid: the shelf's first tab
-- is Bosses, the boss box over the map is not drawn, each boss mark carries its row's number. One scene with the hub
-- off: the box over the map, as before. The character is not inside: the map is picked (W.setZone). Not seen in game.
-- Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that takes Scenes.
--   python tools/picture.py hub-a-dungeon
return function(Scenes)
  local function isTable(x) return type(x) == "table" end

  -- the map on a dungeon, then the slow work stepped as the frames would
  local function toDungeon(key, extra)
    return function(NS)
      -- the client's file test answers "known" for every painted tile (a stand-in, as bossfloors_mock's), so the
      -- painted floors and their boss marks are drawn
      rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
      rawset(_G, "GetFileIDFromPath", function() return 449591 end)
      NS.Dungeon.artForget()
      NS.Window.setZone(key)
      for _ = 1, 400 do
        local D = NS.HubShelfData
        if not (isTable(D) and type(D.step) == "function" and D.step()) then break end
      end
      if extra then extra(NS) end
    end
  end
  local function said(NS)
    local W, Dg = NS.Window, NS.Dungeon
    local v = Dg.bossView
    local m = NS.HubShelfData.model(W.state, NS.env(), NS.Hub.tab())
    local first = isTable(m) and m.rows and m.rows[1]
    return ("shelf tab %s, %d rows (first %s / %s / %s); box over the map %s; marks %s numbered %s")
      :format(tostring(m and m.tab), m and #m.rows or 0, tostring(first and first.name), tostring(first and first.where),
        tostring(first and first.quests), W.built().bossBox and (W.built().bossBox.frame.shown and "shown" or "hidden") or "not built",
        tostring(v and v.drawn), tostring(v and v.numbered))
  end
  local function scene(pc, o, key, spec)
    spec = spec or {}
    spec.after = toDungeon(key, spec.extra)
    spec.say = said
    return Scenes.hubWhole(pc, o, spec)
  end

  Scenes.add("hub-a-dungeon", "a dungeon in the one window (S26): The Deadmines on the map, the shelf's first tab Bosses (8, numbered as the dungeon page), no box over the map, the marks numbered", function(pc, o)
    scene(pc, o, "m291")
  end)

  Scenes.add("hub-a-dungeon-pick", "The Deadmines with Edwin VanCleef picked on the Bosses tab (S26): the map turns to floor 2, his mark lit, his page at the side", function(pc, o)
    scene(pc, o, "m291", { extra = function(NS)
      local m = NS.HubShelfData.model(NS.Window.state, NS.env(), NS.Hub.tab())
      for _, r in ipairs(m.rows) do if r.name == "Edwin VanCleef" then NS.Hub.select(r) end end
      pc.client.run(0.2)
    end })
  end)

  Scenes.add("hub-a-dungeon-raid", "an open raid in the one window (S26): Onyxia's Lair, Bosses first (one boss)", function(pc, o)
    scene(pc, o, "m248")
  end)

  Scenes.add("hub-a-dungeon-many", "a dungeon with many bosses (S26): Blackrock Depths, 22 rows, the list scrolls", function(pc, o)
    scene(pc, o, "m242")
  end)

  Scenes.add("hub-a-dungeon-min", "The Deadmines at the window's smallest, 940 x 560 (S26): nine tabs on one line, the rest under More", function(pc, o)
    scene(pc, o, "m291", { w = 940, h = 560 })
  end)

  Scenes.add("hub-a-dungeon-wide-font", "The Deadmines with every text measured 50% wider (S26, plan 7.3)", function(pc, o)
    scene(pc, o, "m291", { wide = 1.5 })
  end)

  -- (2026-12-14: nothing of ours on the map) the character INSIDE The Deadmines: Dungeon.lua's caption ("You are
  -- inside ... pick the floor you are on") is said in the strip under the map, with the entrance note, and is not
  -- drawn on the map. The instance is a stand-in of the client's own calls, as tests/lua/dungeon_mock.lua's.
  local function inside(NS, pc)
    rawset(_G, "IsInInstance", function() return true, "party" end)
    rawset(_G, "GetInstanceInfo", function() return "Deadmines", "party", 1, "Normal", 5, 0, false, 36, 5, nil end)
    NS.Dungeon.artForget()
    NS.Window.layerDirty(NS.Dungeon.LAYER)
    NS.Window.paint()
    pc.client.run(0.3)
  end
  local function captionSaid(NS)
    local slot = NS.Window.built().hub.slots.mapTools
    local t = slot and slot.frame and NS.HubMapTools.parts(slot.frame)
    if t then NS.HubMapTools.refresh(t) end
    return "; the caption: " .. tostring(NS.Dungeon.shown):gsub("\n", " / ") .. "; on the map " .. tostring(NS.Dungeon.captionOnMap)
      .. "; the strip's notes: " .. tostring(t and t.noteText)
  end
  Scenes.add("hub-a-dungeon-inside", "INSIDE The Deadmines at the default size (1440 x 966): the dungeon's caption is in the strip under the map with the entrance note, nothing of it on the map (2026-12-14)", function(pc, o)
    local NS = scene(pc, o, "m291", { screen = { w = 2140, h = 1200, scale = 1 }, at = { x = 350, y = 150 }, unsized = true,
      extra = function(NS2) inside(NS2, pc) end })
    o.note = o.note .. captionSaid(NS)
  end)
  Scenes.add("hub-a-dungeon-inside-740", "INSIDE The Deadmines at 1200 x 740: the caption and the entrance note do not fit the strip whole: one line, cut by the game, whole in its tooltip; nothing on the map (2026-12-14)", function(pc, o)
    local NS = scene(pc, o, "m291", { extra = function(NS2) inside(NS2, pc) end })
    o.note = o.note .. captionSaid(NS) .. "; the note is cut on purpose"
  end)

  Scenes.add("hub-dungeon-off", "The Deadmines with the hub OFF (S26): today's window, the boss box over the map, no number on a mark", function(pc, o)
    scene(pc, o, "m291", { extra = function(NS)
      NS.Hub.set(false)
      pc.client.run(0.2)
    end })
  end)
end
