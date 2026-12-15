-- tests/lua/hub_bar_scenes.lua: the picture scenes of slice S02 of the one-window plan (2026-12-13; notes/hub-bar.md):
-- the hub's top bar on its own, in a box where the bar sits in the mock-up's hub_0.png (Scenes.hubBox, 81, 61, 1198
-- x 52), so the whole mock-up picture can be laid under it:
--   python tools/picture.py hub-bar-map --under ../docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png --opacity 0.5
-- Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that takes Scenes.
-- The host is a stand-in (the window's seams are slice S01a's): a State of its own on the zone named, the view named.
-- Not seen in game.
return function(Scenes)
  local LONG = { "Classes and races of the whole world", "Dungeons and raids of Eastern Kingdoms",
    "The Scarlet Monastery and its Cathedral", "Scarlet Commander Mograine's Quarters", "High Inquisitor Whitemane's Chapel" }

  -- the bar built in its box, on a stand-in host; want = { zone, view, model = fn(model) -> model }
  local function bar(NS, o, want)
    local st = NS.State.new({ searchView = function() return "search" end })
    st:start(want.zone or "m1422")
    st.view = want.view or "zone"
    local host = {
      state = st,
      env = function() return NS.env() end,
      view = function() return st.view end,
      showView = function(key) st:setView(key) return true end,
      openZone = function(key) st:setZone(key, "pick") return true end,
      show = function() return true end,
      shown = function() return true end,
      dirty = function() end,
    }
    NS.Hub.host(host)
    local box, r = Scenes.hubBox(NS, "bar", "KoboldsCandleHubBarScene")
    if want.w then                                    -- the bar of a window want.w wide (the hub's own rects)
      r = NS.Hub.rects(want.w, NS.Hub.SIZE.h).bar
      box:SetSize(r.w, r.h)
    end
    local slot = NS.Hub.slots().bar
    if not slot then error("the slot \"bar\" is not registered (HubBar.lua)") end
    local keep = NS.HubBarData.model
    if want.model then NS.HubBarData.model = function(h) return want.model(keep(h)) end end
    local f = slot.build(box, host)
    slot.layout(f, r.w, r.h)
    slot.paint(f, nil, NS.env())
    NS.HubBarData.model = keep
    local v = NS.HubBar.view
    local cr = {}
    for i, c in ipairs(v.crumbs or {}) do
      cr[i] = tostring(c.text) .. (c.open and "" or " (text)") .. (c.cut and string.format(" cut to %d", c.width or 0) or "")
    end
    o.note = "where " .. tostring(v.where) .. "; crumbs: " .. table.concat(cr, " > ") .. "; Back " .. tostring(v.back)
      .. ", Forward " .. tostring(v.forward) .. "; search box " .. tostring(v.boxW) .. " of " .. string.format("%.0f", v.room or 0)
      .. " (crumbs " .. string.format("%.0f", v.crumbsW or 0) .. ", their natural width " .. string.format("%.0f", v.natural or 0)
      .. "); " .. (v.about and ("\"" .. v.about .. "\"") or (v.map and ("\"" .. v.map .. "\"") or "no button")) .. ", Settings, Close"
    return f
  end

  local function wider(pc, by) for k, val in pairs(pc.TEXT.em) do pc.TEXT.em[k] = val * by end end

  Scenes.add("hub-bar-map", "the hub's top bar on the map of Western Plaguelands, where hub_0.png's bar is: the flame, Back and Forward, World > Eastern Kingdoms > Western Plaguelands with a small arrow after each, the search box over the spare width, \"About this zone\", Settings, Close (S02)", function(pc, o)
    o.screen = Scenes.HUB_SCREEN
    local NS = Scenes.boot(pc, o)
    bar(NS, o, { zone = "m1422" })
  end)

  Scenes.add("hub-bar-page", "the hub's top bar on a wiki page (the creature page of Scarlet Spellbinder, 4494): the page's own crumbs, the small search box, \"Map\" (S02; creatures_1.png's bar)", function(pc, o)
    o.screen = Scenes.HUB_SCREEN
    local NS = Scenes.realPage(pc, o, "creature", 4494, { compendium = true })
    if NS.Compendium.shown() then NS.Compendium.toggle(false) end   -- the old frame steps aside: the bar alone is drawn
    o.window = nil
    bar(NS, o, { zone = "m1422", view = "wiki" })
  end)

  Scenes.add("hub-bar-long", "the hub's top bar with five long crumbs: each is cut, the search box keeps its least width and nothing is drawn over it (S02)", function(pc, o)
    o.screen = Scenes.HUB_SCREEN
    local NS = Scenes.boot(pc, o)
    bar(NS, o, { zone = "m1422", model = function(m)
      m.crumbs = {}
      for i, s in ipairs(LONG) do
        m.crumbs[i] = { text = s, zone = (i < 5) and "m1422" or nil, open = i < 5, current = i == 5, menu = "zones" }
      end
      return m
    end })
  end)

  Scenes.add("hub-bar-kalimdor", "the hub's top bar on a Kalimdor zone: Kalimdor has no zone record of ours (the gap list, F13), so our map cannot show it and its crumb opens its Compendium page (place 1414, the atlas); World and the zone as usual (S02 fix round)", function(pc, o)
    o.screen = Scenes.HUB_SCREEN
    local NS = Scenes.boot(pc, o)
    local kz = "m1411"
    for _, k in ipairs({ "m1411", "m1413", "m1438" }) do
      if NS.DB.zone(k) and NS.WikiPlaceData.continentOf(k) == 1414 then kz = k break end
    end
    bar(NS, o, { zone = kz })
  end)

  Scenes.add("hub-bar-least", "the hub's top bar at the window's least width (940) with five long crumbs: cut, the box keeps its least width, nothing over it (S02 fix round)", function(pc, o)
    o.screen = Scenes.HUB_SCREEN
    local NS = Scenes.boot(pc, o)
    bar(NS, o, { zone = "m1422", model = function(m)
      m.crumbs = {}
      for i, s in ipairs(LONG) do
        m.crumbs[i] = { text = s, zone = (i < 5) and "m1422" or nil, open = i < 5, current = i == 5, menu = "zones" }
      end
      return m
    end, w = 940 })
  end)

  Scenes.add("hub-bar-view", "the hub's top bar on the Search view: one crumb, the small box, \"Map\" back (S02)", function(pc, o)
    o.screen = Scenes.HUB_SCREEN
    local NS = Scenes.boot(pc, o)
    bar(NS, o, { zone = "m1422", view = "search" })
  end)

  Scenes.add("hub-bar-wide-font", "the hub's top bar on the map with every text measured 50% wider (the owner's wider font, the plan's 7.3): the crumbs are anchored to each other and cut at the search box, never over it (S02)", function(pc, o)
    o.screen = Scenes.HUB_SCREEN
    wider(pc, 1.5)
    local NS = Scenes.boot(pc, o)
    bar(NS, o, { zone = "m1422" })
  end)

  -- (S12) a crumb's list open over the whole window (Scenes.hubWhole: the real data, hub on, the mock-up's size and
  -- place). No mock-up picture of an open list exists: compare with hub-a-spec.md part 4 (the plan's 7.2).
  -- swap: a continent's line pressed in the continents' list (the list swaps in place to its places)
  local function openList(level, typed, swap)
    return function(NS)
      local B = NS.HubBar.built()
      local p
      for _, q in ipairs(B and B.pieces or {}) do if q.crumb and q.crumb.level == level then p = q end end
      if not p then return end
      NS.HubBar.menuPress(p.crumb, p.arrow)
      if swap then NS.HubBar.menuSwap(swap) end
      for _ = 1, 2000 do if not NS.Counts.step() then break end end    -- the counts, as the frames would bring them
      if typed then
        local box = NS.HubBar.menuBox()
        box.HasFocus = function() return true end                       -- the player clicked the box
        box:SetText(typed)
        local fn = box:GetScript("OnTextChanged")
        if fn then fn(box, true) end
      end
    end
  end
  local function saysList(NS)
    local v = NS.HubBar.menuView
    local parts = {}
    for i, l in ipairs(v.lines or {}) do
      if i <= 8 then parts[#parts + 1] = (l.head and ("[" .. l.text .. "]") or (l.text .. (l.cur and "*" or "") .. (l.count and (" " .. l.count) or ""))) end
    end
    return ("list of %s shown %s at %s,%s %sx%s: %d of %d lines, %d drawn, off %d%s; first: %s"):format(tostring(v.crumb),
      tostring(NS.HubBar.menuShown()), tostring(v.x), tostring(v.y), tostring(v.w), tostring(v.h), v.total or 0, v.all or 0,
      v.rows or 0, v.off or 0, (v.typed and v.typed ~= "") and (", typed \"" .. v.typed .. "\"") or "", table.concat(parts, ", "))
  end
  local function wholeList(pc, o, spec)
    spec.say = saysList
    return Scenes.hubWhole(pc, o, spec)
  end
  Scenes.add("hub-bar-menu", "S12: the zone's small arrow pressed over the whole window (Western Plaguelands): Eastern Kingdoms' zones, then its dungeons and battlegrounds, each with its count; the zone gold; the narrowing box at the top; the list scrolls (no heading alone at its foot)", function(pc, o)
    wholeList(pc, o, { after = openList("zone") })
  end)
  Scenes.add("hub-bar-menu-continents", "S12 fix round: the continent's small arrow pressed: its siblings, the continents and Elsewhere (Eastern Kingdoms gold), each marked as opening a list", function(pc, o)
    wholeList(pc, o, { after = openList("continent") })
  end)
  Scenes.add("hub-bar-menu-continent-swap", "S12 fix round: from Western Plaguelands, the continent's arrow, then Kalimdor: the same list swapped to Kalimdor's places (\"Continents\" on top, \"About Kalimdor\" last)", function(pc, o)
    wholeList(pc, o, { after = openList("continent", nil, 1414) })
  end)
  Scenes.add("hub-bar-menu-world", "S12 fix round: World's small arrow pressed: every place, each continent a heading with its kinds under it; opened at the gold Western Plaguelands", function(pc, o)
    wholeList(pc, o, { after = openList("world") })
  end)
  Scenes.add("hub-bar-menu-min", "S12: the zone's list at the window's least size, 940 x 560: inside the window, it scrolls", function(pc, o)
    wholeList(pc, o, { w = 940, h = 560, after = openList("zone") })
  end)
  Scenes.add("hub-bar-menu-narrowed", "S12: two letters (\"we\") typed in the zone list's narrowing box: the names that hold them, each heading above its own; the list shrinks to them", function(pc, o)
    wholeList(pc, o, { after = openList("zone", "we") })
  end)
  Scenes.add("hub-bar-menu-wide-font", "S12: the zone's list with every text measured 50% wider (the owner's wider face): names cut at the count's left, never under it", function(pc, o)
    wholeList(pc, o, { wide = 1.5, after = openList("zone") })
  end)

  Scenes.add("hub-bar-long-wide-font", "five long crumbs with every text measured 50% wider: cut, the box keeps its least width (S02)", function(pc, o)
    o.screen = Scenes.HUB_SCREEN
    wider(pc, 1.5)
    local NS = Scenes.boot(pc, o)
    bar(NS, o, { zone = "m1422", model = function(m)
      m.crumbs = {}
      for i, s in ipairs(LONG) do
        m.crumbs[i] = { text = s, zone = (i < 5) and "m1422" or nil, open = i < 5, current = i == 5, menu = "zones" }
      end
      return m
    end })
  end)
end
