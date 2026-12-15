-- tests/lua/hub_showonmap_scenes.lua: the picture scenes of slice S23 of the one-window plan (2026-12-13;
-- notes/hub-showonmap.md): "Show on map" on a wiki page opens Candle's OWN window at the place, never the game's map.
-- Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that takes Scenes.
--   python tools/picture.py showonmap-ours
-- Each scene opens a real page in the Compendium, then makes the call the small map's click makes
-- (NS.WikiMap.show with the page's own map spec). The scene's note says what the call answered, what is marked and
-- what was said in chat. Not seen in game.
return function(Scenes)
  local function isTable(x) return type(x) == "table" end

  -- the map spec of the page shown: the info box's picture, else the first map block
  local function pageSpec(NS)
    local m = NS.Wiki.model()
    if not isTable(m) then return nil end
    if isTable(m.infobox) and isTable(m.infobox.picture) then return m.infobox.picture end
    for _, s in ipairs(isTable(m.sections) and m.sections or {}) do
      if isTable(s) and s.kind == "map" and isTable(s.map) then return s.map end
    end
    return nil
  end

  -- the page's own map block (a dungeon's painted floor: an art map), not the info box's door
  local function ownMap(NS)
    local m = NS.Wiki.model()
    for _, s in ipairs(isTable(m) and isTable(m.sections) and m.sections or {}) do
      if isTable(s) and s.kind == "map" and isTable(s.map) and isTable(s.map.art) then return s.map end
    end
    return nil
  end

  local function show(pc, o, NS, spec)
    local opens = 0
    rawset(_G, "ToggleWorldMap", function() opens = opens + 1 end)   -- counted: the game's map must not be asked for
    rawset(_G, "ShowUIPanel", function() opens = opens + 1 end)
    pc.client.chat = {}
    local ok = NS.WikiMap.show(spec)
    pc.client.tick(0.1)                                              -- the layer host places the mark a frame later
    local Win = NS.Window
    local f = Win.frame()
    local shown = f ~= nil and f:IsShown() == true
    local sp, drawn = NS.WikiMap.spot()
    local said = {}
    for _, line in ipairs(pc.client.chat or {}) do said[#said + 1] = tostring(line) end
    o.note = "Show on map answered " .. tostring(ok) .. "; Candle's window " .. (shown and "shown" or "not shown")
      .. ", zone " .. tostring(Win.state and Win.state.zone) .. ", zoom " .. tostring(Win.view.zoom and Win.view.zoom.zoom)
      .. "; spot " .. (sp and string.format("%s %.1f, %.1f", tostring(sp.zone), sp.x * 100, sp.y * 100) or "none")
      .. (drawn and " (drawn)" or " (not drawn)") .. "; the Compendium " .. (NS.Compendium.shown() and "open" or "aside")
      .. "; the game's map asked for " .. opens .. " times; last: " .. tostring(NS.WikiMap.stats().showLast)
      .. "; chat: " .. (#said > 0 and table.concat(said, " | ") or "nothing")
    if shown then o.window = f end
    return ok
  end

  Scenes.add("showonmap-ours", "Show on map on the quest page of Scarlet Diversions (5096): Candle's OWN window opens on the giver's zone, the map zoomed about the spot, the spot marked (a hollow red square around it, the giver's own mark inside); the Compendium steps aside; the game's map is not opened (S23)", function(pc, o)
    local NS = Scenes.realPage(pc, o, "quest", 5096)
    show(pc, o, NS, pageSpec(NS))
  end)

  Scenes.add("showonmap-ours-nospot", "Show on map on Herbalism in The Barrens (a zone, no spot): Candle's own window on the whole map of the Barrens, nothing marked; the chat says no spot is known (S23)", function(pc, o)
    local NS = Scenes.realPage(pc, o, "profession", 182)
    NS.Compendium.open("profession", 182, "@1413")
    for _ = 1, 4000 do
      if not NS.Wiki.work() then break end
      NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
    end
    show(pc, o, NS, pageSpec(NS))
  end)

  Scenes.add("showonmap-ours-dungeon", "Show on map on the dungeon page of Blackmaw Hold, its own map block (a dungeon new in Forever: its zone key is \"d16554\", it has no map number): Candle's own window opens on the dungeon and draws its map; nothing is marked (the page hands no spot) and nothing is said (S23, the review's must-fix)", function(pc, o)
    local NS = Scenes.realPage(pc, o, "dungeon", "d16554")
    for _ = 1, 4000 do
      if not NS.Wiki.work() then break end
      NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
    end
    local spec = ownMap(NS)
    if not spec then o.note = "the page of d16554 has no map block of its own in this data" return end
    show(pc, o, NS, spec)
    o.note = "the spec's zone is " .. tostring(spec.zone) .. ", map " .. tostring(spec.map) .. "; " .. tostring(o.note)
  end)

  Scenes.add("showonmap-ours-refused", "Show on map on the page of map 1430 (Deadwind Pass in the game; a map no zone record of ours names, so the stand-in has no name for it): nothing opens, the Compendium stays as it was, the chat says Candle has no map to open for it (S23)", function(pc, o)
    local NS = Scenes.realPage(pc, o, "place", 1430)
    local spec = pageSpec(NS) or { map = 1430, zone = "Deadwind Pass", label = "Deadwind Pass" }
    show(pc, o, NS, spec)
  end)
end
