-- tests/lua/hub_picks_scenes.lua: see it on the map (slice S13, ticket M1-072, 2026-12-14; notes/hub-picks.md). The
-- whole window as S11's hub-a draws it (Scenes.hubWhole, hub_whole_scenes.lua: the real data, a level 57 Horde in
-- Western Plaguelands), a shelf row picked and its places drawn on our map, the line "Showing: ... · show all" over the
-- shelf's table. The mock-up draws no picked row's places in hubD() (its mapHTML(true), used by another layout, draws
-- them as 9 px red dots with a dark edge and a legend "<name> stands here (41 places)"): these are checked against that.
-- Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub). Not seen in game.
return function(Scenes)
  local function isTable(x) return type(x) == "table" end

  local function rowsOf(NS, tab)
    NS.Hub.setTab(tab)
    for _ = 1, 400 do if not NS.HubShelfData.step() then break end end
    local m = NS.HubShelfData.model(NS.Window.state, NS.env(), tab)
    return isTable(m) and isTable(m.rows) and m.rows or {}
  end
  -- the row of that tab with the most places (a herb: of type Herb)
  local function most(NS, tab, want)
    local best, n = nil, -1
    for _, r in ipairs(rowsOf(NS, tab)) do
      local k = r.at and #r.at.points or 0
      if (not want or want(r)) and k > n then best, n = r, k end
    end
    return best
  end
  local function say(NS)
    local v, P = NS.HubPicks.view, NS.Hub.selected()
    local b = NS.Window.built and NS.Window.built()
    local r = b and b.hub and b.hub.slots and b.hub.slots.shelf
    local sv = r and r.frame and NS.HubShelf.view(r.frame)
    local sh = sv and sv.showing
    return ("picked %s; dots drawn %s of %s (on the part shown %s), ink %s; the line: %s"):format(
      tostring(P and (P.name or P.id)), tostring(v.drawn), tostring(v.total), tostring(v.onMap), tostring(v.ink),
      sh and ("Showing: " .. tostring(sh.name) .. (sh.count and (" / " .. sh.count) or "") .. " / show all") or "none")
  end
  local function whole(pc, o, spec)
    spec.say = say
    return Scenes.hubWhole(pc, o, spec)
  end
  local function creature(NS) NS.Hub.select(most(NS, "mob")) end
  local function herb(NS) NS.Hub.select(most(NS, "gath", function(r) return r.type == "Herb" end)) end
  -- "Show on map" from the Herbalism page's map of The Barrens: every herb node, 550, more than the map can show
  -- (Western Plaguelands has 110: under the cap). The window is turned to The Barrens first, as Hub.showOnMap does.
  local function everyHerb(NS)
    NS.Window.openZone("m1413")
    rowsOf(NS, "gath")
    NS.HubPicks.showLayer({ zone = "m1413", map = 1413, layer = "prof:182" })
  end

  Scenes.add("hub-pick-creature", "SEE IT ON THE MAP (S13): the Monsters tab, the monster with the most places picked: its spawn points as red dots on our map under the quest marks, the monster at the side (S25), \"Showing: ... · show all\" over the table", function(pc, o)
    whole(pc, o, { after = creature })
  end)

  Scenes.add("hub-pick-herb", "the Gathering tab, the herb with the most nodes picked: its nodes as green dots on our map (S13)", function(pc, o)
    whole(pc, o, { after = herb })
  end)

  Scenes.add("hub-pick-cap", "\"Show on map\" with the Herbs layer: every herb node of The Barrens (550), more than 300: 300 drawn, spread over all; the line says \"300 of N places\" (S13)", function(pc, o)
    whole(pc, o, { after = everyHerb })
  end)

  Scenes.add("hub-pick-min", "a monster picked at the window's smallest, 940 x 560 (S13)", function(pc, o)
    whole(pc, o, { w = 940, h = 560, after = creature })
  end)

  Scenes.add("hub-pick-wide-font", "every herb node of The Barrens picked with every text measured 50% wider (the owner's wider face): the line's name, count and show all each anchored to the next one's edge (S13)", function(pc, o)
    whole(pc, o, { wide = 1.5, after = everyHerb })
  end)

  -- a Bosses-tab row picked on a dungeon's own map (review S13): the dungeon lights the boss's numbered mark; the line
  -- names that mark (no dot of ours, no count of places)
  local function boss(NS)
    rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })   -- painted tiles "known" (S26's scenes)
    rawset(_G, "GetFileIDFromPath", function() return 449591 end)
    NS.Dungeon.artForget()
    NS.Window.setZone("m291")
    for _ = 1, 400 do if not NS.HubShelfData.step() then break end end
    local m = NS.HubShelfData.model(NS.Window.state, NS.env(), NS.Hub.tab())
    for _, r in ipairs(isTable(m) and m.rows or {}) do if r.name == "Edwin VanCleef" then NS.Hub.select(r) end end
  end
  Scenes.add("hub-pick-boss", "The Deadmines, Edwin VanCleef picked on the Bosses tab: his own mark lit by the dungeon, the line \"Showing: Edwin VanCleef / mark N on the map\" (S13 fix round)", function(pc, o)
    whole(pc, o, { after = function(NS) boss(NS) pc.client.run(0.2) end })
  end)

  -- (M1-097) the Professions tab in Undercity, Tailoring open; the name "Gishah" at the end of a recipe row pressed:
  -- Gishah picked on our map (HubPicks' dot, "Showing: Gishah"), the row's own click untouched
  local personSaid = "?"
  local function gishah(NS)
    NS.Hub.setTab("prof")
    local D, P = NS.HubTabProfsData, NS.HubTabProfs
    D.pick(197)
    for _ = 1, 600 do
      local b = NS.Window.built()
      local f = b and b.hub and b.hub.slots.shelf and b.hub.slots.shelf.frame
      local v = f and NS.HubShelf.view(f)
      if v and v.body == "prof" and not P.busy({ zone = NS.Window.state.zone }) then break end
      NS.HubShelf.paint(f)
    end
    local b = NS.Window.built()
    local f = b.hub.slots.shelf.frame
    NS.HubShelf.paint(f)
    local body = NS.HubShelf.view(f).bodyFrame
    local o = P.objOf(body)
    -- Pattern: Phoenix Bindings (the owner's row) brought into view by the wheel, as the player would
    for k, d in ipairs(o.colR.list or {}) do
      if tostring(d.name):find("Phoenix Bindings", 1, true) then P.wheel(body, "right", (k - 1) / D.SIZE.wheel) break end
    end
    local found = nil
    for i, r in ipairs(o.colR.rows) do
      if r.person and r.person.name == "Gishah" and r.data and r.b.shown ~= false and r.b:IsShown() then found = found or { i = i, r = r } end
    end
    if found then
      local who, what, at, n = tostring(found.r.data.who), tostring(found.r.data.name), tostring(found.r.person.at.zone), #found.r.person.at.points
      P.pressPerson(body, "right", found.i)
      personSaid = ("pressed \"%s\" on %s; picked %s at %s (%d place)"):format(who, what,
        tostring(NS.Hub.selected() and NS.Hub.selected().name), at, n)
    else
      local names = {}
      for _, d in ipairs(o.colR.list or {}) do names[#names + 1] = tostring(d.name) .. "=" .. tostring(d.who) end
      personSaid = "no row names Gishah: " .. table.concat(names, ", ")
    end
  end
  Scenes.add("hub-pick-person-gishah", "M1-097: the Professions tab in Undercity (level 40 Horde), Tailoring open; the seller's name \"Gishah\" at the end of a recipe row pressed: Gishah picked on our map (the picked-person dot), \"Showing: Gishah\" over the shelf. Sellers' names in the link blue", function(pc, o)
    Scenes.hubWhole(pc, o, { zone = 1458, level = 40, log = {}, done = {}, facts = {}, w = 1560, h = 820,
      screen = { w = 1700, h = 900, scale = 1 }, at = { x = 70, y = 40 },
      maps = { [1458] = { name = "Undercity", mapType = 3, parent = 1415 }, [1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 } },
      stand = { pos = { 0.52, 0.72 }, text = "Undercity", sub = "The Trade Quarter" },
      after = function(NS) gishah(NS) pc.client.run(0.2) end,
      say = function(NS) local v = NS.HubPicks.view return personSaid .. ("; dots drawn %s of %s, on the part shown %s"):format(tostring(v.drawn), tostring(v.total), tostring(v.onMap)) end })
  end)
end
