-- tests/lua/hub_tabmonsters_scenes.lua: the picture scenes of the Monsters tab, design A "picture tiles"
-- (HubTabMonsters.lua; notes/hub-tab-monsters.md). Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk
-- returns a function that takes Scenes. Compare with docs/work/kobolds-compendium/prototype/tools/shots/
-- shelf_monsters_A_wild.png and shelf_monsters_A_city.png.
-- Each scene: the mock-up's screen, the addon booted (a level 53 Horde character), the REAL shelf in a box where the
-- shelf sits in hub_0.png, on a stand-in host, the Monsters tab chosen, the REAL shelf data stepped until ready
-- (Western Plaguelands, Undercity, Darnassus). The held quests are real quests of the data that need monsters of the
-- zone, with made-up counts. A FIGURE cannot be drawn off-game (a model frame draws nothing here): a tile whose figure
-- the stand-in game "has loaded" gets an honest stand-in, a lighter panel labelled "figure (in game)". Nothing here
-- has been seen in game.
return function(Scenes)
  local ZONES = { wild = "m1422", city = "m1458", empty = "m1457" }

  -- real held quests of the data that need some of these monsters (a kill objective, or an item one of them drops)
  local function questsFor(NS, rows, n)
    local want = {}
    for _, r in ipairs(rows) do want[r.id] = true end
    local out = {}
    for _, q in ipairs(NS.DB.questIds()) do
      local rec = NS.DB.quest(q, "H")
      local hit = false
      for _, o in ipairs(type(rec) == "table" and type(rec.objectives) == "table" and rec.objectives or {}) do
        if type(o) == "table" then
          if o.kind == "npc" and want[o.id] then hit = true end
          if o.kind == "item" then
            local it = NS.DB.item(o.id, "H")
            for _, d in ipairs(type(it) == "table" and type(it.drops) == "table" and it.drops or {}) do
              if want[d] then hit = true end
            end
          end
        end
      end
      if hit then out[#out + 1] = q end
      if #out >= n then break end
    end
    return out
  end

  -- the game's objective lines for a held quest: made-up counts (the third quest's are finished)
  local function objectivesFn(NS, quests)
    local order = {}
    for i, q in ipairs(quests) do order[q] = i end
    return function(qid)
      local rec = NS.DB.quest(qid, "H")
      local out = {}
      for j, o in ipairs(type(rec) == "table" and rec.objectives or {}) do
        local need = tonumber(o.n) or ({ 15, 2, 8, 10, 12 })[((order[qid] or 1) + j) % 5 + 1]
        local have = order[qid] == 3 and need or ((order[qid] or 1) * 3 + j) % need
        local nm = (o.kind == "npc" and (NS.DB.npc(o.id, "H") or {}).name) or (o.kind == "item" and (NS.DB.item(o.id, "H") or {}).name) or "x"
        out[#out + 1] = { type = o.kind == "item" and "item" or "monster", text = tostring(nm) .. ": " .. have .. "/" .. need,
          have = have, need = need, finished = have >= need }
      end
      return out
    end
  end

  local function stepAll(NS, st, env)
    local H = NS.HubShelfData
    local m = H.model(st, env, "mob")              -- the shown zone and tab: step() works for them
    for _ = 1, 600 do
      local more = H.step()
      if not more then break end
    end
    return H.model(st, env, "mob")
  end

  -- figures: "none" | "half" | "all" (which creatures the stand-in game has loaded)
  local function scene(pc, o, want)
    o.screen = Scenes.HUB_SCREEN
    if want.wide then for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * want.wide end end
    local NS = Scenes.boot(pc, o, function(state) state.player.level = 53 end)
    -- the Compendium part: the creatures' kinds, and the creatures the Quests part lacks (Undercity's two monsters)
    local kdb = pc.kdb or pc.client.kdb
    for _, part in ipairs({ "KoboldDB_Compendium", "KoboldDB_World" }) do pcall(kdb.part, part) end
    local T, D, HS = NS.HubTabMonsters, NS.HubTabMonstersData, NS.HubShelf
    if not T then
      -- not in the .toc yet (the merger adds it): load the two files beside the others
      dofile((o.dir:gsub("[/\\]$", "")) .. "/HubTabMonstersData.lua")
      dofile((o.dir:gsub("[/\\]$", "")) .. "/HubTabMonsters.lua")
      T, D = NS.HubTabMonsters, NS.HubTabMonstersData
    end
    D.reset()
    D.forget()
    T.forgetFigures()
    local w, bodyH = want.w or 900, want.h or 218
    local box = Scenes.hubBox(NS, "shelf", "KoboldsCandleHubMonstersScene")
    box:SetSize(w, bodyH + HS.SIZE.tabs)
    local env = { side = "H", level = 53, trivial = 9, log = {} }
    local st = { zone = ZONES[want.zone or "wild"], open = false }
    function st:openQuest(id) self.sel, self.open = id, true end
    function st:back() self.open = false end
    local shelf
    local host = { state = st, env = function() return env end, view = function() return "zone" end,
      dirty = function(key) if key == "shelf" and shelf then HS.paint(shelf) end end }
    NS.Hub.host(host)
    NS.Hub.setTab("mob")
    NS.HubShelfData.forget()
    if not want.reading then
      local m = stepAll(NS, st, env)
      if want.quests ~= false and m and m.rows and #m.rows > 0 then
        local qs = questsFor(NS, m.rows, 6)
        for _, q in ipairs(qs) do env.log[q] = true end
        env.objectives = objectivesFn(NS, qs)
      end
    end
    shelf = HS.build(box, host)
    HS.layout(shelf, w, bodyH + HS.SIZE.tabs)
    HS.paint(shelf)
    local v = HS.view(shelf)
    local body = v.bodyFrame
    if body and want.order then T.setOrder(body, want.order) end
    -- the figures' work, frame by frame on a clock of the scene's own
    local now = 0
    T.clock = function() return now end
    pc.modelFiles = {}
    local mm = NS.HubShelfData.model(st, env, "mob")
    for i, r in ipairs(mm and mm.rows or {}) do
      if want.figures == "all" or (want.figures == "half" and (r.id * 7 + i) % 2 == 0) then pc.modelFiles[r.id] = 917116 end
    end
    local tv
    if want.pick and body then T.press(body, want.pick) HS.paint(shelf) end
    if want.scroll and body then T.scroll(body, want.scroll) end
    for _ = 1, 200 do
      now = now + 0.02
      if body then T.pump(body) end
    end
    -- the honest stand-in for a figure the game drew (no model can be drawn off-game)
    local K, C = NS.Skin, NS.Skin.C
    local figures = 0
    for _, s in ipairs(body and T.slots(body) or {}) do
      if s.shown and s.fig == "shown" and s.model then
        figures = figures + 1
        if not s.standIn then
          local bg = K.rect(s.model, C.hubPanel2, "BACKGROUND")
          bg:SetAllPoints(s.model)
          local fs = K.text(s.model, "badge", C.hubDim)
          fs:SetPoint("CENTER", s.model, "CENTER", 0, 0)
          fs:SetText("figure (in game)")
          s.standIn = true
        end
      end
    end
    tv = body and T.view(body)
    o.window = box
    local cols = {}
    for i = 1, 3 do local t = tv and tv.tiles and tv.tiles[i] if t then cols[#cols + 1] = tostring(t.level) .. " " .. tostring(t.colour) end end
    o.note = ("box %d x %d; body %s; tiles %s of %s rows, %d cols, first row %s; figures drawn (stand-in) %d, model frames %d; key: %s; line: %s; foot: %s; colours: %s")
      :format(w, bodyH, tostring(v.body), tostring(tv and tv.shown), tostring(tv and tv.totalRows), tv and tv.cols or 0,
        tostring(tv and tv.first), figures, T.stats.models, tostring(tv and tv.key), tostring(tv and tv.message), tostring(tv and tv.note), table.concat(cols, ", "))
  end

  Scenes.add("hub-tabmonsters-wild", "the Monsters tab (design A, picture tiles) in Western Plaguelands at 900 x 218: three sort chips and the key, 21 tiles (level in the difficulty colour for level 53, x count, the quest badge, elite / rare edges), half the figures \"loaded\" (a labelled stand-in: no figure can be drawn off-game), the rest their kind's icon", function(pc, o)
    scene(pc, o, { zone = "wild", figures = "half" })
  end)
  Scenes.add("hub-tabmonsters-wild-small", "the Monsters tab in Western Plaguelands in the small window's box, 738 x 152: two rows of six, the short key", function(pc, o)
    scene(pc, o, { zone = "wild", figures = "half", w = 738, h = 152 })
  end)
  Scenes.add("hub-tabmonsters-nofigure", "the Monsters tab when the game has no figure loaded at all (just logged in): every tile shows the icon of its kind", function(pc, o)
    scene(pc, o, { zone = "wild", figures = "none" })
  end)
  Scenes.add("hub-tabmonsters-city", "the Monsters tab in Undercity for the Horde: two monsters, and the foot line saying where the city's people are", function(pc, o)
    scene(pc, o, { zone = "city", figures = "none", quests = false })
  end)
  Scenes.add("hub-tabmonsters-city-small", "the Monsters tab in Undercity at 738 x 152", function(pc, o)
    scene(pc, o, { zone = "city", figures = "none", quests = false, w = 738, h = 152 })
  end)
  Scenes.add("hub-tabmonsters-bykind", "the Monsters tab in Western Plaguelands, By kind: one flow, the kinds and their counts on the key line", function(pc, o)
    scene(pc, o, { zone = "wild", figures = "half", order = "kind" })
  end)
  Scenes.add("hub-tabmonsters-picked", "the Monsters tab with the third tile picked (lit: a double gold edge, its name in gold on a lighter strip; the shelf's Showing band above)", function(pc, o)
    scene(pc, o, { zone = "wild", figures = "half", pick = 3 })
  end)
  Scenes.add("hub-tabmonsters-end", "the Monsters tab scrolled to its end: elites (gold edge), rares (silver edge), the thumb at the foot, and the one line of counts (the other side's people, the ones with no data, the left-out)", function(pc, o)
    scene(pc, o, { zone = "wild", figures = "half", scroll = 99 })
  end)
  Scenes.add("hub-tabmonsters-wide-font", "the Monsters tab at 738 x 152 with every text measured 50% wider (the owner's wider face): names cut by the game, the key gives way", function(pc, o)
    scene(pc, o, { zone = "wild", figures = "half", w = 738, h = 152, wide = 1.5 })
  end)
  Scenes.add("hub-tabmonsters-empty", "the Monsters tab where the Horde has no monster (Darnassus): the empty line", function(pc, o)
    scene(pc, o, { zone = "empty", figures = "none", quests = false })
  end)
  Scenes.add("hub-tabmonsters-reading", "the Monsters tab while the zone's creatures are still being read: the wait line", function(pc, o)
    scene(pc, o, { zone = "wild", reading = true })
  end)
end
