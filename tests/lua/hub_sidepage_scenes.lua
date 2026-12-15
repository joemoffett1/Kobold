-- tests/lua/hub_sidepage_scenes.lua: a monster beside the map (slice S25, ticket M1-076, 2026-12-14;
-- notes/hub-side-page.md). The whole window as S11's hub-a draws it (Scenes.hubWhole, hub_whole_scenes.lua: the real
-- data, a level 57 Horde in Western Plaguelands), the shelf on its Monsters tab, a row picked, the monster small in the
-- side column. No mock-up picture of this view exists: it is checked against hub-a-spec.md part 14 (the mock-up's
-- compactPage()). Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub). Not seen in game.
return function(Scenes)
  local function isTable(x) return type(x) == "table" end

  local function sideFrame(NS)
    local b = NS.Window.built and NS.Window.built()
    local r = b and b.hub and b.hub.slots and b.hub.slots.sidePage
    return r and r.frame or nil
  end
  -- the side page's own slices, as its frames would step them, until its data is in
  local function fill(NS)
    local f = sideFrame(NS)
    for _ = 1, 4000 do
      if not (f and NS.HubSidePage.step(f, 0.3)) then break end
    end
  end
  local function mobRows(NS)
    NS.Hub.setTab("mob")
    for _ = 1, 400 do if not NS.HubShelfData.step() then break end end
    local m = NS.HubShelfData.model(NS.Window.state, NS.env(), "mob")
    return isTable(m) and isTable(m.rows) and m.rows or {}
  end
  local function pick(NS, row)
    if row then NS.Hub.select(row) end
    fill(NS)
  end
  local function say(NS)
    local f = sideFrame(NS)
    local v = f and NS.HubSidePage.viewOf(f)
    if not v then return "side page: none (side holds " .. tostring(NS.Window.sideHolds()) .. ")" end
    local parts = {}
    for _, s in ipairs(v.sections or {}) do
      parts[#parts + 1] = s.title .. " " .. s.rows .. (s.loading and " loading" or "") .. (s.empty and (" '" .. s.empty .. "'") or "")
        .. (s.none and (" left out: '" .. tostring(s.none) .. "'") or "") .. (s.more and (" [" .. s.more .. "]") or "")
    end
    parts[#parts + 1] = "Facts " .. #(v.facts or {}) .. ", notes " .. #(v.notes or {})
    return ("side holds %s; side page %s, %s; %s; ready %s; content %d wide; scrolled %d of %d"):format(
      tostring(NS.Window.sideHolds()), tostring(v.key), tostring(v.title), table.concat(parts, ", "), tostring(v.ready),
      v.cw or 0, v.off or 0, v.total or 0)
  end
  local function whole(pc, o, spec)
    spec = spec or {}
    local after = spec.after
    spec.after = function(NS) after(NS) end
    spec.say = say
    return Scenes.hubWhole(pc, o, spec)
  end

  Scenes.add("hub-a-monster", "A MONSTER BESIDE THE MAP (S25): the whole window, the Monsters tab, its first row picked, that monster small in the side column (hub-a-spec.md part 14, without \"worth a kill\")", function(pc, o)
    whole(pc, o, { after = function(NS) pick(NS, mobRows(NS)[1]) end })
  end)

  Scenes.add("hub-a-monster-min", "a monster beside the map at the window's smallest, 940 x 560 (S25)", function(pc, o)
    whole(pc, o, { w = 940, h = 560, after = function(NS) pick(NS, mobRows(NS)[1]) end })
  end)

  Scenes.add("hub-a-monster-none", "a monster with no drops and no quests at the side (the first such row of the zone's Monsters tab) (S25)", function(pc, o)
    whole(pc, o, { after = function(NS)
      local WD, WC = NS.WikiData, NS.WikiCreature
      local found
      for _, row in ipairs(mobRows(NS)) do
        local f = WD.creature(tonumber(row.id), { now = true, side = WC.side() })
        -- a monster (friendly to neither side: WikiCreature.sideOf answers nothing), not a person of the zone
        local hostile = isTable(f) and f.name and not (type(WC.sideOf) == "function" and WC.sideOf(f))
        if hostile and #(f.drops or {}) == 0 and #(f.quests or {}) == 0 then found = row break end
      end
      pick(NS, found or mobRows(NS)[1])
    end })
  end)

  Scenes.add("hub-a-monster-many", "a monster with very many drops (Wrathtail Sea Witch, 187 drop lines), \"show all\" pressed and scrolled down (S25)", function(pc, o)
    whole(pc, o, { after = function(NS)
      mobRows(NS)
      pick(NS, { kind = "creature", id = 3715, name = "Wrathtail Sea Witch", link = { kind = "creature", id = 3715 } })
      local f = sideFrame(NS)
      local v = f and NS.HubSidePage.viewOf(f)
      for _, it in ipairs(v and v.items or {}) do
        if it.kind == "more" then NS.HubSidePage.pressMore(f, it.more) break end
      end
      fill(NS)
      local obj = NS.HubSidePage.objOf(f)
      if obj then obj:Scroll(520) end
    end })
  end)

  Scenes.add("hub-a-monster-wide-font", "a monster beside the map with every text measured 50% wider (the owner's wider face) (S25)", function(pc, o)
    whole(pc, o, { wide = 1.5, after = function(NS) pick(NS, mobRows(NS)[1]) end })
  end)
end
