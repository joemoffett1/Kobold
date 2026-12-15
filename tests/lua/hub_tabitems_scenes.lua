-- tests/lua/hub_tabitems_scenes.lua: the picture scenes of the Items tab under the map, design A (2026-12-14;
-- notes/hub-tab-items.md; the target: docs/work/kobolds-compendium/prototype/tools/shots/shelf_items_A_city.png and
-- shelf_items_A_wild.png). Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub).
-- Each scene builds the REAL shelf (HubShelf.lua, HubShelfData.lua) in the shelf's box with the Items tab chosen and
-- its body (HubTabItems.lua) drawn from the SHIPPED data: the zone job is stepped to its end first (or not, for the
-- "still reading" scene). Box sizes: 900 x 246 (the body 900 x 218 under the 28 high tab strip, the owner's default)
-- and 738 x 180 (the body 738 x 152, a small window). Nothing here has been seen in game.
return function(Scenes)
  local function load(NS, o)
    -- until the .toc lists them: the two files loaded here, logic first, as the game would
    if NS.HubTabItemsData == nil then dofile(o.dir .. "/HubTabItemsData.lua") end
    if NS.HubTabItems == nil then dofile(o.dir .. "/HubTabItems.lua") end
  end

  -- the shelf with the Items tab, zone `zone`; want: w, h, wide, steps (nil: to the end), chip, groups, scroll, hover,
  -- job (a made-up job answered for every zone)
  local function shelf(pc, o, zone, want)
    o.screen = Scenes.HUB_SCREEN
    if want.wide then for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * want.wide end end
    local NS = Scenes.boot(pc, o)
    -- every Kobold DB part the zone job reads (the Compendium part is not loaded by default in a picture)
    local kdb = pc.kdb or pc.client.kdb
    for _, p in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_Compendium" }) do pcall(kdb.part, p) end
    load(NS, o)
    -- the picture's stand-in answers white for every quality; the game answers its own colours (Skin.QUALITY are
    -- Candle's fall back of the same colours): a picture-only stand-in so the names show their quality
    if type(C_Item) == "table" then
      C_Item.GetItemQualityColor = function(q) local c = NS.Skin.QUALITY[q] or NS.Skin.QUALITY[1] return c[1], c[2], c[3] end
    end
    local T, HZ = NS.HubTabItemsData, NS.HubZoneJob
    T.reset()
    HZ.setClock(false)
    if want.job then
      local job = want.job(NS)
      HZ.start = function() return job end
      HZ.peek = function() return job end
    end
    local box = Scenes.hubBox(NS, "shelf", "KoboldsCandleHubTabItemsScene")
    local w, h = want.w or 900, want.h or 246
    box:SetSize(w, h)
    local st = { zone = zone, open = false }
    function st:openQuest(id) self.sel, self.open = id, true end
    function st:back() self.open = false end
    local frame
    local host = { state = st, env = function() return {} end, view = function() return "zone" end,
      dirty = function(key) if key == "shelf" and frame then NS.HubShelf.paint(frame) end end }
    NS.Hub.host(host)
    NS.Hub.setTab("item")
    -- the zone's reading, as the shelf's own pump would do it frame by frame
    NS.HubShelfData.model(st, {}, "item")
    local n, limit = 0, want.steps or 20000
    while n < limit and NS.HubShelfData.step() do n = n + 1 end
    if want.steps then NS.HubShelfData.step = function() return false end end    -- held mid-way
    if want.chip then T.setChip(want.chip) end
    for _, g in ipairs(want.groups or {}) do T.toggle(g, true) end
    frame = NS.HubShelf.build(box, host)
    NS.HubShelf.layout(frame, w, h)
    NS.HubShelf.paint(frame)
    local v = NS.HubShelf.view(frame)
    local bv = v.bodyFrame and NS.HubTabItems.view(v.bodyFrame) or nil
    if want.scroll and v.bodyFrame then NS.HubTabItems.scroll(v.bodyFrame, want.scroll) end
    if want.hover and bv then
      local rec = NS.HubTabItems.record(v.bodyFrame)
      local row = rec.rows[want.hover]
      if row then row.hoverFill:Show() end
    end
    o.window = box
    local first = bv and bv.rows[1]
    local chips = {}
    for _, c in ipairs(bv and bv.chips or {}) do chips[#chips + 1] = c.text .. (c.on and "*" or "") end
    local offs = {}
    for _, c in ipairs(bv and bv.offs or {}) do offs[#offs + 1] = c.text .. (c.on and "*" or "") end
    o.note = ("box %d x %d; body %s; steps %d; tab %s; chips (%d lines): %s; left out: %s; rows %s of %s from %s, %s shown; line: %s; first row: %s")
      :format(w, h, tostring(v.body), n, tostring(v.tab), bv and bv.lines or 0, table.concat(chips, " | "),
        table.concat(offs, " | "), tostring(bv and bv.fit), tostring(bv and bv.total), tostring(bv and bv.first),
        tostring(bv and #bv.rows), tostring(bv and bv.message),
        first and (tostring(first.name) .. " / " .. tostring(first.chip) .. " " .. tostring(first.who) .. " " .. tostring(first.num)) or "none")
    return NS, frame, v
  end

  Scenes.add("hub-tabitems-city", "the Items tab, design A, Undercity at the owner's default size (body 900 x 218): the category chips with their counts, one real item a row (icon, name in its quality's colour, kind, SOLD and who, price), the hint and the left-out groups at the foot (shipped data)", function(pc, o)
    shelf(pc, o, "m1458", { hover = 3 })
  end)
  Scenes.add("hub-tabitems-city-small", "the Items tab, Undercity in a small window (body 738 x 152): short chip words, no kind and no pays column, the short hint", function(pc, o)
    shelf(pc, o, "m1458", { w = 738, h = 180 })
  end)
  Scenes.add("hub-tabitems-wild", "the Items tab, Western Plaguelands (a wild zone) at 900 x 218: drops first, DROP and who with +N, the chance (gold from 25%), what a vendor pays", function(pc, o)
    shelf(pc, o, "m1422", {})
  end)
  Scenes.add("hub-tabitems-wild-small", "the Items tab, The Barrens at 738 x 152 (the worst zone: 1,356 items uncut)", function(pc, o)
    shelf(pc, o, "m1413", { w = 738, h = 180 })
  end)
  Scenes.add("hub-tabitems-recipes", "the Items tab, The Barrens, the Recipes chip pressed and the rare drops switched on (the chip's box filled), scrolled 30 rows", function(pc, o)
    shelf(pc, o, "m1413", { chip = "recipe", groups = { "rare" }, scroll = 30 })
  end)
  Scenes.add("hub-tabitems-world", "the Items tab, Western Plaguelands with World drops pressed on (review MF2): the world drops listed among the rest, each with a DROP box saying \"world drop\" and the data's level", function(pc, o)
    shelf(pc, o, "m1422", { chip = "recipe", groups = { "world" } })
  end)
  Scenes.add("hub-tabitems-same-names", "the Items tab, Orgrimmar's Gear chip, scrolled to Sergeant Ba'sha's goods (review SI2): same-named items told apart by a tag after the name", function(pc, o)
    shelf(pc, o, "m1454", { chip = "gear", scroll = 170 })
  end)
  Scenes.add("hub-tabitems-wide-font", "the Items tab, Undercity at 738 x 152 with every text measured 50% wider (the owner's wider font): the chips wrap to a second line, names and sources cut by the game, nothing overlaps", function(pc, o)
    shelf(pc, o, "m1458", { w = 738, h = 180, wide = 1.5 })
  end)
  Scenes.add("hub-tabitems-wide-font-900", "the Items tab, Western Plaguelands at 900 x 218 with every text measured 50% wider", function(pc, o)
    shelf(pc, o, "m1422", { wide = 1.5 })
  end)
  Scenes.add("hub-tabitems-reading", "the Items tab while the zone's items are still worked out (The Barrens, held after 20 slices): no chips, the waiting line with how far it is", function(pc, o)
    shelf(pc, o, "m1413", { steps = 20 })
  end)
  Scenes.add("hub-tabitems-empty", "the Items tab on a zone with no item known (a made-up finished job with nothing in it): one plain sentence, never a blank box", function(pc, o)
    shelf(pc, o, "m1458", { job = function(NS)
      local T = NS.HubTabItemsData
      local tab = T.begin({ map = 1458 })
      T.step(tab)
      return { ready = true, map = 1458, done = 0, total = 0, all = {}, items = {}, profs = {}, tab = tab }
    end })
  end)
end
