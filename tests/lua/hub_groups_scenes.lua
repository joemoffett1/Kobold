-- tests/lua/hub_groups_scenes.lua: crowded quests folded into one row on the shelf (ticket M1-094, 2026-12-15;
-- notes/hub-groups.md). Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub). The REAL shelf and its REAL data on
-- the SHIPPED data, as hub_shelf_scenes' status scenes do. Targets: docs/work/kobolds-compendium/prototype/tools/shots/
-- groups_B_books_folded.png, groups_B_books_open.png, groups_A_cloth_folded.png, groups_A_cloth_open.png.
-- MADE UP for the pictures (said in each scene's note): the character's level, the books marked handed in (env.done)
-- and where the character stands (env.spot). Nothing here has been seen in game.
return function(Scenes)
  local function groups(pc, o, zone, want)
    o.screen = Scenes.HUB_SCREEN
    if want.wide then for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * want.wide end end
    local NS = Scenes.boot(pc, o, function(S)
      if want.level then S.player.level = want.level end
      if want.side == "A" then
        S.player.side, S.player.race, S.player.raceFile, S.player.raceID = "Alliance", "Human", "Human", 1
      end
    end)
    -- HubGroups.lua until the .toc names it (the merger adds the line)
    if not NS.HubGroups then dofile(o.dir .. "/HubGroups.lua") end
    local D, G = NS.HubShelfData, NS.HubGroups
    D.STATUS_AS = "chips"
    D.forget()
    D.resetTabs()
    D.setQuestView(want.view or "take")
    G.reset()
    G.forget()
    for _, key in ipairs(want.open or {}) do G.setOpen(want.view or "take", key, true) end
    local base = NS.env()
    local env = {}
    for k, v in pairs(base) do env[k] = v end
    env.done, env.doneSrc = {}, "game"
    local nDone = 0
    for _, id in ipairs(want.done or {}) do env.done[id] = true nDone = nDone + 1 end
    if want.spot then
      local s = want.spot
      env.spot = function() return s[1], s[2], s[3] end
    else
      env.spot = function() return nil end
    end
    if want.bags then env.itemCount = function(id) return want.bags[id] end else env.itemCount = function() return nil end end
    local box = Scenes.hubBox(NS, "shelf", "KoboldsCandleHubGroupsScene")
    local w, h = want.w or 738, want.h or 246
    box:SetSize(w, h)
    local st = { zone = zone, open = false }
    function st:openQuest(id) self.sel, self.open = id, true end
    function st:back() self.open = false end
    local frame
    local host = { state = st, env = function() return env end, view = function() return "zone" end,
      dirty = function(key) if key == "shelf" and frame then NS.HubShelf.paint(frame) end end }
    NS.Hub.host(host)
    NS.Hub.setTab("take")
    D.model(st, env, "take")
    local n = 0
    while n < 20000 and D.step() do n = n + 1 end
    frame = NS.HubShelf.build(box, host)
    NS.HubShelf.layout(frame, w, h)
    NS.HubShelf.paint(frame)
    local v = NS.HubShelf.view(frame)
    -- (review H2) a book's "show" pressed: the map (a stand-in here) goes to its zone, the shelf keeps the books
    if want.showBook then
      NS.Hub.showOnMap = function(t) st.zone = t.zone return true end
      for _, r in ipairs(v.list and v.list.rows or {}) do
        if r.wide == "line" and type(r.place) == "table" then NS.HubShelf.press(frame, r) break end
      end
      NS.HubShelf.paint(frame)
      v = NS.HubShelf.view(frame)
    end
    local L = v.list
    -- scrolled to the first group's head
    if L then
      for i, r in ipairs(L.rows or {}) do
        if r.wide == "head" then L:ScrollTo(math.max(0, i - 1 - (want.above or 1))) break end
      end
    end
    o.window = box
    local tabs = {}
    for _, t in ipairs(v.tabs) do tabs[#tabs + 1] = tostring(t.text) end
    local chips = {}
    for _, c in ipairs(v.chips or {}) do chips[#chips + 1] = c.text end
    o.note = ("box %d x %d; level %s; %d made-up hand-ins; stands at %s; tabs: %s; chips: %s; rows %s")
      :format(w, h, tostring(want.level or 36), nDone, want.spot and table.concat(want.spot, ", ") or "not known",
        table.concat(tabs, " | "), table.concat(chips, " | "), tostring(L and L.view.total))
    return NS, frame, v
  end

  -- Undercity's books: seven of Owen Thadd's marked handed in (made up), the character standing in the Magic Quarter
  local BOOKS_DONE = { 78124, 78127, 78142, 78143, 78145, 79535, 78149 }
  local UC = { 1458, 70, 36 }
  local SIZES = { { "", 738, 246, "738 x 246 (the default window)" }, { "-small", 528, 180, "528 x 180 (the smallest window)" } }
  for _, sz in ipairs(SIZES) do
    Scenes.add("hub-groups-uc-books" .. sz[1], "Undercity, \"Can take\", " .. sz[4] .. ": the books folded into ONE row (design B): \"Books 7 of 38 handed in\", the bar, the next reward, and the three nearest books always under it (zone, spot, level, yards from where the character stands). Made up: level 36, 7 books handed in, the character in the Magic Quarter", function(pc, o)
      groups(pc, o, "m1458", { done = BOOKS_DONE, spot = UC, w = sz[2], h = sz[3] })
    end)
    Scenes.add("hub-groups-uc-books-open" .. sz[1], "Undercity, " .. sz[4] .. ": the books opened by a press: every book left, nearest first, this continent before the other", function(pc, o)
      groups(pc, o, "m1458", { done = BOOKS_DONE, spot = UC, open = { "books" }, w = sz[2], h = sz[3] })
    end)
    Scenes.add("hub-groups-og-cloth" .. sz[1], "Orgrimmar at level 55, " .. sz[4] .. ": the cloth hand-ins folded into one row \"Cloth hand-ins (6)\" (design A), who gives them and where", function(pc, o)
      groups(pc, o, "m1454", { level = 55, w = sz[2], h = sz[3], above = 3 })
    end)
    Scenes.add("hub-groups-og-cloth-open" .. sz[1], "Orgrimmar at level 55, " .. sz[4] .. ": the cloth hand-ins opened: a small table, each line its quest, the cloth it asks, who and where, level, what it gives; no bag count (the game's answer is not known off-game)", function(pc, o)
      groups(pc, o, "m1454", { level = 55, open = { "cloth" }, w = sz[2], h = sz[3], above = 0 })
    end)
    Scenes.add("hub-groups-felwood" .. sz[1], "Felwood at level 52, " .. sz[4] .. ": the thirty corrupted flowers folded into one row", function(pc, o)
      groups(pc, o, "m1448", { level = 52, w = sz[2], h = sz[3] })
    end)
  end
  Scenes.add("hub-groups-og-cloth-open-bags", "the cloth opened with a made-up bag count (48 wool, 112 silk) as it shows when the game answers", function(pc, o)
    groups(pc, o, "m1454", { level = 55, open = { "cloth" }, bags = { [2592] = 48, [4306] = 112 }, above = 0 })
  end)
  -- the map with ONE mark for Owen Thadd's books: the whole window (hub_whole_scenes' Scenes.hubWhole) in Undercity;
  -- the mark is the giver mark the map always drew (the librarians stand together); its hover's words are in the note
  Scenes.add("hub-groups-uc-map", "the whole window in Undercity, level 40 Horde: the shelf's books folded into one row and the map's one mark for the librarians (its hover says \"Books: N quests, one row on the shelf\", given in the note). Made up: the character's place", function(pc, o)
    local tipWords = "?"
    Scenes.hubWhole(pc, o, { zone = 1458, level = 40, log = {}, done = {}, facts = {},
      maps = { [1458] = { name = "Undercity", mapType = 3, parent = 1415 }, [1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 } },
      stand = { pos = { 0.66, 0.40 }, text = "Undercity", sub = "The Magic Quarter" },
      after = function(NS)
        if not NS.HubGroups then dofile(o.dir .. "/HubGroups.lua") end
        NS.HubGroups.reset()
        NS.HubShelfData.forget()
        for _ = 1, 400 do if not NS.HubShelfData.step() then break end end
        NS.Hub.setTab("take")
        local env = NS.env()
        local okB, m = pcall(NS.Marks.build, "m1458", env, { layers = NS.Marks.defaults("window") })
        for _, g in ipairs(okB and m.givers or {}) do
          if g.group then
            local rows = NS.Marks.giverTip(g, env)
            local t = {}
            for _, r in ipairs(rows) do t[#t + 1] = r.text end
            tipWords = table.concat(t, " / ")
          end
        end
      end,
      say = function() return "the books' mark's hover: " .. tipWords end })
  end)

  Scenes.add("hub-groups-uc-books-back", "Undercity's books opened, after the first book's \"show\" (the map moved to its zone): the shelf still lists the books, and \"Back to Undercity\" sits in the chips band left of the tab's search box (review H2; the target groups_B_books_open.png has it on the map's crumb row)", function(pc, o)
    groups(pc, o, "m1458", { done = BOOKS_DONE, spot = UC, open = { "books" }, showBook = true, w = 900, h = 246 })
  end)
  Scenes.add("hub-groups-uc-books-back-small", "the same at 528 x 180", function(pc, o)
    groups(pc, o, "m1458", { done = BOOKS_DONE, spot = UC, open = { "books" }, showBook = true, w = 528, h = 180 })
  end)

  Scenes.add("hub-groups-uc-books-wide-font", "Undercity's books, 738 x 246, every text measured 50% wider (the owner's wider font): the next reward cut by the game, nothing over its neighbour", function(pc, o)
    groups(pc, o, "m1458", { done = BOOKS_DONE, spot = UC, wide = 1.5 })
  end)
end
