-- tests/lua/hub_quest_scenes.lua: a quest opened beside the map (slice S15, ticket M1-074, 2026-12-14;
-- notes/hub-quest-side.md). The whole window as S11's scenes draw it (Scenes.hubWhole: the whole addon, the real
-- data, the made-up level 57 Horde in Western Plaguelands), with a quest open in the right column: Candle's own quest
-- page in the hub's dark look, "< Your quests" on top, Track / Share / Abandon at its foot. No mock-up picture of this
-- view exists: it is checked against hub-a-spec.md part 13 and acceptance line 57. Not seen in game.
-- Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that takes Scenes.
return function(Scenes)
  local function isTable(x) return type(x) == "table" end

  -- the scene's note: what the side column holds and the page's own figures (Panel's view.hub)
  local function says(NS)
    local pn = NS.Window.panel and NS.Window.panel()
    local h = pn and pn.view and pn.view.hub
    if not isTable(h) then return "the quest's page is NOT in the hub's look" end
    return ("quest %s; top line %q, %q; column %dx%d; text %d wide at %d; page %d high in %d; foot %d; scrolled %s of %s")
      :format(tostring(NS.Window.state.sel), tostring(h.back), tostring(h.more), h.colW, h.colH, h.readW, h.x0,
        h.total, h.sheetH, h.foot, tostring(pn.view.boxOff), tostring(pn.view.boxMax))
  end

  -- spec: the hubWhole spec plus quest = id, more = true (More details), scroll = units, take = true (the first
  -- "You can take" row instead of `quest`)
  local function questScene(pc, o, spec)
    spec = spec or {}
    local whole = Scenes.hubWhole
    assert(type(whole) == "function", "Scenes.hubWhole (hub_whole_scenes.lua) is not loaded")
    spec.after = function(NS)
      local st = NS.Window.state
      local id = spec.quest or 5096
      if spec.take then
        local m = NS.HubShelfData.model(st, NS.env(), "take")
        local row = isTable(m) and isTable(m.rows) and m.rows[1] or nil
        id = row and row.id or id
      end
      st:openQuest(id)
      if spec.graph and isTable(NS.QuestSheet) and isTable(NS.QuestSheet.folded) then
        NS.Window.panel():Paint(NS.State.all())          -- the first page beside the map folds it once ...
        NS.QuestSheet.folded.graph = nil                 -- ... and the player unfolds it, as its head's click does
        st:emit(NS.State.scopes("box"))
      end
      if spec.more and not st:isMore() then st:toggleMore() end
      if spec.scroll then st:scrollBox(-1, spec.scroll) end
    end
    spec.say = says
    return whole(pc, o, spec)
  end

  Scenes.add("hub-a-quest", "A QUEST BESIDE THE MAP (S15): the whole window with Scarlet Diversions open in the right column: Candle's quest page in the hub's dark look, \"< Your quests\" on top, Abandon / Share / Track at its foot (spec part 13, acceptance 57)", function(pc, o)
    questScene(pc, o)
  end)

  Scenes.add("hub-a-quest-min", "a quest beside the map at the window's smallest, 940 x 560 (S15)", function(pc, o)
    questScene(pc, o, { w = 940, h = 560 })
  end)

  Scenes.add("hub-a-quest-1900", "a quest beside the map at 1900 x 1000: the column is wide, the page's text stays at most Panel.HUB.read wide, from the left margin (S15)", function(pc, o)
    questScene(pc, o, { screen = { w = 1980, h = 1080, scale = 1 }, at = { x = 40, y = 40 }, w = 1900, h = 1000 })
  end)

  Scenes.add("hub-a-quest-3400", "a quest beside the map at 3400 x 1300: the 620 page in a column over 1000 wide, from its left margin: a page beside the map, not a card floating mid-column (S15)", function(pc, o)
    questScene(pc, o, { screen = { w = 3600, h = 1400, scale = 1 }, at = { x = 100, y = 50 }, w = 3400, h = 1300 })
  end)

  Scenes.add("hub-a-quest-long", "a quest with four objectives and More details on, scrolled 360 down inside the column: Unfinished Business (S15)", function(pc, o)
    questScene(pc, o, { quest = 6004, more = true, scroll = 360 })
  end)

  Scenes.add("hub-a-quest-done", "a finished quest beside the map, ready to hand in: Return to the Bulwark (S15)", function(pc, o)
    questScene(pc, o, { quest = 5230 })
  end)

  Scenes.add("hub-a-quest-take", "a quest you can take, opened from the shelf's first \"You can take\" row: no foot, it is not in your log (S15)", function(pc, o)
    questScene(pc, o, { take = true })
  end)

  Scenes.add("hub-a-quest-graph", "\"Needs and opens\" unfolded by the player beside the map, scrolled to it: the picture drawn in its own parchment colours on a card of a dimmed paper (S15)", function(pc, o)
    questScene(pc, o, { quest = 964, graph = true, scroll = 330 })
  end)

  -- (2026-12-14) the owner's day in game: a level 33 Horde in Hillsbrad holding "The Grave Knight" (a City of Dalaran
  -- quest, handed in at Tarren Mill), and the next zone north, Alterac Mountains, where the data puts the dungeon's
  -- door. Titles and levels are the data's; the objective line is a stand-in shaped as the game's answer.
  local DUNGEON_LOG = {
    { header = true, title = "Hillsbrad Foothills" },
    { id = 96986, title = "The Grave Knight", level = 33 },
    { id = 494, title = "Time To Strike", level = 32 },
  }
  local DUNGEON_FACTS = {
    [96986] = { title = "The Grave Knight", level = 33, objectives = { { text = "Atrexis the Grave Knight slain: 0/1",
      type = "monster", finished = false, numFulfilled = 0, numRequired = 1 } } },
    [494] = { title = "Time To Strike", level = 32, objectives = {} },
  }
  local DUNGEON_MAPS = {
    [1424] = { name = "Hillsbrad Foothills", mapType = 3, parent = 1415 },
    [1416] = { name = "Alterac Mountains", mapType = 3, parent = 1415 },
    [1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 },
  }
  local function dungeonDay(zone, stand, open)
    return { zone = zone, level = 33, log = DUNGEON_LOG, facts = DUNGEON_FACTS, done = {}, maps = DUNGEON_MAPS,
      stand = stand, quest = open }
  end
  Scenes.add("hub-a-dungeon-hillsbrad", "THE GRAVE KNIGHT IN HILLSBRAD (2026-12-14, the owner's day): the whole window on Hillsbrad Foothills, The Grave Knight under \"In a dungeon\" with the dungeon symbol, not under Still to do here", function(pc, o)
    Scenes.hubWhole(pc, o, dungeonDay(1424, { pos = { 0.62, 0.21 }, text = "Hillsbrad Foothills", sub = "Tarren Mill" }))
  end)
  Scenes.add("hub-a-dungeon-have", "THE GRAVE KNIGHT ON THE SHELF (2026-12-14): Hillsbrad, the shelf's \"Quests you have\" tab: the dungeon symbol before The Grave Knight's name", function(pc, o)
    local spec = dungeonDay(1424, { pos = { 0.62, 0.21 }, text = "Hillsbrad Foothills", sub = "Tarren Mill" })
    spec.after = function(NS) NS.Hub.setTab("have") end
    Scenes.hubWhole(pc, o, spec)
  end)
  Scenes.add("hub-a-quest-dungeon", "The Grave Knight open beside the map on Hillsbrad (2026-12-14): under its objective \"In the dungeon City of Dalaran\", \"Entrance: Alterac Mountains 8.5, 59.2\" and Pin on map", function(pc, o)
    questScene(pc, o, dungeonDay(1424, { pos = { 0.62, 0.21 }, text = "Hillsbrad Foothills", sub = "Tarren Mill" }, 96986))
  end)
  Scenes.add("hub-a-quest-dungeon-door", "The Grave Knight open on Alterac Mountains (2026-12-14): the dungeon symbol on a disc in the quest's colour at the data's door, 8.5, 59.2", function(pc, o)
    questScene(pc, o, dungeonDay(1416, { pos = { 0.30, 0.55 }, text = "Alterac Mountains", sub = "" }, 96986))
  end)

  Scenes.add("hub-a-quest-wide-font", "a quest beside the map with every text measured 50% wider (the owner's wider face) (S15)", function(pc, o)
    questScene(pc, o, { wide = 1.5 })
  end)
end
