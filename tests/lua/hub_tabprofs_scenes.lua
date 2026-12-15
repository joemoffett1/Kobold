-- tests/lua/hub_tabprofs_scenes.lua: the Professions tab of the shelf under the map, design A (2026-12-14;
-- notes/hub-tab-profs.md): a row of the twelve profession icons, the picked one's trainers and recipes (or what to
-- gather) under it. Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub). The REAL shelf (HubShelf.lua, its
-- "Bodies" seam) in a box of the body's size plus the tab strip, on a stand-in host whose model says "prof"; the body
-- reads the REAL data (the zone job, WikiProfData, the Items and Compendium parts). The character's skills are the
-- prototype's: Alchemy 212, Herbalism 245, Cooking 130, First Aid 225. Compare with
-- docs/work/kobolds-compendium/prototype/tools/shots/shelf_professions_A_city.png and shelf_professions_A_wild.png.
-- Not seen in game.
return function(Scenes)
  local function isTable(x) return type(x) == "table" end
  local SKILLS = { [171] = 212, [182] = 245, [185] = 130, [129] = 225 }

  local function loadOurs(o)
    local NS = KoboldsCandleNS
    for _, f in ipairs({ "HubTabProfsData.lua", "HubTabProfs.lua" }) do
      local key = f == "HubTabProfs.lua" and "HubTabProfs" or "HubTabProfsData"
      if NS[key] == nil then
        local chunk = assert(loadfile(o.dir .. "/" .. f))
        chunk("KoboldsCandle", NS)
      end
    end
  end

  -- want: zone, w, h (the BODY's size), env (else the prototype's skills), pick (a profession id), first (paint once
  -- only: the "still reading" state), wide (every text measured that much wider)
  local function scene(pc, o, want)
    o.screen = Scenes.HUB_SCREEN
    if want.wide then
      for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * want.wide end
    end
    local NS = Scenes.boot(pc, o)
    local kdb = pc.kdb or pc.client.kdb
    kdb.load(true)
    for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
      for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
        local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
        if chunk then pcall(chunk, name, {}) end
      end
    end
    loadOurs(o)
    local P, D, HS = NS.HubTabProfs, NS.HubTabProfsData, NS.HubShelf
    D.reset()
    if NS.HubZoneJob and NS.HubZoneJob.setClock then NS.HubZoneJob.setClock(false) end
    if want.pick then D.pick(want.pick) end
    local w, bodyH = want.w or 900, want.h or 218
    local h = bodyH + HS.SIZE.tabs
    local box = CreateFrame("Frame", "KoboldsCandleProfsScene", UIParent)
    box:SetSize(w, h)
    box:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 81, -537)
    NS.Skin.rect(box, NS.Skin.C.hubWin, "BACKGROUND"):SetAllPoints(box)
    local SD = NS.HubShelfData
    local zone = want.zone or "m1458"
    SD.model = function(state, env, tabKey)
      local tabs = {}
      for i, k in ipairs(SD.TABS) do tabs[i] = { key = k, label = SD.LABELS[k], n = (k == "prof") and nil or 0, ready = true } end
      return { zone = zone, map = tonumber(zone:match("%d+")), tab = "prof", tabs = tabs, columns = SD.columns("prof"),
        rows = {}, ready = true, empty = "Nothing here." }
    end
    SD.step = function() return false end
    local env = want.env or { skill = SKILLS, skillAll = true }
    local st = { zone = zone, open = false }
    function st:back() self.open = false end
    local frame
    local host = { state = st, env = function() return env end, view = function() return "zone" end,
      dirty = function(key) if key == "shelf" and frame then HS.paint(frame, nil, env) end end }
    NS.Hub.host(host)
    NS.Hub.setTab("prof")
    frame = HS.build(box, host)
    HS.layout(frame, w, h)
    HS.paint(frame, nil, env)
    local v = HS.view(frame)
    local n = 0
    if not want.first then
      while P.busy({ zone = zone }) and n < 2000 do
        HS.paint(frame, nil, env)
        n = n + 1
      end
      HS.paint(frame, nil, env)
    end
    v = HS.view(frame)
    local pv = v.bodyFrame and P.view(v.bodyFrame)
    o.window = box
    local cells = {}
    for _, c in ipairs(pv and pv.cells or {}) do
      cells[#cells + 1] = tostring(c.label) .. "=" .. tostring(c.count) .. (c.ring and "(ring)" or "") .. (c.lit and "(lit)" or "")
    end
    local function rows(col)
      local out = {}
      for _, r in ipairs(col and col.rows or {}) do
        out[#out + 1] = tostring(r.name) .. " [" .. tostring(r.need) .. (r.price and ("; " .. r.price) or "") .. (r.who and ("; " .. r.who) or "") .. "]"
      end
      return table.concat(out, " | ")
    end
    local L, R = pv and pv.cols.left, pv and pv.cols.right
    o.note = ("body %s (%s x %s), %d paints after the first; fit %s rows; cells: %s; open %s; message %s; left %s w%s: %s; right %s w%s: %s%s; frames %s")
      :format(tostring(v.body), w, bodyH, n, tostring(pv and pv.fit), table.concat(cells, " "), tostring(pv and pv.open),
        tostring(pv and pv.message), tostring(L and L.head), tostring(L and L.w), rows(L), tostring(R and R.head),
        tostring(R and R.w), rows(R), (R and R.note) and (" (" .. R.note .. ")") or "", tostring(pv and pv.made))
    return NS, frame
  end

  Scenes.add("hub-tabprofs-city", "the Professions tab (design A) in Undercity at the owner's default, the body 900 x 218: the twelve icons with their counts, the player's four ringed with their skill, Cooking open with no click (the one of theirs with the most here); its trainer at the left, its recipes at the right", function(pc, o)
    scene(pc, o, { zone = "m1458" })
  end)
  Scenes.add("hub-tabprofs-city-small", "the same in a small window: the body 738 x 152 (three whole rows a column; the seller's column given up, in the tooltip)", function(pc, o)
    scene(pc, o, { zone = "m1458", w = 738, h = 152 })
  end)
  Scenes.add("hub-tabprofs-wild", "Western Plaguelands (a wild zone), 900 x 218: Herbalism open with no click (the one the player gathers with here): no trainer, so the herbs take the whole width (the sentence in the head); needs in green or red by the player's 245", function(pc, o)
    scene(pc, o, { zone = "m1422" })
  end)
  Scenes.add("hub-tabprofs-wild-small", "Western Plaguelands at 738 x 152", function(pc, o)
    scene(pc, o, { zone = "m1422", w = 738, h = 152 })
  end)
  Scenes.add("hub-tabprofs-none", "Undercity for a player with NO profession: no ring, nothing red, the first profession with something here (Alchemy) open", function(pc, o)
    scene(pc, o, { zone = "m1458", env = { skill = {}, skillAll = true } })
  end)
  Scenes.add("hub-tabprofs-unknown", "Undercity before the game has told the skills (no env.skill): no ring, no green or red, Alchemy open", function(pc, o)
    scene(pc, o, { zone = "m1458", env = {} })
  end)
  Scenes.add("hub-tabprofs-nothing", "Fishing picked, in Western Plaguelands where nothing is known for it: the one calm line", function(pc, o)
    scene(pc, o, { zone = "m1422", pick = 356 })
  end)
  Scenes.add("hub-tabprofs-reading", "the first paint in The Barrens: the zone still being read (icons with no numbers, one line)", function(pc, o)
    scene(pc, o, { zone = "m1413", first = true })
  end)
  Scenes.add("hub-tabprofs-barrens", "The Barrens, Leatherworking picked: many recipes, sold and dropped; sellers named \"+N\"", function(pc, o)
    scene(pc, o, { zone = "m1413", pick = 165 })
  end)
  Scenes.add("hub-tabprofs-wide-font", "Undercity, Alchemy picked, every text measured 50% wider (the owner's wider face): labels fall back to short names, names cut by their boxes", function(pc, o)
    scene(pc, o, { zone = "m1458", pick = 171, wide = 1.5 })
  end)
  Scenes.add("hub-tabprofs-wide-font-small", "the same at 738 x 152", function(pc, o)
    scene(pc, o, { zone = "m1458", pick = 171, wide = 1.5, w = 738, h = 152 })
  end)
end
