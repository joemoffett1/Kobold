-- tests/lua/hub_shelf_scenes.lua: the picture scenes of slice S04 of the one-window plan (ticket M1-063, 2026-12-13;
-- notes/hub-shelf.md): the shelf under the map, its tab strip and its one list. Loaded by tests/lua/picture_scenes.lua
-- (Scenes.loadHub): this chunk returns a function that takes Scenes.
--   python tools/picture.py hub-shelf-take --under ../docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png
-- Each scene sets the mock-up picture's screen (1360 x 880 at scale 1), boots the addon, and builds the shelf in a
-- box of its own where the shelf sits in hub_0.png (Scenes.hubBox: 81, 537, 788 x 262), on a stand-in host. The rows
-- are MADE-UP, shaped exactly as notes/hub.md's 3.3.4 says (the mock-up's own sample rows where it has them; some of
-- its facts are wrong on purpose, as the spec's part 5 says): nothing is read from the data and nothing has been seen
-- in game. The model's columns are the real HubShelfData.columns(tab).
return function(Scenes)
  local function isTable(x) return type(x) == "table" end

  -- the mock-up's take list (hub_0.png): name, colour, chain, level, from, where, xp, copper
  local TAKE = {
    { 5000, "The Scourge Cauldrons", "yellow", { at = 1, of = 5 }, 55, "High Executor Derrington", "The Bulwark", 6200, 12000 },
    { 5001, "A Plague Upon Thee", "orange", { at = 1, of = 3 }, 55, "Mickey Levine", "The Bulwark", 6200, 11000 },
    { 5002, "Unfinished Business", "yellow", { at = 1, of = 4 }, 56, "Kirsta Deepshadow", "Chillwind Camp", 6600, 13500 },
    { 5003, "Target: Felstone Field", "orange", { at = 2, of = 5 }, 55, "High Executor Derrington", "The Bulwark", 4100, 8000 },
    { 5004, "Bone Fragments (repeatable)", "blue", nil, 60, "Argent Officer Garush", "The Bulwark", nil, nil },
    { 5005, "Auntie Marlene", "yellow", { at = 1, of = 6 }, 56, "Janice Felstone", "Felstone Field", 3300, 6000 },
    { 5006, "Better Late Than Never", "yellow", nil, 54, "Janice Felstone", "Felstone Field", 5100, 5000 },
    -- two quests of one name (2026-12-14: the tag after a name at the smaller face; a tenth field is the tag, as
    -- HubShelfData.distinct gives it: the name is cut before it, the tag never), and a place name long for its column
    { 5013, "Argent Dawn Commission", "yellow", nil, 55, "Argent Officer Garush", "The Bulwark", nil, nil, "choice" },
    { 5014, "Argent Dawn Commission", "yellow", nil, 55, "Argent Officer Pureheart", "near Commander Ashlam Valorfist", nil, nil, "choice" },
    { 5015, "A Cousin Abroad", "green", nil, 52, "Made-up Cousin", "The Bulwark", 2100, 3000, "choice" },
    { 5016, "The Very Long Name of a Commission Nobody Could Ever Read Whole", "yellow", nil, 55, "Argent Officer Garush", "The Bulwark", 900, nil, "choice" },
    -- made-up rows past the mock-up's seven (2026-12-14: the smaller rows show nine at 262 high, so the list is
    -- given enough to fill its box and scroll)
    { 5007, "The Everlook Report", "yellow", nil, 55, "Mickey Levine", "The Bulwark", 2900, 4500 },
    { 5008, "Scholomance", "orange", { at = 1, of = 7 }, 57, "Apothecary Dithers", "The Bulwark", 6900, 14000 },
    { 5009, "Mission Accomplished!", "yellow", { at = 5, of = 5 }, 56, "High Executor Derrington", "The Bulwark", 7100, 15000 },
    { 5010, "A Strange Historian", "green", { at = 1, of = 9 }, 52, "Chromie", "Andorhal", 3900, 7000 },
    { 5011, "Two Halves Become One", "yellow", nil, 55, "Janice Felstone", "Felstone Field", 5800, 9500 },
    { 5012, "Skeletal Fragments", "orange", { at = 1, of = 2 }, 57, "Apothecary Dithers", "The Bulwark", 6900, 13000 },
  }
  -- the mock-up's tab counts, as drawn: 7, 5, 9, 8, 8, 6, 8, 8
  local COUNTS = { take = #TAKE, have = 5, mob = 9, npc = 8, item = 8, gath = 6, prof = 8, place = 8 }

  local function takeRows()
    local rows = {}
    for i, d in ipairs(TAKE) do
      rows[i] = { id = d[1], kind = "quest", link = { kind = "quest", id = d[1] }, mark = "take", colour = d[3],
        name = d[10] and (d[2] .. " (" .. d[10] .. ")") or d[2], base = d[10] and d[2] or nil, tag = d[10],
        tagFull = d[10] and (d[10] .. ", from " .. d[6]) or nil,      -- the whole tag, drawn once From is dropped
        chain = d[4], level = d[5], from = d[6], where = d[7], xp = d[8], money = d[9] }
    end
    return rows
  end
  local KINDS = { "Ghoul", "Skeletal Warrior", "Plaguehound", "Cauldron Lord", "Scarlet Medic", "Diseased Wolf",
    "Rotting Behemoth", "Venom Mist Lurker" }
  local function mobRows(n)
    local rows = {}
    for i = 1, n do
      local id = 90000 + i
      rows[i] = { id = id, kind = "creature", link = { kind = "creature", id = id },
        name = "Made-up " .. KINDS[(i % #KINDS) + 1] .. " " .. i, minLevel = 50 + i % 8, maxLevel = 51 + i % 8,
        points = (i * 7) % 40 + 1, at = { zone = "m1422", points = { { 40, 50 } } } }
    end
    return rows
  end

  -- the stand-in model: the contract's shape; `want` says which tab, which rows, ready or not
  local function fakeModel(NS, want)
    return function(state, env, tabKey)
      local D = NS.HubShelfData
      local tab = "take"
      for _, k in ipairs(D.TABS) do if k == tabKey then tab = k end end
      local tabs = {}
      for i, k in ipairs(D.TABS) do
        local n = COUNTS[k]
        if want.counts and want.counts[k] ~= nil then n = want.counts[k] end
        local ready = not (want.notReady and want.notReady[k])
        tabs[i] = { key = k, label = D.LABELS[k], n = ready and n or nil, ready = ready }
      end
      local rows = (want.rows and want.rows[tab]) or {}
      local ready = not (want.notReady and want.notReady[tab])
      return { zone = "m1422", map = 1422, tab = tab, tabs = tabs, columns = D.columns(tab), rows = rows,
        ready = ready, wait = want.wait, empty = want.empty or "Nothing here.", note = want.note, showing = nil }
    end
  end

  -- the shelf in its box; -> NS, the shelf's frame, its view
  local function shelf(pc, o, want)
    o.screen = Scenes.HUB_SCREEN
    if want.wide then
      for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * want.wide end
    end
    local NS = Scenes.boot(pc, o)
    local box, r = Scenes.hubBox(NS, "shelf", "KoboldsCandleHubShelfScene")
    local w, h = want.w or r.w, want.h or r.h
    if h == "tabs" then h = NS.HubShelf.SIZE.tabs end          -- the folded shelf: its tab strip alone
    box:SetSize(w, h)
    NS.HubShelfData.model = fakeModel(NS, want)
    NS.HubShelfData.step = function() return false end
    local st = { zone = "m1422", open = want.open ~= nil, sel = want.open }
    function st:openQuest(id) self.sel, self.open = id, true end
    function st:back() self.open = false end
    local frame
    local host = { state = st, env = function() return {} end, view = function() return "zone" end,
      dirty = function(key) if key == "shelf" and frame then NS.HubShelf.paint(frame) end end }
    NS.Hub.host(host)
    NS.Hub.setTab(want.tab or "take")
    frame = NS.HubShelf.build(box, host)
    NS.HubShelf.layout(frame, w, h)
    if want.pick then NS.Hub.select(want.pick) end
    NS.HubShelf.paint(frame)
    local v = NS.HubShelf.view(frame)
    if want.scroll and v.list then v.list:ScrollTo(want.scroll) end
    if want.shut then NS.HubShelf.setShut(true) v = NS.HubShelf.view(frame) end
    -- (review MF1) a row under the mouse: its hover fill shown directly (the picture tool draws no mouse)
    if want.hover and v.list and v.list.rowPool[want.hover] and v.list.rowPool[want.hover].hoverFill then
      v.list.rowPool[want.hover].hoverFill:Show()
    end
    local tabs = {}
    -- a tab that did not fit the one line (it is under "More") has no place: say so, do not fail
    for _, t in ipairs(v.tabs) do
      tabs[#tabs + 1] = tostring(t.text) .. (t.x and (" @" .. t.x .. "," .. tostring(t.y) .. " w" .. tostring(t.w)) or " (under More)")
    end
    local L = v.list
    local picked = {}
    for _, row in ipairs(L and L.view.rows or {}) do if row.picked then picked[#picked + 1] = row.index end end
    o.window = box
    o.note = "box " .. w .. " x " .. h .. "; tab lines " .. tostring(v.lines) .. " (" .. table.concat(tabs, " | ") .. ")"
      .. "; rows " .. tostring(L and L.view.total) .. " from " .. tostring(L and L.view.first) .. ", "
      .. tostring(L and #L.view.rows) .. " shown; picked row " .. (#picked > 0 and table.concat(picked, ",") or "none")
      .. "; frames " .. tostring(v.frames) .. "; line: " .. tostring(v.message) .. "; note: " .. tostring(v.note)
    return NS, frame, v
  end

  Scenes.add("hub-shelf-take", "the hub's shelf under the map (S04): the eight tabs with their counts, \"You can take\" chosen, and its table: mark, Quest, Chain, Level, From, Where, XP, Gold (made-up rows, the mock-up's own); placed where the shelf sits in hub_0.png, to be laid over it", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() } })
  end)

  Scenes.add("hub-shelf-monsters-400", "the hub's shelf, Monsters chosen: 400 made-up creatures, scrolled to row 201, the 203rd picked (outlined gold: what shows at the side); the list is a fixed pool of row frames (S04)", function(pc, o)
    local rows = mobRows(400)
    shelf(pc, o, { tab = "mob", rows = { mob = rows }, counts = { mob = 400 }, pick = rows[203], scroll = 200 })
  end)

  Scenes.add("hub-shelf-narrow", "the hub's shelf 530 wide (a small window): the tabs wrap to a second line by their measured widths, the table drops its Where and From columns rather than scroll sideways; a quest open at the side is outlined (S04)", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, w = 530, open = 5002 })
  end)

  Scenes.add("hub-shelf-waiting", "the hub's shelf while the zone's creatures are still being read: Monsters chosen, no count on it yet, its waiting line under the head (S04; the words are the contract's example)", function(pc, o)
    shelf(pc, o, { tab = "mob", notReady = { mob = true, item = true, prof = true },
      wait = "Reading this zone's creatures..." })
  end)

  Scenes.add("hub-shelf-empty", "the hub's shelf on a zone with nothing to take: \"You can take 0\", the head kept and one plain sentence, never a blank box (S04; the words are the contract's example)", function(pc, o)
    shelf(pc, o, { tab = "take", counts = { take = 0 }, empty = "Nothing to take in this zone." })
  end)

  Scenes.add("hub-shelf-hover", "the hub's shelf with the mouse over the second row: the row's fill is a BACKGROUND texture under its text, chain box and mark (review MF1: an opaque HIGHLIGHT would hide them); the fifth row is open at the side (S04)", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, hover = 2, open = 5004 })
  end)

  Scenes.add("hub-shelf-items", "the hub's shelf, Items chosen: the zone job's cut, drops first then one row a vendor (its name opens the creature's page, Sells for empty), \"no sale\" dim, and the tab's note at the foot (made-up rows; notes/hub-zone-job.md's shape)", function(pc, o)
    local function item(id, name, ty, src, sell, noSale)
      return { id = id, kind = "item", link = { kind = "item", id = id }, name = name, type = ty, source = src, sell = sell, noSale = noSale }
    end
    local rows = {
      item(14047, "Runecloth", "Cloth", "drops from 31 creatures here", 400),
      item(12808, "Essence of Undeath", "Reagent", "drops from 12 creatures here", 1000),
      item(14484, "Pattern: Brightcloth Cloak", "Recipe", "~ drops from 2 creatures here", 1500),
      item(12840, "Minion's Scourgestone", "Quest item", "drops from 40 creatures here", nil, true),
      { id = 11056, kind = "creature", vendor = true, link = { kind = "creature", id = 11056 }, name = "Alchemist Arbington",
        type = "Alchemy Supplies", source = "sells 24 things" },
      { id = 11038, kind = "creature", vendor = true, link = { kind = "creature", id = 11038 }, name = "Caretaker Alen",
        type = "Argent Dawn", source = "~ sells 9 things" },
    }
    shelf(pc, o, { tab = "item", rows = { item = rows }, counts = { item = #rows }, note = "+465 world drops" })
  end)

  Scenes.add("hub-shelf-prof", "the hub's shelf, Professions chosen: a profession the character lacks is red on Profession and Level (not on the name), \"no data yet\" dim on the dark ground; a node line opens its page (S04; made-up rows)", function(pc, o)
    local rows = {
      { id = 1, kind = "recipe", link = { kind = "item", id = 1 }, prof = "Tailoring", what = "Recipe sold", name = "Pattern: Runecloth Bag",
        level = 260, levelText = "260", owned = nil, from = "Made-up Seller", tone = "red" },
      { id = 2, kind = "node", link = { kind = "profession", id = 182 }, prof = "Herbalism", what = "Herb node", name = "Plaguebloom",
        level = 285, levelText = "~ 285", from = "Sorrow Hill" },
      { id = 3, kind = "node", link = { kind = "profession", id = 186 }, prof = "Mining", what = "Ore node", name = "Thorium Vein",
        level = 245, levelText = "~ 245", from = "Felstone Field", tone = "red" },
      { id = 4, kind = "creature", link = { kind = "creature", id = 4 }, prof = "Mining", what = "Trainer", name = "Made-up Miner",
        from = nil, tone = "red" },
    }
    shelf(pc, o, { tab = "prof", rows = { prof = rows }, counts = { prof = #rows } })
  end)

  Scenes.add("hub-shelf-folded", "the hub's shelf folded (plan item B11): the first line of tabs alone and the fold arrow pointing up at the strip's right end; no second line hangs below (S04)", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, shut = true, h = "tabs", wide = 1.5 })
  end)

  -- the two boxes the owner's first look was measured at (2026-12-14): how many rows show, every one whole
  Scenes.add("hub-shelf-735x245", "the hub's shelf in a 735 x 245 box (about the box the owner saw on 2026-12-14, where five rows showed and a sixth was cut in half): eight whole rows of 22, the rest of the box bottom padding", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, w = 735, h = 245 })
  end)
  Scenes.add("hub-shelf-735x200", "the hub's shelf in a 735 x 200 box (a shorter window): six whole rows where three and a part showed", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, w = 735, h = 200 })
  end)

  -- the tag after a name and the quest tabs' widths (2026-12-14, after the whole window was seen): scrolled to the
  -- same-named rows. In the game a tag hangs from its name's own right edge; this picture places it by the stand-in's
  -- estimate of the name's width (a name that fits has no box of ours), so the gap drawn here is the estimate's.
  Scenes.add("hub-shelf-tags", "the hub's shelf 738 x 246 (the default window's box), scrolled to two quests of one name: the tag after each name, the long name cut before its tag, From and Where at the quest tabs' own widths", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, w = 738, h = 246, scroll = 5 })
  end)
  Scenes.add("hub-shelf-tags-978", "the same rows in a 978 wide box (a 1440 x 900 window): From and Where whole", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, w = 978, h = 246, scroll = 5 })
  end)
  Scenes.add("hub-shelf-tags-wide-font", "the same rows 738 wide with every text measured 50% wider: each name cut before its tag, the tag whole", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, w = 738, h = 246, scroll = 5, wide = 1.5 })
  end)

  -- (review SF2, 2026-12-14) the smallest window's shelf, 528 wide: Where and the chain mark are dropped, From stays
  -- (HubShelf.DROP), so every tag is its short form, the names stay readable ("Ar..." beside a whole tag before) and
  -- the two quests of one name are told apart by who gives them. The branches with From dropped too (the tag giving
  -- way, the hard rule's whole tags) are hubshelf_mock's and wikilist_test's.
  Scenes.add("hub-shelf-tags-min", "the hub's shelf 528 x 180 (the 940 x 560 window), scrolled to the same-named rows: From stays, every tag is the short one, \"Argent Dawn Commission\" keeps most of its letters", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, w = 528, h = 180, scroll = 6 })
  end)

  Scenes.add("hub-shelf-wide-font","the hub's shelf with every text measured 50% wider (the owner's wider font, the plan's 7.3): the tabs wrap by their measured widths and never overlap (S04)", function(pc, o)
    shelf(pc, o, { tab = "take", rows = { take = takeRows() }, wide = 1.5 })
  end)

  -- ---- 2026-12-15: M1-087 (levels after the name), M1-089 (Rep), M1-090..092 (the quest-status lists) -------------
  -- The REAL shelf and its REAL data on the SHIPPED data (as hub_tabitems_scenes does): the stand-in character (Horde,
  -- level 36), with the zone's quests of level 30 and under that the data gives the Horde marked done in the env the
  -- shelf reads (the game's own record, env.done; made up for the picture: no one played them). Boxes: 738 x 246 (the
  -- default window's shelf) and 528 x 180 (the smallest window's). Not seen in game.
  local ZONES = { arathi = "m1417", uc = "m1458" }
  local function status(pc, o, zone, want)
    o.screen = Scenes.HUB_SCREEN
    if want.wide then for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * want.wide end end
    local NS = Scenes.boot(pc, o)
    local D = NS.HubShelfData
    D.STATUS_AS = want.as or "chips"
    D.forget()
    D.resetTabs()
    D.setQuestView(want.view or "take")
    D.setTheirsFolded(want.folded == true)
    local base = NS.env()
    local env = {}
    for k, v in pairs(base) do env[k] = v end
    env.done, env.doneSrc = {}, "game"
    -- the zone's lowest quests this character could take (Rules.state not never, not lost), the first few marked done
    local z = NS.DB.zone(zone, "H")
    local pool = {}
    for _, id in ipairs(z and z.quests or {}) do
      local q = NS.DB.quest(id, "H")
      if q and type(q.level) == "number" and q.level > 0 and not NS.Model.notInGameHidden(id, base) then
        local s1 = NS.Rules.state(q, base)
        if s1 ~= "never" and s1 ~= "lost" then pool[#pool + 1] = q end
      end
    end
    table.sort(pool, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.id < b.id end)
    local nDone = 0
    for i = 1, math.min(want.done or 6, #pool) do env.done[pool[i].id] = true nDone = nDone + 1 end
    local box = Scenes.hubBox(NS, "shelf", "KoboldsCandleHubShelfStatusScene")
    local w, h = want.w or 738, want.h or 246
    box:SetSize(w, h)
    local st = { zone = zone, open = false }
    function st:openQuest(id) self.sel, self.open = id, true end
    function st:back() self.open = false end
    local frame
    local host = { state = st, env = function() return env end, view = function() return "zone" end,
      dirty = function(key) if key == "shelf" and frame then NS.HubShelf.paint(frame) end end }
    NS.Hub.host(host)
    NS.Hub.setTab(want.tab or "take")
    D.model(st, env, want.tab or "take")
    local n = 0
    while n < 20000 and D.step() do n = n + 1 end
    frame = NS.HubShelf.build(box, host)
    NS.HubShelf.layout(frame, w, h)
    NS.HubShelf.paint(frame)
    local v = NS.HubShelf.view(frame)
    if want.scroll and v.list then v.list:ScrollTo(want.scroll) end
    o.window = box
    -- (review H1, 2026-12-15) the scene FAILS when a level cell is cut (the wide-font scenes most of all): the picture
    -- draws the normal face, so only this says whether "min 27" fits at the measure the scene was given
    local L0 = v.list
    if L0 and L0.boxes then
      for ci, b in ipairs(L0.boxes) do
        if b.key == "lv" or b.key == "min" then
          for _, p in ipairs(L0.rowPool or {}) do
            if p.cutc and p.cutc[ci] and p.row then
              error("a level cell is cut: \"" .. tostring(p.cells[ci] and p.cells[ci]:GetText()) .. "\" in " .. tostring(b.w))
            end
          end
        end
      end
    end
    local chips = {}
    for _, c in ipairs(v.chips or {}) do chips[#chips + 1] = c.text .. (c.on and "*" or "") end
    local tabs = {}
    for _, t in ipairs(v.tabs) do tabs[#tabs + 1] = tostring(t.text) .. (t.shown and "" or " (More)") end
    local L = v.list
    local first = L and L.view.rows[1]
    o.note = ("box %d x %d; %d done in the env; steps %d; tabs: %s; chips: %s%s; rows %s, %s shown; first: %s / %s; line: %s")
      :format(w, h, nDone, n, table.concat(tabs, " | "), table.concat(chips, " | "),
        v.theirs and ("; fold: " .. v.theirs.text) or "", tostring(L and L.view.total), tostring(L and #L.view.rows),
        tostring(first and first.texts.name), tostring(first and (first.texts.why or first.texts.from)), tostring(v.message))
    return NS, frame, v
  end
  local SIZES = { { "", nil, nil }, { "-small", 528, 180 } }
  local WORDS = { take = "\"Can take\" chosen: the levels after each name (\"33 · min 28\", the difficulty colour), Rep",
    notyet = "\"Not yet\" chosen: the zone's quests that open later, why in plain words, the soonest first",
    never = "\"Never\" chosen: closed for good, why (another class's, race's, the other faction's last, with their fold at the band's right)",
    done = "\"Done\" chosen: the zone's quests done (made-up record), \"N of M\" on its chip" }
  for _, zk in ipairs({ "arathi", "uc" }) do
    local zone = ZONES[zk]
    local zname = zk == "arathi" and "Arathi Highlands" or "Undercity"
    for _, sz in ipairs(SIZES) do
      for _, view in ipairs({ "take", "notyet", "never", "done" }) do
        Scenes.add("hub-shelf-status-" .. zk .. "-" .. view .. sz[1], "the shelf's quest-status chips (M1-090..092), " .. zname
          .. ", " .. (sz[2] and (sz[2] .. " x " .. sz[3] .. " (the smallest window)") or "738 x 246 (the default window)") .. ": " .. WORDS[view]
          .. " (shipped data; not seen in game)", function(pc, o)
          status(pc, o, zone, { view = view, w = sz[2], h = sz[3] })
        end)
      end
      -- the variant drawn for the comparison: three tabs more after "Quests you have"
      Scenes.add("hub-shelf-statustabs-" .. zk .. sz[1], "the OTHER way, for the comparison only: three tabs more (Can't take yet, Can never take, Done N of M) after \"Quests you have\", " .. zname
        .. ", " .. (sz[2] and (sz[2] .. " x " .. sz[3]) or "738 x 246") .. ", \"Can't take yet\" chosen; the strip's other tabs go under \"More\" (shipped data)", function(pc, o)
        status(pc, o, zone, { as = "tabs", tab = "notyet", w = sz[2], h = sz[3] })
      end)
    end
  end
  Scenes.add("hub-shelf-status-arathi-never-folded", "the Never list in Arathi Highlands with the Alliance's quests folded away (one press on the band's right end)", function(pc, o)
    status(pc, o, ZONES.arathi, { view = "never", folded = true })
  end)
  Scenes.add("hub-shelf-status-uc-take-wide-font", "Undercity, \"Can take\", 738 x 246, every text measured 50% wider (the owner's wider font): names cut before their levels, chips in their short words where the long ones do not fit", function(pc, o)
    status(pc, o, ZONES.uc, { view = "take", wide = 1.5 })
  end)
  Scenes.add("hub-shelf-status-arathi-never-small-wide-font", "Arathi Highlands, \"Never\", 528 x 180, every text 50% wider: the chips' short words and the fold's short words", function(pc, o)
    status(pc, o, ZONES.arathi, { view = "never", w = 528, h = 180, wide = 1.5 })
  end)
end
