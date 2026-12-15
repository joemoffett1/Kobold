-- tests/lua/hub_whole_scenes.lua: the first whole picture of the one window (slice S11, ticket M1-070, 2026-12-14;
-- notes/hub-join.md). Every part together with nothing stood in: the whole addon in .toc order, the hub on, the real
-- shipped data (Kobold DB's parts loaded, as the hub-page-* scenes do), a made-up character shaped like the mock-up's:
-- a level 57 Horde Undead in Western Plaguelands with six quests held (five here, one in Eastern Plaguelands), two
-- of them ready to hand in. Nothing of it is read from a saved file; the name is the picture tool's stand-in.
-- Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that takes Scenes.
--   python tools/picture.py hub-a --under ../docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png --opacity 0.5 \
--       --out tools/out/pictures/hub-a-vs-mockup.png
-- The screen is the mock-up picture's own (Scenes.HUB_SCREEN), the window at 80, 60 and 1200 x 740 (saved as a size
-- the player made: a window nobody resized takes the hub's default for its screen, scenes hub-a-default and
-- hub-a-default-768). Since 2026-12-14 (the owner saw the hub in game) the map's column is cut to the map's picture
-- (no band) and what lay on the map is the strip under it. Not seen in game.
return function(Scenes)
  local function isTable(x) return type(x) == "table" end

  -- the log: Western Plaguelands first, as the game's log lists it; 5230 and 4985 ready to hand in
  local LOG = {
    { header = true, title = "Western Plaguelands" },
    { id = 5230, title = "Return to the Bulwark", level = 53, complete = true },
    { id = 4985, title = "The Wildlife Suffers Too", level = 56, complete = true },
    { id = 5096, title = "Scarlet Diversions", level = 53 },
    { id = 964, title = "Skeletal Fragments", level = 57 },
    { id = 6004, title = "Unfinished Business", level = 56 },
    { header = true, title = "Eastern Plaguelands" },
    { id = 5542, title = "Demon Dogs", level = 56 },
  }
  -- what the stand-in's C_QuestLog answers per quest (titles and levels are the data's; the objective lines are
  -- stand-ins shaped as the game's documented C_QuestLog.GetQuestObjectives answer)
  local function obj(text, have, need, kind)
    return { text = text, type = kind or "monster", finished = have >= need, numFulfilled = have, numRequired = need }
  end
  local FACTS = {
    [5230] = { title = "Return to the Bulwark", level = 53, objectives = {} },
    [4985] = { title = "The Wildlife Suffers Too", level = 56, objectives = { obj("Diseased Wolf slain: 8/8", 8, 8) } },
    [5096] = { title = "Scarlet Diversions", level = 53, objectives = {
      obj("Command Tent destroyed: 0/1", 0, 1, "object"), obj("Scourge Banner planted: 0/1", 0, 1, "object") } },
    [964] = { title = "Skeletal Fragments", level = 57, objectives = { obj("Skeletal Fragments: 14/15", 14, 15, "item") } },
    [6004] = { title = "Unfinished Business", level = 56, objectives = {
      obj("Scarlet Medic slain: 2/2", 2, 2), obj("Scarlet Hunter slain: 1/2", 1, 2), obj("Scarlet Mage slain: 0/2", 0, 2),
      obj("Scarlet Knight slain: 0/2", 0, 2) } },
    [5542] = { title = "Demon Dogs", level = 56, objectives = { obj("Plaguehound Runt slain: 3/20", 3, 20) } },
  }
  -- done before: what the held quests need first, and the first steps of the zone's chains
  local DONE = { 5229, 5228, 5218, 4984, 838, 5093, 5094, 5095 }

  local MAPS = {
    [1422] = { name = "Western Plaguelands", mapType = 3, parent = 1415 },
    [1423] = { name = "Eastern Plaguelands", mapType = 3, parent = 1415 },
    [1450] = { name = "Moonglade", mapType = 3, parent = 1414 },
    [1414] = { name = "Kalimdor", mapType = 2, parent = 947 },
    [1454] = { name = "Orgrimmar", mapType = 3, parent = 1414 },
  }
  -- where the character stands, by zone (a place inside each zone; screen units 0 to 1)
  local AT = {
    [1422] = { pos = { 0.43, 0.69 }, text = "Western Plaguelands", sub = "The Bulwark" },
    [1450] = { pos = { 0.52, 0.55 }, text = "Moonglade", sub = "Nighthaven" },
    [1454] = { pos = { 0.50, 0.60 }, text = "Orgrimmar", sub = "Valley of Strength" },
  }

  local function loadParts(pc)
    local kdb = pc.kdb or pc.client.kdb
    kdb.load(true)
    for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
      for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
        local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
        if chunk then pcall(chunk, name, {}) end
      end
    end
  end

  -- what the scene shows, in words (the scene's note): the rectangles, the side, the shelf's counts, the cards
  local function errorsOf()
    local db = rawget(_G, "KoboldsCandleDB")
    local e = isTable(db) and isTable(db.collect) and isTable(db.collect.said) and db.collect.said["(errors)"]
    return isTable(e) and isTable(e.lines) and e.lines or {}
  end
  Scenes.hubWholeErrors = errorsOf
  local function say(NS, extra)
    local v = NS.Window.view
    local R = v.hubRects
    local function box(r) return r and (r.w .. "x" .. r.h .. "@" .. r.x .. "," .. r.y) or "none" end
    local tabs = {}
    local D = NS.HubShelfData
    local okM, m = pcall(D.model, NS.Window.state, NS.env(), NS.Hub.tab())
    for _, t in ipairs(okM and isTable(m) and m.tabs or {}) do tabs[#tabs + 1] = t.key .. "=" .. tostring(t.n) end
    local cur = NS.Window.currentView and NS.Window.currentView()
    return ("hub %s; view %s; window %sx%s; map box %s; strip %s; shelf %s (%s rows); side %s (holds %s); tabs %s; zone %s; errors caught %d%s")
      :format(tostring(NS.Hub.on()), tostring(cur and cur.key), tostring(v.w), tostring(v.h), box(R and R.map), box(R and R.tools),
        box(R and R.shelf), tostring(R and R.rows), box(R and R.side), tostring(v.hubSide), table.concat(tabs, " "),
        tostring(NS.Window.state and NS.Window.state.zone), #errorsOf(), extra and ("; " .. extra) or "")
  end

  -- the whole window: spec = { zone = map id (1422), w, h, screen, at, wide = font width factor, after = fn(NS),
  -- unsized = true: no size saved (the window takes the hub's default for the screen); (2026-12-14) log, facts, done,
  -- maps (added to MAPS), stand = { pos, text, sub } (where the character stands): another character's day }
  local function whole(pc, o, spec)
    spec = spec or {}
    o.screen = spec.screen or Scenes.HUB_SCREEN
    if spec.wide then                                  -- the owner's wider face, as the other hub scenes do (plan 7.3)
      for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * spec.wide end
    end
    local zone = spec.zone or 1422
    local NS = Scenes.boot(pc, o, function(S)
      S.player.level = spec.level or 57
      for id, m in pairs(MAPS) do S.maps[id] = m end
      for id, m in pairs(spec.maps or {}) do S.maps[id] = m end
      local at = spec.stand or AT[zone]
      S.map, S.pos, S.zoneText, S.subZoneText = zone, at.pos, at.text, at.sub
      S.log = spec.log or LOG
      S.completed = {}
      for i, id in ipairs(spec.done or DONE) do S.completed[i] = id end
      S.quests = S.quests or {}
      for id, f in pairs(spec.facts or FACTS) do S.quests[id] = f end
    end)
    loadParts(pc)
    local Q = C_QuestLog
    Q.GetMaxNumQuestsCanAccept = function() return 40 end
    rawset(_G, "InCombatLockdown", function() return false end)
    NS.Game.invalidate()
    NS.Game.changed()
    local at = spec.at or Scenes.HUB_AT
    local ww, hh = spec.w or NS.Hub.SIZE.w, spec.h or NS.Hub.SIZE.h
    NS.settings().candleWin = { w = ww, h = hh, x = at.x, y = o.screen.h - at.y }
    if spec.unsized then NS.settings().candleWin = { x = at.x, y = o.screen.h - at.y } end
    NS.Hub.set(true)
    pc.client.slash("look")
    -- the slow work (the shelf's counts, the zone job) as the frames would step it
    for _ = 1, 400 do
      local D = NS.HubShelfData
      if not (isTable(D) and type(D.step) == "function" and D.step()) then break end
    end
    pc.client.tick(1.0)
    if spec.after then spec.after(NS) end
    pc.client.tick(0.5)
    o.window = NS.Window.frame()
    o.note = say(NS, spec.say and spec.say(NS) or nil)
    return NS
  end
  Scenes.hubWhole = whole

  Scenes.add("hub-a", "THE WHOLE PICTURE (S11): the one window with every part and the real data, hub on, at the mock-up's size and place (lay hub_0.png under it): a level 57 Horde in Western Plaguelands, six quests held, two ready", function(pc, o)
    whole(pc, o)
  end)

  Scenes.add("hub-a-min", "the whole window at its smallest, 940 x 560 (S11)", function(pc, o)
    whole(pc, o, { w = 940, h = 560 })
  end)

  -- (2026-12-14) a window nobody resized: the hub's default, 1440 x 966 (a 978 x 652 map over NINE rows), never more
  -- than 88% of the screen
  Scenes.add("hub-a-default", "THE WINDOW AS THE OWNER NOW GETS IT: nothing saved, on a 2140 x 1200 screen (his): 1440 x 966, the map 978 x 652 with no band, the strip under it, NINE rows in the shelf (2026-12-14)", function(pc, o)
    whole(pc, o, { screen = { w = 2140, h = 1200, scale = 1 }, at = { x = 350, y = 150 }, unsized = true })
  end)
  Scenes.add("hub-a-default-768", "a window nobody resized on a 1365 x 768 screen (the game's screen at UI scale 1): 88% of it, 1201 x 675 (2026-12-14)", function(pc, o)
    whole(pc, o, { screen = { w = 1365, h = 768, scale = 1 }, at = { x = 82, y = 46 }, unsized = true })
  end)
  Scenes.add("hub-a-900", "a window the player made 1440 x 900: the map gave the height (879 x 586), the shelf keeps nine rows (2026-12-14)", function(pc, o)
    whole(pc, o, { screen = { w = 2140, h = 1200, scale = 1 }, at = { x = 350, y = 150 }, w = 1440, h = 900 })
  end)
  Scenes.add("hub-a-full", "the whole window full screen on a 2140 x 1200 screen: the map 1281 x 854 over nine rows, the strip under it (2026-12-14)", function(pc, o)
    whole(pc, o, { screen = { w = 2140, h = 1200, scale = 1 }, at = { x = 350, y = 150 }, unsized = true, after = function(NS) NS.Window.setFull(true) end })
  end)

  Scenes.add("hub-a-1900", "the whole window at 1900 x 1000 on a 1980 x 1080 screen (S11): the spare width goes to the side column", function(pc, o)
    whole(pc, o, { screen = { w = 1980, h = 1080, scale = 1 }, at = { x = 40, y = 40 }, w = 1900, h = 1000 })
  end)

  Scenes.add("hub-a-empty", "the whole window on a zone with almost nothing for this character: Moonglade, for a level 57 Undead Paladin (S11)", function(pc, o)
    whole(pc, o, { zone = 1450 })
  end)

  Scenes.add("hub-a-city", "the whole window on a city: Orgrimmar (S11)", function(pc, o)
    whole(pc, o, { zone = 1454 })
  end)

  Scenes.add("hub-a-open-quest", "the whole window with a quest open at the side (Scarlet Diversions, from its card): the quest's page in the side column (S11; S15 dresses that page later)", function(pc, o)
    whole(pc, o, { after = function(NS)
      local folded = NS.QuestSheet and NS.QuestSheet.folded
      if type(folded) == "table" then folded.graph = true end
      NS.Window.state:openQuest(5096)
    end })
  end)

  Scenes.add("hub-a-monsters", "the whole window on the shelf's Monsters tab with its first row picked (S11; the side shows what a pick does today)", function(pc, o)
    whole(pc, o, { after = function(NS)
      NS.Hub.setTab("mob")
      for _ = 1, 400 do if not NS.HubShelfData.step() then break end end
      local m = NS.HubShelfData.model(NS.Window.state, NS.env(), "mob")
      local row = isTable(m) and isTable(m.rows) and m.rows[1] or nil
      if row then NS.Hub.select(row) end
    end, say = function(NS)
      local r = NS.Hub.selected()
      return "picked " .. tostring(r and (r.name or r.id))
    end })
  end)

  -- (2026-12-14) the three tabs that draw their own body (notes/hub-shelf.md "Bodies"), each picked in the WHOLE
  -- window at the default size (as hub-a-default): the body must sit inside the real shelf, under its tab strip
  local function tabScene(key)
    return function(pc, o)
      whole(pc, o, { screen = { w = 2140, h = 1200, scale = 1 }, at = { x = 350, y = 150 }, unsized = true,
        after = function(NS)
          NS.Hub.setTab(key)
          for _ = 1, 400 do if not NS.HubShelfData.step() then break end end
          pc.client.tick(0.5)
        end, say = function(NS)
          local b = NS.Window.built()
          local f = b and b.hub and b.hub.slots.shelf and b.hub.slots.shelf.frame
          local v = f and NS.HubShelf.view(f) or {}
          local box = v.bodyBox
          return ("tab %s; body %s shown %s; box %s"):format(tostring(v.tab), tostring(v.body), tostring(v.bodyShown),
            box and (box.w .. "x" .. box.h .. " at y " .. box.y) or "none")
        end })
    end
  end
  Scenes.add("hub-a-tab-items", "the whole window at the default size (1440 x 966 on a 2140 x 1200 screen) with the Items tab picked: its own body, chips and item rows, inside the shelf (2026-12-14)", tabScene("item"))
  Scenes.add("hub-a-tab-monsters", "the whole window at the default size with the Monsters tab picked: its own body, the picture tiles, inside the shelf (2026-12-14)", tabScene("mob"))
  Scenes.add("hub-a-tab-profs", "the whole window at the default size with the Professions tab picked: its own body, icons, recipes and trainers, inside the shelf (2026-12-14)", tabScene("prof"))

  Scenes.add("hub-a-page", "the whole window on a wiki page: About this zone (Western Plaguelands), in the same window (S11)", function(pc, o)
    whole(pc, o, { after = function(NS)
      NS.Hub.go("place", 1422)
      for _ = 1, 4000 do
        if not NS.Wiki.work() then break end
        if NS.WikiView.page then NS.WikiPage.pump(NS.WikiView.page, 0.3) end
      end
    end })
  end)

  Scenes.add("hub-a-wide-font", "the whole window with every text measured 50% wider (the owner's client's wider face, plan 7.3) (S11)", function(pc, o)
    whole(pc, o, { wide = 1.5 })
  end)

  -- (S11 review MF2) the take tab scrolled to its first pair of same-named quests: the base name is cut, the tag never
  local function samePair(NS)
    local b = NS.Window.built()
    local r = b and b.hub and b.hub.slots.shelf
    local v = r and r.frame and NS.HubShelf.view(r.frame)
    local L = v and v.list
    if not (L and L.rows) then return "no list" end
    local seen = {}
    for i, row in ipairs(L.rows) do
      local k = row.base or row.name
      if seen[k] then
        L:ScrollTo(seen[k] - 1)
        return "scrolled to row " .. seen[k] .. ": " .. tostring(k)
      end
      seen[k] = i
    end
    return "no pair"
  end
  local pairSaid = nil
  Scenes.add("hub-a-same-names", "the take tab at the mock-up's size scrolled to two quests of one name (S11 review MF2)", function(pc, o)
    whole(pc, o, { after = function(NS) pairSaid = samePair(NS) end, say = function() return pairSaid end })
  end)
  Scenes.add("hub-a-same-names-min", "the same at the smallest size, 940 x 560 (S11 review MF2)", function(pc, o)
    whole(pc, o, { w = 940, h = 560, after = function(NS) pairSaid = samePair(NS) end, say = function() return pairSaid end })
  end)
  Scenes.add("hub-a-same-names-wide", "the same with every text measured 50% wider (S11 review MF2)", function(pc, o)
    whole(pc, o, { wide = 1.5, after = function(NS) pairSaid = samePair(NS) end, say = function() return pairSaid end })
  end)
end
