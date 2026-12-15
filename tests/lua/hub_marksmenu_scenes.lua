-- tests/lua/hub_marksmenu_scenes.lua: the picture scenes of slice S24 of the one-window plan (ticket M1-075,
-- 2026-12-14; notes/hub-marks-menu.md): the Marks menu with every switch of what Candle's map shows, people and
-- places too. Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that takes Scenes.
--   python tools/picture.py hub-marks-menu
-- The window with the hub on at the mock-up's place, 80, 60 on a 1360 x 880 screen; Tirisfal Glades. The mock-up has
-- no picture of this menu (build plan, section 7: "not in the mock-up"). Not seen in game.
return function(Scenes)
  local function boot(pc, o, size)
    o.screen = Scenes.HUB_SCREEN
    local NS = Scenes.boot(pc, o, function(S)
      S.player.level = 8
      S.map, S.pos, S.zoneText, S.subZoneText = 1420, { 0.55, 0.62 }, "Tirisfal Glades", "Brill"
      S.log = { { header = true, title = "Tirisfal Glades" }, { id = 365, title = "Fields of Grief", level = 7 },
        { id = 381, title = "The Scarlet Crusade", level = 4 }, { id = 404, title = "A Putrid Task", level = 6 } }
    end)
    if size then NS.settings().candleWin = { w = size.w, h = size.h } end
    NS.Hub.set(true)
    pc.client.slash("look")
    local f = NS.Window.frame()
    if f and not size then
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", Scenes.HUB_AT.x, -Scenes.HUB_AT.y)
    end
    o.window = f
    pc.client.tick(0.3)
    return NS
  end

  -- the hub's own Marks button pressed (HubMapTools), so the menu hangs from it as in game
  local function openMenu(NS)
    local h = NS.Window.hubHolder and NS.Window.hubHolder("mapTools")
    if not h then return "no mapTools holder" end
    for _, k in ipairs({ h:GetChildren() }) do
      local t = NS.HubMapTools.parts(k)
      if t then NS.HubMapTools.pressMarks(t) return "pressed the hub's Marks button" end
    end
    return "no map tools built"
  end

  local function note(NS, o, how, extra)
    local m = NS.Window.built() and NS.Window.built().marksMenu
    local keys = {}
    for _, it in ipairs(m and m.items or {}) do keys[#keys + 1] = it.key end
    local fr, kind = NS.Window.popupShown()
    o.note = how .. "; popup " .. tostring(kind) .. (fr and " open" or " not open") .. "; " .. #keys .. " rows in "
      .. tostring(m and m.cols) .. " column(s): " .. table.concat(keys, ", ") .. "; window " .. tostring(NS.Window.view.w)
      .. " x " .. tostring(NS.Window.view.h) .. (extra and ("; " .. extra) or "")
  end

  Scenes.add("hub-marks-menu", "the Marks menu open from the hub's Marks button: the six quest layers, then People and places with its four layers under it (party and raid members, spirit healers, flight masters, towns and dungeon entrances), then the game's map switch, the detailed map's two and the dungeon bosses; one menu, the same as the Settings rows (S24)", function(pc, o)
    local NS = boot(pc, o)
    note(NS, o, openMenu(NS))
  end)

  Scenes.add("hub-marks-menu-off", "the Marks menu with Flight masters switched off and then People and places off: the four layers under it drawn grey (S24)", function(pc, o)
    local NS = boot(pc, o)
    NS.People.setLayer("flight", false)
    NS.People.setOn(false)
    note(NS, o, openMenu(NS), "flight off, people and places off")
  end)

  Scenes.add("hub-marks-menu-min", "the Marks menu at the window's smallest size (940 x 560): the whole menu inside the window, one column (S24)", function(pc, o)
    local Z = { w = 940, h = 560 }
    local NS = boot(pc, o, Z)
    note(NS, o, openMenu(NS), "smallest window")
  end)

  Scenes.add("hub-marks-menu-wide-font", "the Marks menu with every text measured 50% wider (the owner's wider face, plan 7.3): each label stays on one line in its row (S24)", function(pc, o)
    for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * 1.5 end
    local NS = boot(pc, o)
    note(NS, o, openMenu(NS), "wide font")
  end)
end
