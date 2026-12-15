-- tests/lua/hub_cards_scenes.lua: the picture scenes of slice S06 of the one-window plan, "Your quests (the cards)"
-- (ticket M1-065, 2026-12-13; notes/hub-cards.md). Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this
-- chunk returns a function that takes Scenes.
--   python tools/picture.py hub-cards --under ../docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png
-- Each scene draws the cards column alone (NS.HubCards.create) in a box where the column sits in hub_0.png
-- (Scenes.hubBox "side": 869, 113, 410 x 686), on a screen of the mock-up picture's size, from MADE-UP cards shaped
-- as notes/hub.md 3.3.5 and notes/hub-cards-data.md say (the mock-up's own quests, so the picture can be laid
-- beside it). No quest, place or number here is a game fact. Not seen in game.
--
-- Scenes.hubCardsFake(opts) -> data, env, host: the made-up model source (model, setChip, fold, foldGroup, foldAll,
-- reset) that tests/lua/hubcards_mock.lua uses too. opts: quests = list (default the mock-up's), elsewhere = list,
-- cap = n | false, tracked = { [id] = true }, unknown = true (the log not read), goals = list (goal rows),
-- scope = "here" (the chips Done and To do count this zone's cards only, as until 2026-12-14; else every held quest),
-- zoneMin = n (a zone gets a heading of its own from n quests; default 2). It hands what HubCardsData.model hands
-- since 2026-12-14: the groups goals, ready, todo, elseReady (plain rows, each with its hand-in) and else (rows cut by
-- zone in `zones`, most quests first), `progress` on a card and a row still to do; every card and row carries the
-- model's key and xpText (notes/hub-cards-data.md).
return function(Scenes)
  local function isTable(x) return type(x) == "table" end

  -- the mock-up's seven (compendium.html, DQ and ELSE); ids made up
  local MOCK = {
    { quest = 9001, name = "Return to the Bulwark", level = 55, colour = "yellow", done = true, xp = 6200, money = 12000,
      chain = { at = 3, of = 5 }, handIn = { who = "High Executor Derrington", place = "The Bulwark", at = { zone = "m1422", x = 42.6, y = 84.1 } } },
    { quest = 9002, name = "The Wildlife Suffers Too", level = 54, colour = "yellow", done = true, xp = 5100, money = 9500,
      handIn = { who = "Mulgris Deepriver", place = "The Writhing Haunt", at = { zone = "m1422", x = 53.7, y = 66.0 } } },
    { quest = 9003, name = "All Along the Watchtowers", level = 57, colour = "orange", xp = 7300, money = 14500, chain = { at = 2, of = 4 },
      objectives = {
        { text = "Tower One marked", have = 1, need = 1, done = true },
        { text = "Tower Two marked", have = 1, need = 1, done = true },
        { text = "Tower Three marked", have = 0, need = 1, place = { text = "Andorhal, north wall", at = { zone = "m1422", x = 40, y = 70 } } },
        { text = "Tower Four marked", have = 0, need = 1, place = { text = "Andorhal, east gate", at = { zone = "m1422", x = 46, y = 72 } } } } },
    { quest = 9004, name = "Scarlet Diversions", level = 53, colour = "yellow", xp = 5400, money = 9000,
      objectives = {
        { text = "Burn the Scarlet tent", have = 0, need = 1, place = { text = "Hearthglen road", at = { zone = "m1422", x = 45, y = 22 } } },
        { text = "Plant the Scourge banner", have = 0, need = 1, place = { text = "same spot", at = { zone = "m1422", x = 45, y = 22 } } } } },
    { quest = 9005, name = "Skeletal Fragments", level = 57, colour = "orange", xp = 6900, money = 13000, chain = { at = 1, of = 2 },
      objectives = {
        { text = "Skeletal Fragment", have = 14, need = 15, place = { text = "Skeletal Flayer, Andorhal", at = { zone = "m1422", x = 42, y = 68 } } },
        { text = "Bone Dust", have = 3, need = 10, place = { text = "Slavering Ghoul, Sorrow Hill", at = { zone = "m1422", x = 46, y = 80 } } } } },
  }
  local MOCK_ELSE = {
    { quest = 9101, name = "The Everlook Report", level = 58, zone = "Winterspring", zoneKey = "m1452", xp = 2900, money = 4500, mark = "progress", colour = "yellow" },
    { quest = 9102, name = "Bone Fragments", level = 60, zone = "Eastern Plaguelands", zoneKey = "m1423", mark = "progress", colour = "blue" },
  }

  local function copy(t)
    if not isTable(t) then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = copy(v) end
    return o
  end

  function Scenes.hubCardsFake(opts)
    opts = opts or {}
    local quests = copy(opts.quests or MOCK)
    local elsewhere = copy(opts.elsewhere or MOCK_ELSE)
    local tracked = opts.tracked or {}
    local chip, cardFold, groupFold = "all", {}, {}
    local env = { log = {}, tracked = {} }
    for _, q in ipairs(quests) do env.log[q.quest] = q.done and "complete" or "active" end
    for _, r in ipairs(elsewhere) do env.log[r.quest] = r.done and "complete" or "active" end
    -- (M1-089) reputation as HubCardsData.repText gives it: `reps` (every faction, biggest first, "~" in each when the
    -- original game's) -> repText "250 Undercity" | "250 Undercity +2" | "150 Booty Bay, -25 Bloodsail Buccaneers"
    -- (a loss named after the gain), repShort "250 rep +2" | "150, -25 rep"
    local function amt(t) return tonumber((tostring(t):match("^~?(%-?[%d,]+)") or "0"):gsub(",", ""), 10) or 0 end
    local function num(t) return tostring(t):match("^(~?%-?[%d,]+)") or "" end
    for _, l in ipairs({ quests, elsewhere }) do
      for _, q in ipairs(l) do
        local rs = q.reps
        if type(rs) == "table" and #rs > 0 then
          local lead, loss = rs[1], nil
          if amt(lead) <= 0 then lead = rs[#rs] elseif amt(rs[#rs]) < 0 then loss = rs[#rs] end
          local more = #rs - 1 - (loss and 1 or 0)
          local m = more > 0 and (" +" .. more) or ""
          q.repText = lead .. (loss and (", " .. loss) or "") .. m
          q.repShort = num(lead) .. (loss and (", " .. num(loss)) or "") .. " rep" .. m
        end
      end
    end
    -- (M1-102) with opts.levels: the level words and the kinds as the model gives them (HubShelfData.levelWords,
    -- HubShelfData.kindsOf): lvText "33" ("all" below 0), minText "min 28", and `kinds` from a made-up `kindKeys`
    -- ({ "pvp" }; a dungeon or raid one says its instance: `dungeon`)
    local KIND_TIP = { raid = "Raid quest", dungeon = "Dungeon quest", pvp = "PvP quest", elite = "Elite quest", group = "Group quest" }
    if opts.levels then
      for _, l in ipairs({ quests, elsewhere }) do
        for _, q in ipairs(l) do
          local lv = tonumber(q.level)
          q.lvText = lv and (lv < 0 and "all" or tostring(lv)) or nil
          q.minText = tonumber(q.minLevel) and ("min " .. q.minLevel) or nil
          if type(q.kindKeys) == "table" then
            q.kinds = {}
            for _, k in ipairs(q.kindKeys) do
              local tip = KIND_TIP[k] .. ((k == "dungeon" or k == "raid") and q.dungeon and (": " .. q.dungeon.name) or "")
              q.kinds[#q.kinds + 1] = { key = k, tip = tip, why = k == "pvp" and "A player-versus-player quest: tagged so by your game." or nil }
            end
          end
        end
      end
    end
    for id, on in pairs(tracked) do env.tracked[id] = on end
    local data = { calls = {} }
    local function note(what, ...) data.calls[#data.calls + 1] = { what, ... } end
    function data.reset() chip, cardFold, groupFold = "all", {}, {} end
    function data.setChip(key) note("setChip", key) chip = key return true end
    function data.fold(id, on) note("fold", id, on) if on == nil then on = not cardFold[id] end cardFold[id] = on == true return true, cardFold[id] end
    function data.foldGroup(key, on) note("foldGroup", key, on) if on == nil then on = not groupFold[key] end groupFold[key] = on == true return true, groupFold[key] end
    function data.foldAll(on) note("foldAll", on) for _, q in ipairs(quests) do cardFold[q.quest] = on == true end return true end
    -- "6,200 xp", "~6,200 xp" when estimated: the model's xpText (notes/hub-cards-data.md, "For notes/hub.md 3.3.5")
    local function xpText(x, est)
      x = tonumber(x)
      if not x or x <= 0 then return nil end
      local s = tostring(math.floor(x)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
      return (est and "~" or "") .. s .. " xp"
    end
    -- objectives finished, of all: the model's `progress` (nil with none to count)
    local function progressOf(objs)
      local n, d = 0, 0
      for _, ob in ipairs(objs or {}) do n = n + 1 if ob.done then d = d + 1 end end
      if n == 0 then return nil end
      return { done = d, of = n }
    end
    function data.model(state, e)
      if opts.unknown then
        return { title = "Your quests", held = 0, known = false, count = nil, chip = chip,
          chips = { { key = "all", label = "All", n = 0 }, { key = "done", label = "Done", n = 0 }, { key = "todo", label = "To do", n = 0 } },
          allFolded = false, empty = "Your quest log has not been read yet.", groups = {} }
      end
      local scopeAll = opts.scope ~= "here"
      local held = #quests + #elsewhere
      local ready, todo, goals, dungeon = {}, {}, {}, {}
      for _, q in ipairs(quests) do
        local c = copy(q)
        c.key = c.key or ("card:" .. tostring(c.quest))
        c.mark = c.done and "turnin" or "progress"
        c.markColour = "yellow"
        c.folded = cardFold[c.quest] == true
        c.tracked = env.tracked[c.quest] == true
        c.xpText = xpText(c.xp, c.xpEst)
        c.objectives = c.objectives or {}
        if not c.done then c.progress = progressOf(c.objectives) end
        -- (2026-12-14) a dungeon quest to do: under "In a dungeon" (the real model's way, Model.dungeonOf)
        if c.dungeon and not c.done then c.dungeonGroup = true end
        if c.done then ready[#ready + 1] = c elseif c.dungeonGroup then dungeon[#dungeon + 1] = c else todo[#todo + 1] = c end
      end
      -- the quests elsewhere: ready to hand in, and still to do
      local readyElse, todoElse = {}, {}
      for _, r in ipairs(elsewhere) do
        local c = copy(r)
        c.key = c.key or ("row:" .. tostring(c.quest))
        c.mark = c.mark or (c.done and "turnin" or "progress")
        c.markColour = "yellow"
        c.tracked = env.tracked[c.quest] == true
        c.xpText = xpText(c.xp, c.xpEst)
        -- (M1-095) a ready row's hand-in: its zone (made-up rows: the row's own zone unless given) and where in words,
        -- "Ashenvale, Zoram'gar Outpost", as HubCardsData's withZone
        if c.done and type(c.handIn) == "table" then
          local h = c.handIn
          h.zone = h.zone or c.zone
          if h.zone and h.place and h.place ~= h.zone then h.where = h.zone .. ", " .. h.place else h.where = h.zone or h.place end
        end
        if c.done then readyElse[#readyElse + 1] = c else todoElse[#todoElse + 1] = c end
      end
      -- the goals under All only (the real model's way)
      if chip == "all" then
        for _, g in ipairs(opts.goals or {}) do
          local c = copy(g)
          c.key = c.key or ("goal:" .. tostring(c.quest))
          goals[#goals + 1] = c
        end
      end
      local groups = {}
      local function add(g) g.folded = groupFold[g.key] == true groups[#groups + 1] = g end
      if #goals > 0 then add({ key = "goals", title = "Goals", n = #goals, rows = goals }) end
      if chip ~= "todo" and #ready > 0 then add({ key = "ready", title = "Ready to hand in here", n = #ready, tone = "good", cards = ready }) end
      if chip ~= "done" and #todo > 0 then add({ key = "todo", title = "Still to do here", n = #todo, cards = todo }) end
      if chip ~= "done" and #dungeon > 0 then add({ key = "dungeon", title = "In a dungeon", n = #dungeon, cards = dungeon }) end
      if (chip == "all" or (chip == "done" and scopeAll)) and #readyElse > 0 then
        add({ key = "elseReady", title = "Ready to hand in, elsewhere", n = #readyElse, tone = "good", rows = readyElse })
      end
      if (chip == "all" or (chip == "todo" and scopeAll)) and #todoElse > 0 then
        -- cut by zone: the zone with the most quests first, then by name; the zones with fewer than zoneMin together
        -- last, each row saying its zone (showZone)
        local byKey, zones = {}, {}
        for _, c in ipairs(todoElse) do
          local key = c.zoneKey or c.zone or "?"
          local z = byKey[key]
          if not z then
            z = { key = key, name = c.zone or "Zone not known", zone = c.zoneKey, n = 0, rows = {} }
            byKey[key] = z
            zones[#zones + 1] = z
          end
          z.rows[#z.rows + 1] = c
          z.n = z.n + 1
        end
        table.sort(zones, function(a, b)
          if a.n ~= b.n then return a.n > b.n end
          if a.name ~= b.name then return a.name < b.name end
          return tostring(a.key) < tostring(b.key)
        end)
        local least = opts.zoneMin or 2
        local own, others = {}, { key = "others", name = "Other zones", mixed = true, n = 0, rows = {} }
        local small = 0
        for _, z in ipairs(zones) do if z.n < least then small = small + 1 end end
        for _, z in ipairs(zones) do
          if z.n >= least or (small == 1 and #zones > 1) then own[#own + 1] = z      -- a lone small zone keeps its heading
          else
            for _, c in ipairs(z.rows) do
              c.showZone = true
              others.rows[#others.rows + 1] = c
              others.n = others.n + 1
            end
          end
        end
        if others.n > 0 then
          if #own == 0 then others.name = nil end
          own[#own + 1] = others
        end
        local flat = {}
        for _, z in ipairs(own) do for _, c in ipairs(z.rows) do flat[#flat + 1] = c end end
        add({ key = "else", title = "Still to do, elsewhere", n = #flat, rows = flat, zones = own })
      end
      local cap = opts.cap == nil and 40 or (opts.cap or nil)
      local cards, folded = 0, 0
      for _, g in ipairs(groups) do for _, c in ipairs(g.cards or {}) do cards = cards + 1 if c.folded then folded = folded + 1 end end end
      local nDone = #ready + (scopeAll and #readyElse or 0)
      local nTodo = #todo + #dungeon + (scopeAll and #todoElse or 0)
      return { title = "Your quests", held = held, cap = cap, known = true,
        count = held .. (cap and (" of " .. cap) or "") .. " in your log",
        chip = chip, chips = { { key = "all", label = "All", n = held }, { key = "done", label = "Done", n = nDone },
          { key = "todo", label = "To do", n = nTodo } },
        allFolded = cards > 0 and folded == cards,
        empty = (held == 0) and "Your quest log is empty." or (chip == "done" and (scopeAll and "Nothing is ready to hand in." or "Nothing here is ready to hand in.")
          or (chip == "todo" and (scopeAll and "Nothing is left to do." or "Nothing is left to do here.") or "Your quest log is empty.")),
        groups = groups }
    end
    local host = {
      state = { zone = "m1422", opened = {}, openedZone = {}, emits = 0,
        openQuest = function(self, id, zone) self.opened[#self.opened + 1] = id self.openedZone[#self.opened] = zone or false end,
        emit = function(self) self.emits = self.emits + 1 end },
      env = function() return env end,
      dirty = function() end,
    }
    return data, env, host
  end
  Scenes.HUB_CARDS_MOCK = MOCK

  -- the column in its place in hub_0.png (or a box of its own: at = { x, y }, w, h). -> NS, view, data
  -- how: { wider = n (every text measured n times wider: the owner's wider face), track = false (no track box) }
  local function draw(pc, o, fakeOpts, change, box, how)
    how = how or {}
    o.screen = Scenes.HUB_SCREEN
    if how.wider then for k, val in pairs(pc.TEXT.em) do pc.TEXT.em[k] = val * how.wider end end
    -- fit: the PNG draws each one-line text as wide as the stand-in measured it (picture_client's PC.TEXT.fit), so the
    -- picture cuts only what the layout cut (review M2, 2026-12-15)
    if how.fit then pc.TEXT.fit = true end
    local NS = Scenes.boot(pc, o)
    if how.track == false then NS.HubCards.TRACK_BOX = false end
    local parent, r
    if box then
      parent = CreateFrame("Frame", nil, UIParent)
      parent:SetSize(box.w, box.h)
      parent:SetPoint("TOPLEFT", UIParent, "TOPLEFT", box.x, -box.y)
      r = { w = box.w, h = box.h }
    else
      parent, r = Scenes.hubBox(NS, "side")
    end
    local data, env, host = Scenes.hubCardsFake(fakeOpts)
    local v = NS.HubCards.create(parent, host, { data = data })
    v:Layout(r.w, r.h)
    if change then change(data, v) end
    v:Paint(env)
    -- the lines wholly in view (rows elsewhere, goals, folded cards), and the tallest open card
    local lines, tall = 0, 0
    for _, it in ipairs(v.items) do
      local whole = it.y >= v.off and it.y + it.h <= v.off + v:viewH()
      if whole and (it.kind == "row" or (it.kind == "card" and it.plan.folded)) then lines = lines + 1 end
      if it.kind == "card" and not it.plan.folded then tall = math.max(tall, it.h) end
    end
    o.note = string.format("%d items, %d drawn, list %d tall in %d, %d column(s) of %d, %d frames in the pools, %d texts estimated; %d condensed lines whole in view; tallest open card %d",
      v.view.items, v.view.shown, v.view.total, v.view.viewH, v.view.cols, v.view.colW, v.view.frames, v.view.estimated, lines, tall)
    return NS, v, data
  end

  Scenes.add("hub-cards", "Your quests, the cards column (S06): the mock-up's seven quests (two ready, three to do here, two elsewhere) in the side box of hub_0.png, 410 x 686, to be laid beside its right column", function(pc, o)
    draw(pc, o)
  end)

  Scenes.add("hub-cards-no-track", "Your quests (S06) as hub-cards but with no track box (HubCards.TRACK_BOX = false): the mock-up's own card, for the owner's open decision M1-078-D1", function(pc, o)
    draw(pc, o, nil, nil, nil, { track = false })
  end)

  Scenes.add("hub-cards-wide-font", "Your quests (S06), the mock-up's seven with every text measured 50% wider (the owner's wider face): nothing touches, the header's count clear of Minimize all", function(pc, o)
    draw(pc, o, nil, nil, nil, { wider = 1.5 })
  end)

  Scenes.add("hub-cards-folded", "Your quests (S06) after \"Minimize all\": every card is a condensed line, the look of a row elsewhere (2026-12-14); the button reads \"Open all\"; the elsewhere rows stay", function(pc, o)
    draw(pc, o, nil, function(data) data.foldAll(true) end)
  end)

  Scenes.add("hub-cards-empty", "Your quests (S06) with nothing in the log: the header with 0, the three chips at 0, and the column's empty words", function(pc, o)
    draw(pc, o, { quests = {}, elsewhere = {} })
  end)

  Scenes.add("hub-cards-empty-zone", "Your quests (S06) with no quest of this zone: a line says so, then the quests elsewhere as plain rows", function(pc, o)
    draw(pc, o, { quests = {} })
  end)

  Scenes.add("hub-cards-empty-folded", "Your quests (S06) with every group folded: the three headings alone and a line saying how to open them", function(pc, o)
    draw(pc, o, nil, function(data) data.foldGroup("ready", true) data.foldGroup("todo", true) data.foldGroup("elseReady", true) data.foldGroup("else", true) end)
  end)

  local LONG = {
    { quest = 9201, name = "The Unusually Long Title of a Quest That Never Ends: Part the Second", level = 56, colour = "orange", xp = 12450, money = 34560,
      chain = { at = 4, of = 12 },
      objectives = {
        { text = "Speak with the Keeper of the Very Long Name at the far end of the burned watchtower", have = 0, need = 1,
          place = { text = "Andorhal, the old granary beside the north wall", at = { zone = "m1422", x = 40, y = 66 } } },
        { text = "Skeletal Fragment", have = 140, need = 150, place = { text = "Skeletal Flayer, Andorhal", at = { zone = "m1422", x = 42, y = 68 } } },
        { text = "Bone Dust", have = 3, need = 10, place = { text = "Slavering Ghoul, Sorrow Hill", at = { zone = "m1422", x = 46, y = 80 } } },
        { text = "Tower One marked", have = 1, need = 1, done = true },
        { text = "A finished objective whose words are long enough to need a second line of their own under the first", have = 1, need = 1, done = true },
        { text = "Plaguebloom", have = 7, need = 8 },
        { text = "Notice Board", count = "? / 5", have = 0, need = 5 } } },
    { quest = 9202, name = "Return to the Bulwark With the Longest Report Anyone Ever Wrote", level = 55, colour = "yellow", done = true,
      xp = 6200, money = 12000, chain = { at = 3, of = 5 },
      handIn = { who = "High Executor Derrington of the Royal Apothecary Society", place = "The Bulwark", at = { zone = "m1422", x = 42.6, y = 84.1 } } },
    { quest = 9203, name = "No Reward At All", level = 52, colour = "blue", objectives = { { text = "Bone Fragments", have = 0, need = 30 } } },
    { quest = 9204, name = "A Failed Escort", level = 54, colour = "yellow", failed = true, xp = 4300,
      objectives = { { text = "Escort the apothecary to the tower", have = 0, need = 1 } } },
  }
  Scenes.HUB_CARDS_LONG = LONG
  local GOALS = {
    { quest = 9601, name = "Hameln's Cure", level = 56, mark = "take", colour = "yellow", line = "in Andorhal" },
    { quest = 9602, name = "A Quest Not Yet in the Game", level = 58, mark = "take", colour = "grey", notInGame = "not in the game yet" },
  }
  Scenes.HUB_CARDS_GOALS = GOALS

  Scenes.add("hub-cards-long", "Your quests (S06) with long titles (they wrap, nothing is cut), a card with seven objectives (bars, counts up to 140 / 150, a \"? / 5\", two finished), a ready card with a long hand-in line, a card with no reward (its track box on the title line, no empty line), a failed card; two goals (their own line); one card tracked (the box filled, the left edge in the map's colour)", function(pc, o)
    draw(pc, o, { quests = LONG, tracked = { [9201] = true }, goals = GOALS })
  end)

  -- (2026-12-14) the owner's quest in game, "The Grave Knight" (Hillsbrad, handed in at Tarren Mill): a held dungeon
  -- quest under "In a dungeon", its kind symbol before the name, its objective "in City of Dalaran (dungeon)" (names
  -- from the data's record; the rest made up); one row elsewhere in a raid
  local DUNGEON_WORDS = "City of Dalaran (dungeon)"
  local function graveKnight(at)
    return { quest = 96986, name = "The Grave Knight", level = 33, colour = "yellow", xp = 3300, money = 1800,
      dungeon = { key = "d16544", name = "City of Dalaran", kind = "dungeon", words = DUNGEON_WORDS,
        entrance = at and { zone = "m1416", x = 8.46, y = 59.21, map = 1416, name = "Alterac Mountains" } or nil },
      objectives = { { text = "Atrexis the Grave Knight slain", have = 0, need = 1,
        place = { text = "in " .. DUNGEON_WORDS, dungeon = true, at = at and { zone = "m1416", x = 8.46, y = 59.21, map = 1416 } or nil } } } }
  end
  local RAID_ROW = { quest = 9701, name = "Into the Lair", level = 60, zone = "Dustwallow Marsh", zoneKey = "m1445", mark = "progress",
    colour = "orange", dungeon = { key = "m248", name = "Onyxia's Lair", kind = "raid", words = "Onyxia's Lair (raid)" } }
  local function withDungeon(at)
    local quests = { MOCK[1], MOCK[4], graveKnight(at) }
    return { quests = quests, elsewhere = { MOCK_ELSE[1], RAID_ROW, MOCK_ELSE[2] } }
  end
  Scenes.add("hub-cards-dungeon", "Your quests (2026-12-14) with a held dungeon quest, its entrance known: \"In a dungeon\" after \"Still to do here\", the dungeon symbol before The Grave Knight, its objective \"in City of Dalaran (dungeon)\"; a raid quest elsewhere with the raid symbol and its raid's name", function(pc, o)
    draw(pc, o, withDungeon(true))
  end)
  Scenes.add("hub-cards-dungeon-folded", "Your quests (2026-12-14) as hub-cards-dungeon after Minimize all: the symbol on the condensed lines, the dungeon's name as the place", function(pc, o)
    draw(pc, o, withDungeon(true), function(data) data.foldAll(true) end)
  end)
  Scenes.add("hub-cards-dungeon-no-entrance", "Your quests (2026-12-14) with a held dungeon quest whose entrance the data lacks: the same words, nothing to pin (the objective line takes no press to a place)", function(pc, o)
    draw(pc, o, withDungeon(false))
  end)

  -- 900 wide: the cards flow into two columns, each card about as wide as at 410
  Scenes.add("hub-cards-wide", "Your quests (S06) 900 wide, as on a very wide window (Hub.rects gives the side column the spare width): the cards flow into two columns, none stretched; the mock-up's quests and the long ones together", function(pc, o)
    local quests = {}
    for _, q in ipairs(MOCK) do quests[#quests + 1] = q end
    for _, q in ipairs(LONG) do quests[#quests + 1] = q end
    draw(pc, o, { quests = quests }, nil, { x = 380, y = 113, w = 900, h = 686 })
  end)

  -- forty cards: the pools stay small, the list scrolls (half way down here)
  Scenes.add("hub-cards-forty", "Your quests (S06) with 40 cards in the log, scrolled half way: the list scrolls by pixels inside the column, the header and chips stay; the frames are a pool", function(pc, o)
    local quests = {}
    for i = 1, 40 do
      local q = copy(MOCK[(i - 1) % #MOCK + 1])
      q.quest = 9300 + i
      q.name = q.name .. " " .. i
      quests[i] = q
    end
    local _, v = draw(pc, o, { quests = quests, elsewhere = {} })
    v:ScrollTo((v.total - v:viewH()) / 2)
    o.note = o.note .. string.format("; scrolled to %d of %d; %d frames in the pools after the scroll", v.view.off,
      v.total - v:viewH(), v.view.frames)
  end)

  -- The owner's first look in game (2026-12-14): one quest of the zone shown, twenty elsewhere. MADE-UP quests, people
  -- and places: one open card with three objectives, five quests ready to hand in elsewhere, fifteen still to do in
  -- six zones (five, four and three in a zone, three alone), a failed one, two of one name (each with its tag), one
  -- name long enough to wrap; some tracked (their box ticked, their strip in the map's colour).
  local LOG_HERE = {
    { quest = 9801, name = "A Sample for the Apothecary", level = 12, colour = "yellow", xp = 1150, money = 600, reps = { "75 Undercity" },
      objectives = {
        { text = "Darkhound Blood", have = 3, need = 5, place = { text = "Agamand Mills", at = { zone = "m1420", x = 47, y = 34 } } },
        { text = "Vile Fin Scale", have = 0, need = 5, place = { text = "Garren's Haunt", at = { zone = "m1420", x = 58, y = 30 } } },
        { text = "Speak with the Royal Chemist", have = 0, need = 1, place = { text = "The Apothecarium", at = { zone = "m1420", x = 61, y = 52 } } } } },
  }
  local LOG_ELSE = {
    { quest = 9901, name = "The Mills Overrun", done = true, zone = "Tirisfal Glades", zoneKey = "m1420", xp = 880, money = 350, reps = { "250 Undercity" }, handIn = { who = "Deathguard Dillinger", place = "Brill" } },
    { quest = 9902, name = "Rot Hide Clues", done = true, zone = "Silverpine Forest", zoneKey = "m1421", xp = 1400, money = 700, reps = { "350 Undercity", "75 Darkspear Trolls", "50 Orgrimmar" }, handIn = { who = "High Executor Hadrec", place = "The Sepulcher" } },
    { quest = 9903, name = "Border Crossings", done = true, zone = "Silverpine Forest", zoneKey = "m1421", xp = 1250, handIn = { who = "Shadow Priest Allister", place = "The Sepulcher" } },
    { quest = 9904, name = "Souvenirs of Death", done = true, zone = "Hillsbrad Foothills", zoneKey = "m1424", xp = 2100, money = 1500, reps = { "~250 Undercity" }, handIn = { who = "Deathguard Samsa", place = "Tarren Mill" } },
    { quest = 9905, name = "Supplying the Front", done = true, zone = "The Barrens", zoneKey = "m1413", xp = 950, money = 400, handIn = { who = "Sergra Darkthorn" } },
    { quest = 9911, name = "Lost Deathstalkers", zone = "Silverpine Forest", zoneKey = "m1421", xp = 1100, money = 300, reps = { "150 Undercity" }, progress = { done = 1, of = 2 } },
    { quest = 9912, name = "The Dead Fields", zone = "Silverpine Forest", zoneKey = "m1421", xp = 1350, money = 500, progress = { done = 0, of = 3 } },
    { quest = 9913, name = "Prove Your Worth", zone = "Silverpine Forest", zoneKey = "m1421", xp = 900, progress = { done = 2, of = 3 } },
    { quest = 9914, name = "Arugal's Folly", zone = "Silverpine Forest", zoneKey = "m1421", xp = 1700, money = 900 },
    { quest = 9915, name = "Escorting Erland", zone = "Silverpine Forest", zoneKey = "m1421", xp = 1500, failed = true, progress = { done = 0, of = 1 } },
    { quest = 9921, name = "A Putrid Task", zone = "Tirisfal Glades", zoneKey = "m1420", xp = 440, money = 150, progress = { done = 4, of = 5 } },
    { quest = 9922, name = "Wanted: Maggot Eye (from Deathguard Burgess)", base = "Wanted: Maggot Eye", tag = "from Deathguard Burgess", zone = "Tirisfal Glades", zoneKey = "m1420", xp = 625, money = 500, progress = { done = 0, of = 1 } },
    { quest = 9923, name = "Wanted: Maggot Eye (from Executor Zygand)", base = "Wanted: Maggot Eye", tag = "from Executor Zygand", zone = "Tirisfal Glades", zoneKey = "m1420", xp = 700, progress = { done = 0, of = 1 } },
    { quest = 9924, name = "Fields of Grief", zone = "Tirisfal Glades", zoneKey = "m1420", xp = 360, money = 100, progress = { done = 7, of = 10 } },
    { quest = 9931, name = "Elixir of Suffering", zone = "Hillsbrad Foothills", zoneKey = "m1424", xp = 2300, money = 1200, progress = { done = 1, of = 4 } },
    { quest = 9932, name = "The Rescue of the Captured Deathstalkers of Durnholde Keep", zone = "Hillsbrad Foothills", zoneKey = "m1424", xp = 2450, money = 2000, reps = { "350 Undercity", "100 Orgrimmar" }, progress = { done = 0, of = 2 } },
    { quest = 9933, name = "Battle of Hillsbrad", zone = "Hillsbrad Foothills", zoneKey = "m1424", xp = 2050, progress = { done = 3, of = 4 } },
    { quest = 9941, name = "Raptor Thieves", zone = "The Barrens", zoneKey = "m1413", xp = 975, money = 450, progress = { done = 5, of = 12 } },
    { quest = 9951, name = "Blood Feeders", zone = "Stonetalon Mountains", zoneKey = "m1442", xp = 1900, money = 1000, progress = { done = 0, of = 2 } },
    { quest = 9961, name = "The Ashenvale Hunt", zone = "Ashenvale", zoneKey = "m1440", xp = 1650 },
  }
  Scenes.HUB_CARDS_LOG = { here = LOG_HERE, elsewhere = LOG_ELSE, tracked = { [9801] = true, [9902] = true, [9913] = true, [9931] = true } }
  local LOG_BOX = { x = 899, y = 113, w = 380, h = 600 }
  local function logOpts() return { quests = LOG_HERE, elsewhere = LOG_ELSE, tracked = Scenes.HUB_CARDS_LOG.tracked, cap = 25 } end

  Scenes.add("hub-cards-log", "Your quests as the owner first saw it in game (2026-12-14), in a 380 x 600 column: ONE open card of this zone (three objectives, each place on its own line's end) over the twenty quests elsewhere: five ready to hand in (green, \"?\", DONE, where to hand in), then fifteen still to do under their zones' headings (the zone with the most first; the zones with one quest together last, each row saying its zone), with how far each is (\"2/3\"); a track box on every line, four ticked", function(pc, o)
    draw(pc, o, logOpts(), nil, LOG_BOX)
  end)

  Scenes.add("hub-cards-log-folded", "The same log after \"Minimize all\": this zone's card is a line like the rest (its arrow opens it again): one list, one look", function(pc, o)
    draw(pc, o, logOpts(), function(data) data.foldAll(true) end, LOG_BOX)
  end)

  Scenes.add("hub-cards-log-wide-font", "The same log with every text measured 50% wider (the owner's wider face): nothing touches, nothing is cut; a name that no longer fits its line wraps", function(pc, o)
    draw(pc, o, logOpts(), nil, LOG_BOX, { wider = 1.5 })
  end)

  Scenes.add("hub-cards-log-end", "The same log scrolled to its end: the zones in order (most quests first), the zones with one quest together last under \"Other zones\", each row saying its zone", function(pc, o)
    local _, v = draw(pc, o, logOpts(), nil, LOG_BOX)
    v:ScrollTo(v.total)
  end)

  -- (M1-089, M1-095, 2026-12-15) reputation beside experience and money; the rows elsewhere ONE line each: the mark
  -- and the name out at the left margin, the zone and the place in it, the rest at the right margin, cut by the
  -- game's own "..." (the name first). The zone + place pair is the longest in the data (Stranglethorn Vale,
  -- Nesingwary's Expedition); quests, amounts and factions made up. Shown at the column's narrowest (380) and widest
  -- usual width (460), each with the wide-face stand-in.
  local REP_HERE = {
    { quest = 9851, name = "Bloodscalp Insight", level = 38, colour = "yellow", xp = 3300, money = 2500,
      reps = { "250 Undercity", "75 Darkspear Trolls", "50 Orgrimmar" },
      objectives = { { text = "Bloodscalp Tusk", have = 4, need = 10, place = { text = "Bloodscalp Ruins", at = { zone = "m1434", x = 24, y = 15 } } } } },
  }
  local REP_ELSE = {
    { quest = 9861, name = "Trouble in the Deeps", done = true, zone = "Ashenvale", zoneKey = "m1440", xp = 220, reps = { "250 Undercity" },
      handIn = { who = "Je'neu Sancrea", place = "Zoram'gar Outpost" } },
    { quest = 9862, name = "Panther Mastery", done = true, zone = "Stranglethorn Vale", zoneKey = "m1434", xp = 3300, money = 2500,
      reps = { "~75 Booty Bay" }, handIn = { who = "Hemet Nesingwary Jr.", place = "Nesingwary's Expedition" } },
    { quest = 9863, name = "The Defense of Grom'gol", done = true, zone = "Stranglethorn Vale", zoneKey = "m1434", xp = 2850, money = 1800,
      reps = { "350 Orgrimmar", "100 Darkspear Trolls", "75 Thunder Bluff" }, handIn = { who = "Commander Aggro'gosh", place = "Grom'gol Base Camp" } },
    { quest = 9864, name = "Supplies for the Front", done = true, zone = "The Barrens", zoneKey = "m1413", xp = 950, money = 400,
      handIn = { who = "Sergra Darkthorn" } },
    { quest = 9871, name = "Raptor Mastery", zone = "Stranglethorn Vale", zoneKey = "m1434", xp = 3100, money = 2200, reps = { "150 Booty Bay", "-25 Bloodsail Buccaneers" }, progress = { done = 3, of = 10 } },
    { quest = 9872, name = "Tiger Mastery", zone = "Stranglethorn Vale", zoneKey = "m1434", xp = 2900, progress = { done = 0, of = 10 } },
    { quest = 9873, name = "Into the Scarlet Monastery", zone = "Tirisfal Glades", zoneKey = "m1420", xp = 4200, money = 3000,
      reps = { "250 Undercity", "100 Orgrimmar", "100 Thunder Bluff" }, progress = { done = 0, of = 1 },
      dungeon = { key = "m435", name = "Scarlet Monastery", kind = "dungeon", words = "Scarlet Monastery (dungeon)" } },
    { quest = 9874, name = "The Ashenvale Hunt", zone = "Ashenvale", zoneKey = "m1440", xp = 1650, reps = { "~75 Orgrimmar" } },
  }
  Scenes.HUB_CARDS_REP = { here = REP_HERE, elsewhere = REP_ELSE, tracked = { [9862] = true, [9871] = true } }
  local function repOpts() return { quests = REP_HERE, elsewhere = REP_ELSE, tracked = Scenes.HUB_CARDS_REP.tracked, cap = 25 } end
  for _, wd in ipairs({ 380, 460 }) do
    local bx = { x = 1279 - wd, y = 113, w = wd, h = 420 }
    Scenes.add("hub-cards-rep-" .. wd, "Your quests " .. wd .. " wide (M1-089, M1-095): reputation after experience and money on the open card (three factions: the biggest and \"+2\") and on every row; the rows elsewhere one line each, the \"?\" / \"!\" and the name at the left margin, the zone and the place where a ready quest is handed in (\"Stranglethorn Vale, Nesingwary's Expedition\", the longest pair in the data), the rest at the right margin; a short line gives up the money, the faction's name (\"250 rep\"), the experience, then cuts the place (never inside its zone's name); the name is cut by the game's \"...\", whole in its tooltip; a gain and a loss (\"150 Booty Bay, -25 Bloodsail Buccaneers\"); a quest with no reputation; a dungeon quest; an estimate with its \"~\"", function(pc, o)
      draw(pc, o, repOpts(), nil, bx, { fit = true })
    end)
    Scenes.add("hub-cards-rep-" .. wd .. "-wide-font", "The same " .. wd .. " wide with every text measured 50% wider (the owner's wider face): the same order; DONE, the track box and the tag never move", function(pc, o)
      draw(pc, o, repOpts(), nil, bx, { wider = 1.5, fit = true })
    end)
  end

  -- (M1-102) the levels and the kind symbols: three cards of Arathi Highlands (a plain one, the owner's PvP example
  -- "The Battle for Arathi Basin!", an elite one), and rows elsewhere with a dungeon, a raid, a PvP, an elite and two
  -- plain quests (names made up where the data has another quest of that name; "Conquering Arathi Basin" at its real level 29; a long
  -- title that wraps)
  local KIND_HERE = {
    { quest = 9951, name = "Foul Magics", level = 33, minLevel = 28, colour = "yellow", xp = 2700, money = 1500, reps = { "250 Undercity" },
      objectives = { { text = "Cursed Totem", have = 2, need = 6, place = { text = "Witherbark Village", at = { zone = "m1417", x = 66, y = 66 } } } } },
    { quest = 9952, name = "The Battle for Arathi Basin!", level = 35, minLevel = 30, colour = "orange", xp = 5600, kindKeys = { "pvp" },
      objectives = { { text = "Mine Assaulted", have = 0, need = 1 }, { text = "Lumber Mill Assaulted", have = 1, need = 1, done = true },
        { text = "Blacksmith Assaulted", have = 0, need = 1 }, { text = "Stable Assaulted", have = 0, need = 1 } } },
    { quest = 9953, name = "Trol'kalar", level = 38, minLevel = 30, colour = "red", xp = 3900, money = 2200, kindKeys = { "elite" },
      objectives = { { text = "Trol'kalar", have = 0, need = 1, place = { text = "Stromgarde Keep", at = { zone = "m1417", x = 22, y = 60 } } } } },
    { quest = 9954, name = "The Lost Relics of the Old Stromgarde Kings", level = 37, minLevel = 30, colour = "yellow", xp = 3300, money = 1900,
      objectives = { { text = "Relic of Stromgarde", have = 1, need = 4, place = { text = "Stromgarde Keep", at = { zone = "m1417", x = 24, y = 62 } } } } },
  }
  local KIND_ELSE = {
    { quest = 9961, name = "The Hammer May Fall", level = 36, minLevel = 32, colour = "yellow", done = true, zone = "Arathi Highlands", zoneKey = "m1417",
      xp = 3100, money = 1800, reps = { "250 Undercity" }, handIn = { who = "Tunkk", place = "Hammerfall" } },
    { quest = 9962, name = "Into The Scarlet Monastery", level = 42, minLevel = 33, colour = "orange", done = true, zone = "Tirisfal Glades", zoneKey = "m1420",
      xp = 4900, money = 3000, reps = { "350 Undercity" }, kindKeys = { "dungeon" }, handIn = { who = "Varimathras", place = "Undercity" },
      dungeon = { key = "m435", name = "Scarlet Monastery", kind = "dungeon", words = "Scarlet Monastery (dungeon)" } },
    { quest = 9963, name = "Conquering Arathi Basin", level = 29, minLevel = 20, colour = "red", zone = "Arathi Highlands", zoneKey = "m1417",
      xp = 0, kindKeys = { "pvp" }, progress = { done = 0, of = 1 } },
    { quest = 9964, name = "Wanted: Lost Ones", level = 33, minLevel = 28, colour = "green", zone = "Hillsbrad Foothills", zoneKey = "m1424", xp = 2200, money = 900 },
    { quest = 9965, name = "The Broodmother's Hoard of Scales", level = 60, minLevel = 60, colour = "red", zone = "Burning Steppes", zoneKey = "m1428",
      xp = 8800, money = 9000, kindKeys = { "raid" }, progress = { done = 0, of = 1 },
      dungeon = { key = "m249", name = "Onyxia's Lair", kind = "raid", words = "Onyxia's Lair (raid)" } },
    { quest = 9966, name = "Hints of a New Plague?", level = 34, minLevel = 29, colour = "yellow", zone = "Hillsbrad Foothills", zoneKey = "m1424",
      xp = 2900, money = 1200, kindKeys = { "elite" }, progress = { done = 1, of = 2 } },
  }
  Scenes.HUB_CARDS_KINDS = { here = KIND_HERE, elsewhere = KIND_ELSE, tracked = { [9963] = true } }
  local function kindOpts() return { quests = KIND_HERE, elsewhere = KIND_ELSE, tracked = Scenes.HUB_CARDS_KINDS.tracked, cap = 25, levels = true } end
  for _, wd in ipairs({ 380, 460 }) do
    local bx = { x = 1279 - wd, y = 113, w = wd, h = 560 }
    Scenes.add("hub-cards-kinds-" .. wd, "Your quests " .. wd .. " wide (M1-102): each card's level in its difficulty colour and lowest level after its title (\"33 \194\183 min 28\"), each row's level after its name; the kind symbol before the name of an elite, a PvP (\"The Battle for Arathi Basin!\"), a dungeon and a raid quest; plain ones with none", function(pc, o)
      draw(pc, o, kindOpts(), nil, bx, { fit = true })
    end)
    Scenes.add("hub-cards-kinds-" .. wd .. "-wide-font", "The same " .. wd .. " wide with every text measured 50% wider (the owner's wider face): a title is cut before its levels, a row's level leaves after the money", function(pc, o)
      draw(pc, o, kindOpts(), nil, bx, { wider = 1.5, fit = true })
    end)
  end

  Scenes.add("hub-cards-log-done", "The same log under the chip Done: the quests ready to hand in, here and elsewhere, and nothing else (the chip counts both)", function(pc, o)
    draw(pc, o, logOpts(), function(data) data.setChip("done") end, LOG_BOX)
  end)
end
