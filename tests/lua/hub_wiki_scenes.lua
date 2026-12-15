-- tests/lua/hub_wiki_scenes.lua: the picture scenes of slice S07 of the one-window plan (2026-12-13; ticket M1-066,
-- notes/hub-wiki-view.md): with the hub ON a wiki page is drawn inside Candle's own window (its "wiki" view), the
-- Browse tree at its left, and the old Compendium frame is never shown.
-- Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that takes Scenes.
--   python tools/picture.py hub-page-creature --under docs/work/kobolds-compendium/prototype/tools/shots/creatures_1.png
--   python tools/picture.py hub-page-item     --under docs/work/kobolds-compendium/prototype/tools/shots/items_1.png
--   python tools/picture.py hub-page-zone     --under docs/work/kobolds-compendium/prototype/tools/shots/places_1.png
--   python tools/picture.py hub-page-home
-- The screen is the mock-up picture's (Scenes.HUB_SCREEN, 1360 x 880 at scale 1) and the window is saved at the
-- mock-up's place and size (80, 60; 1200 x 740), so the picture lies over the mock-up's. The window's skeleton
-- (S01a) and the hub's top bar (S02) are drawn around the view; only the area under the bar is this slice's. The
-- real data (Kobold DB's parts), as the compendium-* scenes use it.
-- Not seen in game.
return function(Scenes)
  local function isTable(x) return type(x) == "table" end
  local W = { r = 1, g = 1, b = 1 }
  local ROBE_TIP = { { leftText = "Robe of the Archmage", leftColor = { r = 0.64, g = 0.21, b = 0.93 } },
    { leftText = "Binds when equipped", leftColor = W }, { leftText = "Chest", leftColor = W, rightText = "Cloth", rightColor = W },
    { leftText = "84 Armor", leftColor = W }, { leftText = "+12 Intellect", leftColor = W },
    { leftText = "Durability 80 / 80", leftColor = W }, { leftText = "Requires Level 57", leftColor = W } }

  -- what the scene drew, in words: the window's view, the wiki view's page, tree and crumbs, the old frame
  local function note(NS, extra)
    local Win, V = NS.Window, NS.WikiView
    local v = V.view or {}
    local p = v.page or {}
    local cur = Win.currentView and Win.currentView().key
    local old = rawget(_G, "KoboldsCompendiumWindow")
    local tree = {}
    for _, r in ipairs(v.tree or {}) do if r.shown then tree[#tree + 1] = (r.cur and "*" or "") .. r.title end end
    local pv = V.page or {}
    return "view " .. tostring(cur) .. "; page " .. tostring(p.title) .. " " .. tostring(pv.w) .. " x " .. tostring(pv.h)
      .. "; tree " .. (v.noTree and "none" or ((v.shut and "shut; " or "") .. #tree .. " lines: " .. table.concat(tree, ", ")))
      .. "; crumbs " .. table.concat(v.crumbs or {}, " > ") .. "; back " .. tostring(v.back)
      .. "; maps on the page " .. #(p.maps or {}) .. "; loading " .. tostring(p.loading)
      .. "; the old Compendium frame " .. ((old and old:IsShown()) and "SHOWN" or "not shown")
      .. "; window views " .. (function() local k = {} for _, x in ipairs(Win.views()) do k[#k + 1] = x.key end return table.concat(k, ",") end)()
      .. (extra and ("; " .. extra) or "")
  end

  -- boots on the mock-up's screen, the window saved at the mock-up's place, the hub on, Kobold DB's parts loaded;
  -- then opens the page through the Compendium's own name (the facade) and lets its data fill in
  local function hubPage(pc, o, kind, id, opts)
    opts = opts or {}
    o.screen = Scenes.HUB_SCREEN
    if opts.model then pc.modelFiles[id] = 123456 end
    local NS = Scenes.boot(pc, o)
    local kdb = pc.kdb or pc.client.kdb
    kdb.load(true)
    for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
      for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
        local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
        if chunk then pcall(chunk, name, {}) end
      end
    end
    local ci = rawget(_G, "C_Item")
    if isTable(ci) then
      ci.GetItemQualityColor = function(q) local c = NS.Skin.QUALITY[q] or NS.Skin.QUALITY[1] return c[1], c[2], c[3] end
    end
    if opts.tip then
      _G.C_TooltipInfo = _G.C_TooltipInfo or {}
      _G.C_TooltipInfo.GetItemByID = function() return { lines = opts.tip } end
    end
    local s = NS.settings()
    s.candleWin = { w = Scenes.HUB_SCREEN.w - 2 * Scenes.HUB_AT.x, h = Scenes.HUB_SCREEN.h - 2 * Scenes.HUB_AT.y,
      x = Scenes.HUB_AT.x, y = Scenes.HUB_SCREEN.h - Scenes.HUB_AT.y }
    NS.Hub.set(true)
    if opts.before then opts.before(NS) end
    NS.Compendium.open(kind, id)
    for _ = 1, 4000 do
      if not NS.Wiki.work() then break end
      NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
    end
    pc.client.tick(1.5)
    o.window = NS.Window.frame()
    o.note = note(NS)
    return NS
  end

  Scenes.add("hub-page-creature", "the hub on: the real creature page of Scarlet Spellbinder (4494) INSIDE Candle's window, on its wiki view; the Browse tree at the left (Map first, NPCs and monsters open on the page's own line), the page with its small map in the info box; the old Compendium frame not shown (S07; lay it over creatures_1.png; the hub's top bar of S02 above it)", function(pc, o)
    hubPage(pc, o, "creature", 4494, { model = true })
  end)

  Scenes.add("hub-page-item", "the hub on: the real gear page of Robe of the Archmage (14152) inside Candle's window, the tree open on Items and gear (S07; lay it over items_1.png)", function(pc, o)
    hubPage(pc, o, "item", 14152, { tip = ROBE_TIP })
  end)

  Scenes.add("hub-page-zone", "the hub on: the zone page of Western Plaguelands (1422, where \"About this zone\" lands) inside Candle's window, the tree open on Places (S07; lay it over places_1.png)", function(pc, o)
    hubPage(pc, o, "place", 1422)
  end)

  Scenes.add("hub-page-home", "the hub on: the Compendium's home page inside Candle's window: no Browse tree (the spec, part 6: Home has none), the doors over the whole width (S07)", function(pc, o)
    hubPage(pc, o, "home", nil)
  end)

  Scenes.add("hub-page-tree-shut", "the hub on: the creature page with the Browse tree folded to its 26 wide strip; the page takes the width (S07)", function(pc, o)
    local NS = hubPage(pc, o, "creature", 4494)
    NS.Wiki.setTreeShut(true)
    o.note = note(NS)
  end)

  Scenes.add("hub-page-back", "the hub on: the creature page scrolled, then the tree's Map line (the window's map), then Back: the same page at the same scroll place (S07)", function(pc, o)
    local NS = hubPage(pc, o, "creature", 4494)
    local page = NS.WikiView.page
    page:Scroll(300)
    local before = page.scroll
    NS.Compendium.map()
    local onMap = NS.Window.currentView().key
    NS.Hub.back()
    pc.client.tick(0.5)
    o.note = note(NS, "scroll " .. tostring(before) .. " -> map (" .. tostring(onMap) .. ") -> Back: scroll " .. tostring(page.scroll))
  end)
end
