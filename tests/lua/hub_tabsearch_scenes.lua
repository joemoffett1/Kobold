-- tests/lua/hub_tabsearch_scenes.lua: the picture scenes of a tab's own search box on the shelf (M1-088;
-- notes/hub-tab-search.md). Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that
-- takes Scenes. Each scene: the mock-up's screen, the addon booted (a level 53 Horde character), the REAL shelf in a box
-- where the shelf sits in hub_0.png, on a stand-in host, a tab chosen and its search text set as typed (the shelf's own
-- state, HubShelf.finds), the REAL shelf data stepped until ready. Nothing here has been seen in game.
return function(Scenes)
  local ZONES = { wild = "m1422", city = "m1458" }

  local function stepAll(NS, st, env, tab)
    local H = NS.HubShelfData
    H.model(st, env, tab)
    for _ = 1, 3000 do
      local more = H.step()
      if not more then break end
    end
  end

  local function scene(pc, o, want)
    o.screen = Scenes.HUB_SCREEN
    if want.wide then for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * want.wide end end
    local NS = Scenes.boot(pc, o, function(state) state.player.level = 53 end)
    local kdb = pc.kdb or pc.client.kdb
    for _, part in ipairs({ "KoboldDB_Compendium", "KoboldDB_World", "KoboldDB_Items", "KoboldDB_Crafts" }) do pcall(kdb.part, part) end
    local HS = NS.HubShelf
    local w, bodyH = want.w or 900, want.h or 218
    local box = Scenes.hubBox(NS, "shelf", "KoboldsCandleHubSearchScene")
    box:SetSize(w, bodyH + HS.SIZE.tabs)
    local env = { side = "H", level = 53, trivial = 9, log = {} }
    local st = { zone = ZONES[want.zone or "wild"], open = false }
    function st:openQuest(id) self.sel, self.open = id, true end
    function st:back() self.open = false end
    local shelf
    local host = { state = st, env = function() return env end, view = function() return "zone" end,
      dirty = function(key) if key == "shelf" and shelf then HS.paint(shelf) end end }
    NS.Hub.host(host)
    NS.Hub.setTab(want.tab)
    NS.HubShelfData.forget()
    for k in pairs(HS.finds) do HS.finds[k] = nil end
    HS.finds[want.tab] = want.text
    stepAll(NS, st, env, want.tab)
    shelf = HS.build(box, host)
    HS.layout(shelf, w, bodyH + HS.SIZE.tabs)
    HS.paint(shelf)
    -- the bodies' own sliced work (the zone job, the kinds a search reads), a paint a frame
    local v = HS.view(shelf)
    for _ = 1, 120 do
      v = HS.view(shelf)
      if v.body == "mob" and v.bodyFrame and NS.HubTabMonsters then NS.HubTabMonsters.pump(v.bodyFrame) end
      NS.HubShelfData.step()
      HS.paint(shelf)
    end
    HS.paint(shelf)
    v = HS.view(shelf)
    o.window = box
    local tabs = {}
    for _, t in ipairs(v.tabs or {}) do if t.key == want.tab then tabs[#tabs + 1] = t.text end end
    local f = v.find or {}
    o.note = ("box %d x %d; tab %s: %s; box shown %s at x %s y %s w %s; text %q; nothing: %s")
      :format(w, bodyH, want.tab, table.concat(tabs, ","), tostring(f.shown), tostring(f.x), tostring(f.y), tostring(f.w),
        tostring(want.text), tostring(v.nothing and v.nothing.text))
  end

  Scenes.add("hub-tabsearch-monsters", "Monsters in Western Plaguelands with \"scarlet\" typed in the tab's own box (the bar's right end): only the Scarlet tiles, the tab says matches / all", function(pc, o)
    scene(pc, o, { tab = "mob", text = "scarlet" })
  end)
  Scenes.add("hub-tabsearch-monsters-small", "the same at the small window's 738 x 152", function(pc, o)
    scene(pc, o, { tab = "mob", text = "scarlet", w = 738, h = 152 })
  end)
  Scenes.add("hub-tabsearch-monsters-wide", "the same at 738 x 152 with every text 50% wider (the owner's wider face)", function(pc, o)
    scene(pc, o, { tab = "mob", text = "scarlet", w = 738, h = 152, wide = 1.5 })
  end)
  Scenes.add("hub-tabsearch-items", "Items in Western Plaguelands with \"scarlet\" typed: the items named so or dropped by a Scarlet, the box at the chips line's right end", function(pc, o)
    scene(pc, o, { tab = "item", text = "scarlet" })
  end)
  Scenes.add("hub-tabsearch-items-small", "Items with \"scarlet\" at 738 x 152", function(pc, o)
    scene(pc, o, { tab = "item", text = "scarlet", w = 738, h = 152 })
  end)
  Scenes.add("hub-tabsearch-take", "You can take, Western Plaguelands, \"the\" typed: the box at the status chips band's right end, the Can take chip says matches / all, no group folded", function(pc, o)
    scene(pc, o, { tab = "take", text = "the" })
  end)
  Scenes.add("hub-tabsearch-take-small", "You can take with \"the\" at 738 x 152", function(pc, o)
    scene(pc, o, { tab = "take", text = "the", w = 738, h = 152 })
  end)
  Scenes.add("hub-tabsearch-take-wide", "You can take with \"the\" at 738 x 152, every text 50% wider", function(pc, o)
    scene(pc, o, { tab = "take", text = "the", w = 738, h = 152, wide = 1.5 })
  end)
  Scenes.add("hub-tabsearch-npc", "NPCs in Western Plaguelands with \"quest\" typed (matched by what they do): the box on the column head's right end, the titles under it give way", function(pc, o)
    scene(pc, o, { tab = "npc", text = "quest" })
  end)
  Scenes.add("hub-tabsearch-empty", "You can take with \"zzqx\" typed: nothing matches, the line and its clear", function(pc, o)
    scene(pc, o, { tab = "take", text = "zzqx" })
  end)
  Scenes.add("hub-tabsearch-empty-monsters", "Monsters with \"zzqx\" typed: nothing matches, the line under the bar", function(pc, o)
    scene(pc, o, { tab = "mob", text = "zzqx", w = 738, h = 152 })
  end)
  Scenes.add("hub-tabsearch-profs", "Professions in Western Plaguelands with \"potion\" typed: the box on the columns' head", function(pc, o)
    scene(pc, o, { tab = "prof", text = "potion" })
  end)
  Scenes.add("hub-tabsearch-profs-hint", "Professions in Western Plaguelands, nothing typed: the box says \"Search this profession\" (review M2: it narrows the profession open)", function(pc, o)
    scene(pc, o, { tab = "prof", text = "" })
  end)
end
