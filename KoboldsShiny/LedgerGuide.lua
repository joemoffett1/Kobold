-- Level at map size. This is a second presentation of LedgerLevel's plan. Keep a single
-- route, selection, progress record and set of choices for both window sizes and /kobold.
local NS, UI = KoboldsShinyNS, KoboldsShinyUI
if not (NS and NS.levelControls) then return end
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
local GOLD, MUTED, GREEN, RED = "|cffffd07b", "|cffc4ae8f", "|cff91da86", "|cffff8d76"
local BOOK = "Interface\\Icons\\INV_Misc_Book_09"
local function show(f, on)
  if on then f:Show() else f:Hide() end
end
local box, text, metric = UI.box, UI.singleLine, UI.metric
local function icon(host)
  local t = host:CreateTexture(nil, "ARTWORK")
  t:SetTexCoord(0.06, 0.94, 0.06, 0.94)
  local rim = UI.rule(host, 0.62, 0.48, 0.29, 1)
  rim:SetPoint("TOPLEFT", t, "TOPLEFT", -1, 1)
  rim:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 1, -1)
  return t
end
local function coins(v)
  if not v then return RED .. "?|r" end
  local n, m = floor(math.abs(v) + 0.5), UI.MARK
  return (n >= 10000 and floor(n / 10000) .. m.g .. " " or "")
    .. (n >= 100 and floor(n / 100) % 100 .. m.s .. " " or "") .. n % 100 .. m.c
end
local function cost(v)
  return (v and v < 0) and (GREEN .. "+" .. coins(v) .. "|r") or coins(v)
end
local function duration(v)
  if not v then return "-" end
  v = floor(v + 0.5)
  if v >= 3600 then return floor(v / 3600) .. "h " .. floor(v / 60) % 60 .. "m" end
  return (v >= 60 and floor(v / 60) .. "m " or "") .. v % 60 .. "s"
end
local function band(label, value)
  return { left = GOLD .. label .. "|r", right = value, band = true }
end
local function copy(row)
  local x = {}
  for k, v in pairs(row or {}) do x[k] = v end
  return x
end
local function amount(title, w, drop)
  return { title = title, width = w, align = "RIGHT", drop = drop }
end
local function name(title, w)
  return { title = title, min = w, flex = 1 }
end
local STEPS = {
  { title = "Skill", width = 84, fixed = true }, name("Recipe", 198), amount("Crafts", 46),
  amount("Skill-up", 58, 1), amount("Casting", 66, 2), amount("Net cost", 90),
  { title = "Plan", width = 138, drop = 3 },
}
local BUY = { name("Material", 106), amount("Need", 44, 1), amount("In bags", 55, 2), amount("Buy", 40),
  amount("Pay up to", 86, 3), amount("Cost", 94), { title = "From", width = 108, fixed = true } }
local PARTS = { name("Part", 112), amount("Need", 48), amount("In bags", 56, 1), amount("Buy each", 88),
  amount("Make each", 96), { title = "Choice", width = 112 } }
local SELL = { name("Product", 132), amount("Vendor", 90), amount("Auction house", 130), { title = "Sell to", width = 122 } }
local LEARN = { name("Recipe", 130), amount("Skill", 44), { title = "Source", min = 120, flex = 1, drop = 1 },
  amount("Fee", 82), { title = "Location", width = 96 } }
local SECTIONS = { { "Buy", BUY }, { "Parts", PARTS }, { "Sell", SELL }, { "Learn", LEARN } }
local DETAIL = {
  { key = "left", flex = 1, min = 122 }, { key = "qty", width = 36, align = "RIGHT", fixed = true },
  { key = "cap", width = 83, align = "RIGHT", drop = 1 }, { key = "right", width = 93, align = "RIGHT" },
}

-- The list shows one row per range. Keep the original link, menu and tooltip on that row.
local function stepLine(row, rec, pr)
  local s, g = copy(row), rec.g
  local i = rec.i
  local recipe, note, count, pct, seconds, net = RED .. "No recipe|r", "Select to see why", "-", "-", "-", "-"
  local done = pr and (pr.finished or i < (pr.step or 1))
  if g.r then
    recipe = (row.make and row.make:match("^(|c%x%x%x%x%x%x%x%x)") or "") .. g.r.name .. "|r"
    local tags = {}
    if row.over then tags[#tags + 1] = RED .. "Over limit|r" end
    if row.own then tags[#tags + 1] = "Your choice" end
    if #rec.ranks > 0 then tags[#tags + 1] = "Train rank" end
    if #rec.need > 0 then tags[#tags + 1] = "Learn first" end
    local sells = UI.plainText(row.sells or "")
    if g.stock then tags[#tags + 1] = "Keep for later"
    elseif sells ~= "" then tags[#tags + 1] = sells == "AH" and "Sell on AH" or (sells == "vendor" and "Vendor" or sells) end
    note = #tags > 0 and table.concat(tags, " · ") or "Ready to craft"
    count = g.all or g.crafts
    if pr and pr.step == i and pr.left and not g.stock then count = pr.left end
    s.rate = min(1, (g.to - g.from) / max(1, g.exp or g.crafts))
    pct = string.format("%.0f%%", 100 * s.rate)
    seconds = not g.stock and duration(g.time) or "-"
    net = g.stock and (MUTED .. "Included|r") or cost(g.net)
  end
  s.done, s.current = done, pr and pr.step == i and not done
  if done then count, note = "-", GREEN .. "Complete|r"
  elseif s.current then note = GOLD .. "Now  |r" .. note end
  s.note = note
  s.tip=copy(row.tip)
  table.insert(s.tip,1,note)
  s.cols = { g.from .. "  >  " .. g.to, recipe, count, pct, seconds, net, MUTED..note.."|r" }
  return s
end

local function dressStep(t, b, r)
  if not r.step then
    if rawget(b,"number") then b.number:Hide() b.track:Hide() b.fill:Hide() end
    b:SetAlpha(1)
    return
  end
  if not rawget(b, "number") then
    b.number = text(b, "GameFontNormalSmall", "CENTER")
    b.track = UI.rule(b, 0.37, 0.30, 0.19, 0.65)
    b.fill = UI.rule(b)
  end
  b.number:Show()
  local x, w = t.xs[2], t.ws[2]
  local pics = not UI.plain() and UI.opt("icons")
  local size=t.d.icon
  local inset=pics and size+5 or 0
  box(b.number,b,1,0,t.xs[1]-3,t.rowH)
  b.number:SetText(r.done and (GREEN.."+|r") or (GOLD..r.step.."|r"))
  if pics then box(b.icon,b,x,floor((t.rowH-size)/2),size,size) end
  box(b.cells[2],b,x+inset,0,w-inset,t.rowH)
  local rate = r.rate
  show(b.track, rate and t.shown[4])
  show(b.fill, rate and t.shown[4])
  if t.shown[4] and rate then
    local right = t.xs[4] + t.ws[4]
    local red, green = rate >= 0.4 and 1 or 0.56, rate >= 0.8 and 0.55 or 0.81
    box(b.cells[4], b, t.xs[4], 0, t.ws[4], t.rowH-2)
    b.cells[4]:SetTextColor(red, green, 0.25)
    box(b.track, b, right - 46, t.rowH-3, 46, 2)
    box(b.fill, b, right - 46, t.rowH-3, max(1,floor(46 * rate + 0.5)), 2)
    b.fill:SetColorTexture(red, green, 0.25, 1)
  end
  b:SetAlpha(r.done and 0.65 or 1)
end

local function rowsFor(rows, cur, pr)
  local steps, whole, controls, extras = {}, { {}, {}, {}, {} }, {}, {}
  for _, r in ipairs(rows) do
    if r.lv == "steps" and r.step and not r.sub then
      steps[#steps + 1] = stepLine(r, cur.recs[r.step], pr)
    elseif r.lv == "all" and r.empty then
      steps[#steps + 1] = r
    elseif r.lv == "whole" and not r.button then
      if r.learnRow then
        local x, e = copy(r), r.lesson
        x.cols = { e.r.name, e.at, r.where ~= "" and r.where or e.text, r.c2, r.right }
        whole[4][#whole[4] + 1] = x
      elseif r.pickItem then
        local x = copy(r)
        x.cols = { r.name, r.need, r.bags, r.c1, r.c2, r.right }
        whole[2][#whole[2] + 1] = x
      elseif r.sellItem then
        local x = copy(r)
        x.cols = { r.name, r.c1, r.c2, r.right }
        whole[3][#whole[3] + 1] = x
      elseif r.haveItem then
        controls[r.item] = r
      end
    elseif r.lv == "step" and not r.button then
      extras[#extras + 1] = r
    end
  end
  return steps, whole, controls, extras
end

-- Preview the same steps as Shopping without changing the player's saved targets.
local function buyRows(shop, controls)
  local list = {}
  for _, b in ipairs(shop.buy) do
    local x = copy(controls and controls[b.item])
    local n, top = b.toBuy, b.payUpTo
    local short = n > 0 and (b.noPrice or (b.short or 0) > 0)
    local price = n == 0 and "-" or (short and RED .. "Short|r" or coins(b.cost))
    x.item, x.haveItem, x.buy, x.amount, x.top = b.item, b.item, n, b.cost, top
    x.name, x.need, x.bags = NS.itemText(b.item), b.need, b.bags
    x.cols = { x.name, b.need, b.bags > 0 and b.bags or "-", n > 0 and n or GREEN .. "Got it|r",
      n > 0 and coins(top) or "-", price, b.how }
    x.tip = { NS.itemName(b.item), b.need .. " needed, " .. b.bags .. " in bags and bank. Buy " .. n .. ".",
      n == 0 and "Already covered." or (short and "Price or supply incomplete. Check the auction house before buying."
      or ("Pay up to " .. coins(top) .. " each. Total " .. coins(b.cost) .. ".")),
      "Click to search at the auction house. Shift-click to link." }
    if x.control then
      x.control = copy(x.control)
      if x.control.text:find("^Auto") then x.control.text = b.how end
    end
    list[#list + 1] = x
  end
  for _, b in ipairs(shop.have) do
    local x = copy(controls and controls[b.item])
    x.item, x.haveItem = b.item, b.item
    x.cols = { NS.itemText(b.item), b.need, b.bags, "-", "-", "-", "Have it" }
    list[#list + 1] = x
  end
  return list, shop.cost, shop.nShort > 0 or shop.nNoPrice > 0 or shop.warning ~= nil
end

local function routeShop(cur, pr)
  local segs, extra = {}, 0
  for i, g in ipairs(cur.route.segs) do
    if g.r then
      local n, safe = NS.stepCounts({ i = i, g = g, n = g.all or g.crafts, progress = pr, ctx = cur.ctx })
      extra = extra + safe - n
      if n > 0 then
        segs[#segs + 1] = { kind = "step", id = g.r.id, stock = g.stock, n = NS.routeSafe() and safe or n }
      end
    end
  end
  return NS.shopPreview(cur.ctx, segs), extra
end

-- Once started, keep these tabs useful without offering choices that would re-plan the route.
local FIXED_PARTS = { name("Part", 130), amount("Need", 60), amount("In bags", 70), amount("Remaining", 90), amount("Source", 94) }
local FIXED_SELL = { name("Product", 130), amount("Crafts", 66), amount("Planned sales", 120), amount("Sell to", 108) }
local function fixedChoices(cur, sections, shop)
  local function part(b, n, action)
    local r = { item = b.item, pickItem = b.item, cols = { NS.itemText(b.item), b.need, b.bags, n, action },
      tip = { NS.itemName(b.item), "Plan again to change the source." } }
    sections[2][#sections[2] + 1] = r
  end
  for _, b in ipairs(shop.make) do part(b, b.toMake, "Make") end
  for _, b in ipairs(shop.buy) do
    local p = b.part and cur.ctx.part(b.item)
    if p and p.r then part(b, b.toBuy, b.how) end
  end
  for _, b in ipairs(shop.have) do if b.part then part(b, 0, "Have it") end end
  for _, g in ipairs(cur.route.segs) do
    if g.r and not g.stock and g.r.made > 0 then
      local way = g.rec and g.rec.way
      sections[3][#sections[3] + 1] = { item = g.r.made, recipe = g.r.id, sellItem = g.r.made,
        cols = { NS.itemText(g.r.made, g.r.name), g.crafts, coins(g.cost - g.net), way or "-" },
        tip = { g.r.name, "Per step, at the prices saved when you started. Plan again to update." } }
    end
  end
end

local function rankRows(prof, ranks, pr)
  local list, cost, unknown = {}, 0, false
  for _, at in ipairs(ranks or {}) do
    if not pr or (at >= pr.skill and not pr.finished) then
      local rank = NS.rankAt and NS.rankAt(prof, at)
      local trainer = rank and rank.trainer
      local label = "Train " .. (rank and rank.name or "next rank") .. " at " .. at
      list[#list + 1] = band(label, coins(rank and rank.fee))
      if rank and rank.fee then cost = cost + rank.fee else unknown = true end
      if trainer then
        local where = trainer.name .. (trainer.zone and " · " .. trainer.zone or "")
        local x = { left = where, pin = trainer, tip = { label, where } }
        if NS.pin and NS.pinnable and NS.pinnable(trainer) then
          x.control = { kind = "button", text = "Pin on map", func = function() NS.pin(trainer) end }
          x.right = "Pin on map"
        end
        list[#list + 1] = x
      end
    end
  end
  return list, cost, unknown
end
local function append(out, list)
  for _, r in ipairs(list) do out[#out + 1] = r end
end
local function wholeDetail(cur, pr, shop, total, short)
  local ranks, fees, unknown = rankRows(cur.prof, cur.ranks, pr)
  local learn, missing = cur.learnCost, cur.unknownLearn > 0
  if pr then
    learn, missing = 0, false
    for i, rec in ipairs(cur.recs) do
      if not pr.finished and i >= (pr.step or 1) then
        for _, e in ipairs(rec.need) do
          if not e.known then
            learn = learn + (e.cost or 0)
            if e.li.unknown then missing = true end
          end
        end
      end
    end
  end
  local function price(amount, partial)
    return coins(amount) .. (partial and RED .. " + ?|r" or "")
  end
  local budget = total + learn + fees
  local incomplete = short or missing or unknown
  local out = { band(pr and "Remaining purchases" or "Before you start"),
    { left = "Materials after bags", right = price(total, short) },
    { left = "Recipes and patterns", right = price(learn, missing) },
    { left = "Rank training", right = price(fees, unknown) },
    band("Gold to bring", price(budget, incomplete)) }
  out[5].budget, out[5].partial = budget, incomplete
  if incomplete then out[#out + 1] = { left = RED .. "Some prices or quantities are missing.|r" } end
  append(out, ranks)
  if shop.warning then out[#out + 1] = { left = RED .. shop.warning .. "|r" } end
  if #shop.make > 0 then
    out[#out + 1] = band("Keep these parts")
    for _, m in ipairs(shop.make) do
      out[#out + 1] = { item = m.item, recipe = m.r and m.r.id, left = NS.itemText(m.item), right = m.need .. " x",
        tip = { NS.itemName(m.item), "Used later in the route. Its materials are already on Buy." } }
    end
  end
  return out
end

local expandedSource
local function stepDetail(cur, s, extras, n)
  if not s.r then
    local lines = {}
    for _, r in ipairs(extras) do if r.left ~= "" and not r.stepHead then lines[#lines + 1] = r end end
    return lines
  end
  local g, rec = s.g, cur.recs[s.i]
  local out = rankRows(cur.prof, rec.ranks, s.progress)
  for _, r in ipairs(extras) do if r.own or r.rest then out[#out + 1] = r end end
  if #rec.need > 0 then out[#out + 1] = band("Learn first") end
  for _, e in ipairs(rec.need) do
    local lr = e.r
    local target, method, where = NS.learnPlace(lr)
    local label = lr.name .. (e.part and " (part)" or "")
    out[#out + 1] = { left = label, item = lr.pat > 0 and lr.pat or nil, recipe = lr.id, tip = e.tip,
      right = e.known and GREEN .. "Learned|r" or (e.li.unknown and RED .. "?|r" or coins(e.cost or 0)) }
    local line = { left = MUTED .. (where or e.text) .. "|r", tip = { lr.name, e.text, where }, pin = target }
    if target and NS.pin then
      line.right = "Pin on map"
      line.control = { kind = "button", text = line.right, func = function() NS.pin(target) end,
        tip = { "Pin on map", (method or "Trainer") .. " · " .. (where or "") } }
    end
    out[#out + 1] = line
    if NS.whereRows then
      local expanded = expandedSource == lr.id
      local sources = NS.whereRows(lr, expanded)
      if #sources > 0 then
        local showLabel = expanded and "Hide sources" or "All sources"
        out[#out + 1] = { left = MUTED .. "Where to learn|r", right = showLabel, sourceToggle = lr.id,
          control = { kind = "button", text = showLabel, func = function()
            expandedSource = not expanded and lr.id or nil
            NS.refresh()
          end } }
        if expanded then
          for _, source in ipairs(sources) do
            source.sourceOf = lr.id
            out[#out + 1] = source
          end
        end
      end
    end
  end
  if n > 0 then
    local shop = NS.shopPreview(cur.ctx, { { kind = "step", id = s.r.id, n = n, stock = g.stock } })
    local list, total, short = buyRows(shop)
    out[#out + 1] = band("Materials", n .. " crafts")
    out[#out + 1] = { left = MUTED .. "Material|r", qty = "Buy", cap = "Pay up to", right = "Cost" }
    for _, r in ipairs(list) do
      out[#out + 1] = { left = r.cols[1], qty = r.cols[4], cap = r.cols[5], right = r.cols[6], tip = r.tip,
        item = r.item, haveItem = r.item, buy = r.buy, amount = r.amount }
    end
    for _, m in ipairs(shop.make) do
      out[#out + 1] = { left = NS.itemText(m.item), item = m.item, recipe = m.r and m.r.id,
        qty = m.toMake, right = m.toMake > 0 and MUTED .. "Make|r" or GREEN .. "Got it|r" }
    end
    out[#out + 1] = { left = "Buy after bags", right = coins(total) .. (short and RED .. " + ?|r" or "") }
  else
    out[#out + 1] = band("Step complete")
  end
  -- Retain choices, alternatives, their reasons and Undo without duplicating their behavior.
  local choices, alternatives, financial = {}, {}, {}
  local alt, altTitle = false, band("Other recipes")
  for _, r in ipairs(extras) do
    if r.altHead then
      alt = true
      if r.compare then
        altTitle = band("Other recipes · " .. r.total, r.compare.text)
        altTitle.control, altTitle.compareToggle, altTitle.total = r.compare, true, r.total
      end
    elseif alt and r.left ~= "" then
      local line = copy(r)
      line.left, line.right = (r.left or ""):gsub("^ +", ""), r.c2
      if r.alt then line.qty, line.cap = r.need, r.c1 end
      alternatives[#alternatives + 1] = line
    elseif r.control and r.control.kind == "dropdown" then
      local line = copy(r)
      line.left, line.right = r.left:gsub("^ +", ""), r.c2
      choices[#choices + 1] = line
    elseif r.left == "Sells at" or r.left == "After sales" or r.left == "Casting" or r.left == "Materials" then
      financial[#financial + 1] = { left = r.left, right = r.c2, tip = r.tip }
    end
  end
  if #alternatives > 0 then out[#out + 1] = altTitle append(out, alternatives) end
  if #choices > 0 then out[#out + 1] = band("Recipe and material choices") append(out, choices) end
  if #financial > 0 then out[#out + 1] = band("Planned step") append(out, financial) end
  return out
end

-- The top strip is deliberately independent of table scrolling and Inspector visibility.

local function replanChoices(g)
  local plan, pr = g.plan, g.progress
  if not (plan and pr) then return {} end
  local function choice(label, from)
    local prof, finish = plan.prof, plan.to
    local range = prof .. " " .. from .. " to " .. finish
    return { text = label .. " · " .. from .. " to " .. finish, disabled = from >= finish, func = function()
      if from >= finish then return end
      NS.confirm("Replace the started plan with a new route for " .. range .. " using current prices?", "Plan again", function()
        if NS.startedPlan(prof) ~= plan or NS.settings().prof ~= prof then return end
        local slot = NS.planOf(prof)
        slot.from, slot.to = from, finish
        NS.forgetState(prof)
        NS.levelFollow(true)
        NS.resetScroll()
        NS.planAgain(true)
      end)
    end }
  end
  return { choice("Original range", plan.from), choice("Remaining range", pr.skill) }
end

local function makeBar(g, pg)
  local p = pg.planBar
  local head = UI.panel(g, "header", true)
  g.head, g.icon = head, icon(head)
  local function choice(parent, original)
    return UI.dropdown(parent, 120, function() return original.label:GetText() end, original.getItems, original.drop.tip)
  end
  g.prof, g.recipes, g.sell, g.who = choice(head, p.dProf), choice(head, p.dRecipes), choice(head, p.dSell), choice(g, p.dWho)
  g.fromLabel, g.toLabel = text(head, "GameFontNormalSmall"), text(head, "GameFontNormalSmall", "CENTER")
  g.fromLabel:SetText("From")
  g.toLabel:SetText(">")
  g.from, g.to = NS.rangeEdit(head, "from"), NS.rangeEdit(head, "to")
  g.mine = UI.button(head, "My skill", 65, p.bMine.runAction, p.bMine.tip, true)
  g.route = UI.button(head, "Route", 132, pg.bRoute.runAction, pg.bRoute.tip, true)
  g.start = UI.button(head, "Start this plan", 124, pg.bStart.runAction, pg.bStart.tip, true)
  UI.primary(g.start)
  g.strip, g.metrics = UI.panel(g), {}
  for i = 1, 6 do g.metrics[i] = metric(g.strip, i) end
  g.cover = UI.rule(g.metrics[1], 0.86, 0.61, 0.22, 1)
  g.cover:SetPoint("BOTTOMLEFT", 9, 3)
  g.cover:SetHeight(2)
  local function view(v)
    pg.onDetail(pg, "step")
    NS.levelView(v)
  end
  g.steps = UI.segment(g, "Steps", 100, function() view("steps") end, pg.bSteps.tip)
  g.whole = UI.segment(g, "Whole route", 112, function() view("whole") end, pg.bWhole.tip)
  g.copy = UI.button(g, "Copy plan", 93, pg.bCopy.runAction, pg.bCopy.tip, true)
  g.addRoute = UI.button(g, "Add route to list", 144, pg.bAddRoute.runAction, pg.bAddRoute.tip, true)
  g.again = UI.button(g, "Plan again", 106, function(self)
    if g.plan then UI.menu(self, self.getItems()) else pg.bRefresh.runAction() end
  end, { "Plan again", "Use current prices for the original range or the points you have left." }, true)
  g.again.getItems = function() return replanChoices(g) end
  g.details = UI.button(g, "Details", 74, function() pg.split:SetCollapsed(not pg.split:IsCollapsed()) end, pg.bDetails.tip, true)
  g.at = UI.stepper(g, { w = 45, min = function() return g.plan and g.plan.from or 1 end,
    max = function() return g.plan and g.plan.to or 300 end },
    function() return g.progress and g.progress.skill or 1 end,
    function(v)
      if g.plan and g.progress and g.progress.manual then
        NS.levelFollow(true)
        NS.planAt(g.plan.prof, v)
      end
    end)
  g.atLabel = text(g, "GameFontNormalSmall")
  g.atLabel:SetText("Skill")
  g.now = UI.button(g, "Current step", 104, function() NS.levelFollow(true) view("steps") end,
    "Follow the next skill point in the started plan.", true)
end
local function layoutBar(g, w, h)
  local narrow = w < 1090
  local tight = h < 600
  local hh, sh, gap = 40, tight and 43 or 46, 5
  local row = hh + sh + 2 * gap
  g.size, g.sh, g.narrow, g.tight = w, sh, narrow, tight
  box(g.head, g, 0, 0, w, hh)
  local function put(widget, x, width, height)
    height = height or 28
    box(widget, g.head, x, floor((hh - height) / 2), width, height)
  end
  put(g.icon, 10, 26, 26)
  put(g.prof, 52, narrow and 143 or 173, 32)
  g.prof.label:SetFontObject(narrow and "GameFontNormal" or "GameFontNormalLarge")
  local x = narrow and 205 or 243
  put(g.fromLabel, x, 34)
  put(g.from, x + 35, 50, 26)
  put(g.toLabel, x + 86, 18)
  put(g.to, x + 106, 50, 26)
  show(g.mine, not narrow)
  if not narrow then put(g.mine, x + 163, 73) end
  x = x + (narrow and 165 or 248)
  put(g.recipes, x, narrow and 135 or 154)
  put(g.sell, x + (narrow and 140 or 162), narrow and 101 or 119)
  local bw = narrow and 116 or 138
  put(g.start, w - bw - 12, bw, 30)
  local rw = min(196, w - bw - 28 - x - (narrow and 241 or 281))
  put(g.route, w - bw - 20 - rw, rw, 30)
  box(g.strip, g, 0, hh + gap, w, sh)
  for i, cell in ipairs(g.metrics) do
    local a, b = floor(w * (i - 1) / 6), floor(w * i / 6)
    cell.cw = b - a
    box(cell, g.strip, a, 0, b - a, sh)
  end
  box(g.steps, g, 0, row, 97, 28)
  box(g.whole, g, 99, row, 110, 28)
  box(g.who, g, 220, row, narrow and 92 or 127, 28)
  local sx = narrow and 321 or 361
  box(g.atLabel, g, sx, row, 30, 28)
  box(g.at, g, sx + 30, row + 3)
  g.nowX = sx + 139
  box(g.now, g, g.nowX, row, 105, 28)
  box(g.details, g, w - 76, row, 76, 28)
  box(g.addRoute, g, w - 222, row, 139, 28)
  box(g.copy, g, w - 322, row, 93, 28)
  box(g.again, g, w - 430, row, 101, 28)
  if narrow then box(g.mine, g, 325, row, 74, 28) end
  g:SetSize(w, row + 30)
  return row + 30
end

local function fillBar(g, pg, cur, s, whole)
  local p, pr = pg.planBar, s and s.progress
  g.progress, g.plan = pr or false, cur and cur.started or false
  p:Refresh()
  for _, d in ipairs({ g.prof, g.recipes, g.sell, g.who }) do d:Refresh() end
  g.icon:SetTexture(NS.profIcon(cur and cur.prof or NS.settings().prof) or BOOK)
  if cur then
    if not g.from:HasFocus() then g.from:SetText(tostring(cur.from)) end
    if not g.to:HasFocus() then g.to:SetText(tostring(cur.to)) end
  end
  local routeLabel = NS.routeLabel(nil, true):gsub("^Route: (%l)", function(letter) return "Route · " .. letter:upper() end)
  g.route:SetLabel((routeLabel:gsub("^Route: ", "Route · ")))
  g.start:SetLabel(g.plan and "Forget plan" or "Start this plan")
  g.start:SetEnabled(not pg.bStart.off, pg.bStart.why)
  g.addRoute:SetLabel(g.plan and "Add remaining" or "Add route to list")
  g.addRoute:SetEnabled(not pg.bAddRoute.off, pg.bAddRoute.why)
  show(g.addRoute, not whole or pg.split.rightW <= 0 or not pg.detailMine(pg))
  g.steps:SetLabel(s and ("Steps · " .. s.count) or "Steps")
  g.steps:Select(not whole)
  g.whole:Select(whole)
  g.details:SetLabel(pg.split.rightW > 0 and "Hide info" or "Details")
  show(g.at, pr and pr.manual)
  show(g.atLabel, pr and pr.manual)
  if pr and pr.manual then g.at:Refresh() end
  show(g.mine, not (g.narrow and pr))
  show(g.now, pr and not pr.finished and g.size >= g.nowX + 544)
  local tot = cur and cur.route and cur.route.tot
  for i, cell in ipairs(g.metrics) do
    local orig = pg.cells[i]
    local r = orig.sumRow
    local label, val = r and r.left, r and r.right
    if i == 1 then
      label = pr and "Progress" or "Coverage"
      val = (orig.value:GetText() or ""):gsub(" of ", " / ")
      if not r then val = "-" end
      local fraction = pr and orig.fraction or (tot and 1 - tot.gaps / max(1, cur.to - cur.from) or 0)
      g.cover:SetWidth(max(1, floor((cell.cw - 18) * fraction)))
      show(g.cover, fraction > 0)
    elseif tot then
      if i == 3 then val = duration(tot.time) end
      if i == 4 then val = coins(tot.cost) end
      if i == 5 and cur.unknownLearn == 0 then val = coins(cur.learnCost) end
      if i == 6 then val = cost((NS.settings().sales == "off" and tot.cost or tot.net) + cur.learnCost) end
    end
    cell:Set(cell.cw, g.sh, label, val, r and r.tip)
  end
end

local function makeDetail(g, pg)
  local p = CreateFrame("Frame", nil, pg.split.right)
  p:SetPoint("TOPLEFT")
  g.detail = p
  p.head = UI.panel(p, "header")
  p.icon = icon(p.head)
  p.name, p.sub = text(p.head, "title"), text(p.head, "GameFontHighlightSmall")
  p.sub:SetTextColor(0.89, 0.76, 0.56)
  local function move(n)
    local s = NS.levelStep()
    if s then NS.levelSelect(s.i + n) end
  end
  p.prev = UI.button(p.head, "<", 26, function() move(-1) end, "Previous step", true)
  p.next = UI.button(p.head, ">", 26, function() move(1) end, "Next step", true)
  p.strip = UI.panel(p)
  p.metrics = { metric(p.strip, 1), metric(p.strip, 2), metric(p.strip, 3, "RIGHT") }
  p.safe = UI.check(p, "Buy for bad luck", NS.routeSafe, NS.routeSafe,
    { "Buy for bad luck", "Use the number of crafts that covers about 9 in 10 attempts per step. The plan totals above stay at the expected counts." })
  p.luck = text(p, "GameFontHighlightSmall", "RIGHT")
  p.luck:SetTextColor(0.85, 0.72, 0.50)
  p.list = NS.levelControls(UI.table(p, DETAIL, { header = false, rowH = 27, controlW = 107,
    onClick = NS.rowClick, onEnter = NS.rowEnter, onLeave = NS.rowLeave }))
  p.recipe = UI.button(p, "Recipe", 100, pg.pane.bRecipe.runAction, pg.pane.bRecipe.tip, true)
  p.scan = NS.scanControl(UI.button(p, "Scan step", 96, pg.pane.bScan.runAction, pg.pane.bScan.tip, true))
  p.scanRoute = NS.scanControl(UI.button(p, "Scan route", 114, pg.bScanRoute.runAction, pg.bScanRoute.tip, true))
  p.shop = UI.button(p, "Add step", 126, function()
    if NS.levelView() == "whole" then pg.bAddRoute.runAction() else pg.pane.bShop.runAction() end
  end, "Put the displayed quantities on Shopping.", true)
  UI.primary(p.shop)
  p.reached = UI.button(p, "Reached", 98, pg.pane.reached.runAction, pg.pane.reached.tip, true)
  p:Hide()
end

local function setMetrics(p, s, n, w, h)
  local g = s.g
  local ix = s.progress and s.progress.step == s.i and max(1, s.progress.skill - g.from + 1) or 1
  local a, b = g.cs[ix] or g.cs[1], g.cs[#g.cs]
  local function pct(x)
    return (x >= 0.85 and "|cffffac57" or (x < 0.35 and GREEN or GOLD)) .. string.format("%.0f%%", x * 100) .. "|r"
  end
  local labels = { s.progress and "Crafts left" or (g.stock and "Make ahead" or "Expected crafts"), "Stop at skill", "Chance per cast" }
  local values = { n .. " x", g.to, pct(a) .. (a ~= b and (" > " .. pct(b)) or "") }
  local boundaries = { 0, floor(w * 0.34), floor(w * 0.63), w }
  for i, c in ipairs(p.metrics) do
    local x, cw = boundaries[i], boundaries[i + 1] - boundaries[i]
    box(c, p.strip, x, 0, cw, h)
    c:Set(cw, h, labels[i], values[i], { labels[i], i == 3 and "First and last chance of a skill point in this range." or nil })
  end
end

local function fillDetail(g, pg, s, whole, rows, n, extra)
  local p, w, h = g.detail, pg.split.rightW, pg.split.h
  local tight = h < 430
  local hh, sh = tight and 50 or 65, tight and 44 or 57
  local w2, y = w - 20, hh + 8
  p:SetSize(w, h)
  box(p.head, p, 1, 1, w - 2, hh)
  box(p.icon, p.head, 12, floor((hh - 38) / 2), 38, 38)
  local width = w - (whole and 80 or 135)
  box(p.name, p.head, 62, floor(hh / 2) - 21, width, 23)
  box(p.sub, p.head, 62, floor(hh / 2) + 2, width, 17)
  local cur, step = NS.current(), s.g
  local title = whole and (cur.prof .. "  " .. cur.from .. " > " .. cur.to) or (s.r and s.r.name or "No usable recipe")
  p.name:SetText(title)
  p.sub:SetText(whole and ("Whole route · " .. s.count .. " steps")
    or ("Step " .. s.i .. " of " .. s.count .. "  ·  Skill " .. step.from .. " > " .. step.to))
  p.icon:SetTexture(not whole and s.r and UI.iconOf({ item = s.r.made > 0 and s.r.made or nil, recipe = s.r.id }) or NS.profIcon(cur.prof) or BOOK)
  box(p.prev, p.head, w - 67, floor((hh - 26) / 2), 26, 26)
  box(p.next, p.head, w - 38, floor((hh - 26) / 2), 26, 26)
  show(p.prev, not whole)
  show(p.next, not whole)
  p.prev:SetEnabled(s.i > 1)
  p.next:SetEnabled(s.i < s.count)
  local stats = not whole and s.r
  show(p.strip, stats)
  if stats then
    box(p.strip, p, 10, y, w2, sh)
    setMetrics(p, s, n, w2, sh)
    y = y + sh
  end
  show(p.safe, extra > 0)
  show(p.luck, extra > 0)
  if extra > 0 then
    box(p.safe, p, 13, y + 3)
    p.safe.label:SetText(whole and ("Buy for bad luck (+" .. extra .. " crafts)") or ("Buy for " .. (n + extra) .. " crafts"))
    p.safe:Refresh()
    p.luck:SetText(whole and "" or ("~90% to reach " .. step.to))
    box(p.luck, p, w - 163, y + 4, 150, 20)
    y = y + 30
  end
  local manual = stats and s.progress and s.progress.manual and s.progress.step == s.i
  show(p.reached, manual)
  show(p.recipe, not whole)
  show(p.scan, not whole)
  show(p.scanRoute, whole)
  local x = 10
  local function action(b, width)
    box(b, p, x, h - 36, width, 28)
    x = x + width + 6
  end
  if whole then
    action(p.scanRoute, floor(w2 * 0.4))
  else
    action(p.recipe, manual and floor(w2 * 0.21) or floor(w2 * 0.3))
    p.scan:SetLabel(manual and "Scan" or "Scan step")
    action(p.scan, manual and floor(w2 * 0.18) or floor(w2 * 0.29))
    p.recipe:SetEnabled(s.r ~= nil)
    if manual then
      p.reached:SetLabel("Reached " .. step.to)
      action(p.reached, max(91, floor(w2 * 0.25)))
    end
  end
  action(p.shop, w - x - 10)
  p.shop:SetLabel(whole and (g.plan and "Add remaining" or "Add route to list") or "Add step")
  p.shop:SetEnabled(whole and not pg.bAddRoute.off or (not whole and s.r and n > 0 and NS.shopAdd ~= nil),
    "No crafts remaining in this selection.")
  local key = whole and "whole" or s.i
  if p.key ~= key or p.prof ~= cur.prof then p.list.offset = 0 end
  p.key, p.prof = key, cur.prof
  box(p.list, p, 10, y + 4)
  p.list.opts.rowH = nil
  p.list:Layout(w2, h - y - 48)
  p.list:SetRows(rows)
  p:Show()
end

local function buildGuide(pg)
  local g = CreateFrame("Frame", nil, pg.frame)
  box(g, pg.frame, 0, 0)
  g.section = 1
  g.progress, g.plan = false, false
  makeBar(g, pg)
  makeDetail(g, pg)
  g.left = CreateFrame("Frame", nil, pg.split.left)
  g.left:SetPoint("TOPLEFT")
  g.list = UI.table(g.left, STEPS, { headH = 23, tightBelow = 600, decorate = dressStep,
    onClick = NS.rowClick, onEnter = NS.rowEnter, onLeave = NS.rowLeave, selected = pg.selected, empty = pg.empty })
  box(g.list, g.left, 0, 0)
  g.items = NS.levelControls(UI.table(g.left, BUY, { headH = 23,
    onClick = NS.rowClick, onEnter = NS.rowEnter, onLeave = NS.rowLeave,
    empty = function()
      local reasons = { "No purchases left", "No crafted parts", "No sales to compare", "No recipes to learn" }
      return { icon = BOOK, title = reasons[g.section],
        text = g.plan and "The started plan keeps its original choices. Plan again to review new ones." or "This route has no entries in this section." }
    end }))
  box(g.items, g.left, 0, 36)
  g.tabs = {}
  for i, pair in ipairs(SECTIONS) do
    local b = UI.segment(g.left, pair[1], 76, function()
      g.section, g.items.offset = i, 0
      NS.refresh()
    end)
    box(b, g.left, (i - 1) * 80, 0, 78, 28)
    g.tabs[i] = b
  end
  g:SetScript("OnHide", function() g.left:Hide() g.detail:Hide() end)
  function g:Fill(rows, cur, s, open)
    local whole = NS.levelView() == "whole" and s ~= nil
    fillBar(g, pg, cur, s, whole)
    local w, h = pg.split.leftW, pg.split.h
    g.left:SetSize(w, h)
    g.left:Show()
    local pr = s and s.progress
    local steps, sections, controls, extras = rowsFor(rows, cur, pr)
    show(g.list, not whole)
    show(g.items, whole)
    for i, button in ipairs(g.tabs) do
      show(button, whole)
      button:Select(g.section == i)
    end
    local n, safe, extra, detail = 0, 0, 0
    if whole then
      local shop, additional = routeShop(cur, pr)
      local total, short
      sections[1], total, short = buyRows(shop, controls)
      if g.plan then fixedChoices(cur, sections, shop) end
      extra = additional
      for i, pair in ipairs(SECTIONS) do g.tabs[i]:SetLabel(pair[1] .. " · " .. #sections[i]) end
      local cols = SECTIONS[g.section][2]
      if g.plan and g.section == 2 then cols = FIXED_PARTS end
      if g.plan and g.section == 3 then cols = FIXED_SELL end
      if g.items.columns ~= cols then g.items:SetColumns(cols) end
      g.items:Layout(w, h - 36)
      g.items:SetRows(sections[g.section])
      if open then detail = wholeDetail(cur, pr, shop, total, short) end
    else
      g.list:Layout(w, h)
      g.list:SetRows(steps)
      if s and (g.activeStep ~= s.i or g.activeProf ~= cur.prof or g.lastHeight ~= h or g.wasWhole) then
        local offset = g.list:GetOffset()
        if s.i <= offset or s.i > offset + g.list:Visible() then g.list:SetOffset(max(0, s.i - 2)) end
      end
      if s and open then
        n, safe = NS.stepCounts(s)
        extra = safe - n
        detail = stepDetail(cur, s, extras, NS.routeSafe() and safe or n)
      end
    end
    g.activeStep, g.activeProf, g.lastHeight, g.wasWhole = s and s.i, cur and cur.prof, h, whole
    if detail then fillDetail(g, pg, s, whole, detail, n, extra) else g.detail:Hide() end
  end
  return g
end

function NS.guideLayout(pg, w, h)
  if not pg.guide then pg.guide = buildGuide(pg) end
  pg.guide:Show()
  return layoutBar(pg.guide, w, h)
end

-- Compare the real route previews in the same dialog that owns the settings draft. The
-- planner defers expensive work until the dialog is visible, just as it does at small sizes.
local function comparison(p)
  local panel = UI.panel(p, "header", true)
  panel.title, panel.prof = text(panel, "title"), text(panel, "GameFontHighlight")
  panel.title:SetText("Route settings")
  panel.rows, panel.labels = {}, {}
  box(panel.title, panel, 14, 7, 160, 25)
  box(panel.prof, panel, 193, 8, 349, 22)
  local columns = { { "Priority", 21, 183 }, { "Points", 210, 82 }, { "Casting", 294, 97 }, { "After sales", 399, 137 } }
  for i, def in ipairs(columns) do
    local label = text(panel, "GameFontHighlightSmall", i == 1 and "LEFT" or "RIGHT")
    label:SetText(MUTED .. def[1] .. "|r")
    box(label, panel, def[2], 38, def[3], 17)
  end
  local function createRow(i, key, label, sub)
    local b = UI.button(panel, "", 535, function()
      p.customSelection = key == "custom"
      if key == "custom" then
        NS.routeDraftSet("tv", NS.routeDraft().tv)
        p.sTime.box:SetFocus()
      else
        NS.routeDraftSet("preset", key)
      end
    end, nil, true)
    b.key = key
    b.marker = UI.rule(b, 0.97, 0.74, 0.25, 1)
    b.marker:SetPoint("TOPLEFT", 1, -1)
    b.marker:SetPoint("BOTTOMLEFT", 1, 1)
    b.marker:SetWidth(3)
    b.nameLine = text(b, "GameFontHighlight")
    b.subLine = text(b, "GameFontHighlightSmall")
    b.nameLine:SetText(label)
    b.subLine:SetText(MUTED .. sub .. "|r")
    b.values = {}
    for j = 2, 4 do b.values[j] = text(b, "GameFontHighlight", "RIGHT") end
    panel.rows[i] = b
  end
  createRow(1, "cheapest", "Cheapest", "Ignore casting time")
  createRow(2, "balanced", "Balanced", "Time at " .. NS.ROUTE_BALANCED .. "g/h")
  createRow(3, "fastest", "Fastest", "Minimize casting time")
  createRow(4, "custom", "Custom", "Set your own rate")
  panel.time, panel.limit = text(p, "GameFontNormal"), text(p, "GameFontNormal")
  panel.time:SetText("Custom gold per hour")
  panel.limit:SetText("Max per point (silver)")
  panel.help = text(p, "GameFontHighlightSmall")
  panel.help:SetTextColor(0.88, 0.74, 0.56)
  panel.time:Hide()
  panel.limit:Hide()
  panel.help:Hide()
  panel:SetScript("OnHide", function() panel.time:Hide() panel.limit:Hide() panel.help:Hide() end)
  return panel
end

function NS.guideRoutePanel(p, draft, by)
  local pg = NS.pageOf("route")
  local large = pg and pg.useGuide
  local panel = rawget(p, "compare")
  if not large and not panel then return false end
  if not panel then panel = comparison(p) p.compare = panel end
  show(panel, large)
  show(panel.time, large)
  show(panel.limit, large)
  show(panel.help, large)
  for _, w in ipairs({ p.title, p.lTime, p.uTime, p.lMax, p.uMax, p.warn, p.preview, p.note }) do show(w, not large) end
  for _, b in ipairs(p.presets) do show(b, not large) end
  if not large then
    p.eMax:SetSize(50, 22)
    p.bApply:SetLabel("Apply")
    p.bApply:Fit()
    p.bClose:Fit()
    return false
  end
  local cur = NS.current()
  local range = cur and cur.to - cur.from or 0
  local _, values = NS.routePreview(draft)
  local estimates = values and { values.cheap, values.balanced, values.fast, values.custom } or {}
  local active = p.customSelection and "custom" or NS.routePresetOf(draft) or "custom"
  local rowH = pg.h < 510 and 38 or 46
  local y = 58 + 4 * rowH + 18
  local w, h = 580, y + 164
  p.w, p.h, p.inner = w, h, w - 32
  p:SetSize(w, h)
  p:ClearAllPoints()
  p:SetPoint("CENTER", p.host, "CENTER", 0, 0)
  box(panel, p, 5, 5, w - 10, y - 9)
  panel.prof:SetText(cur and (cur.prof .. " · Skill " .. cur.from .. " > " .. cur.to) or "")
  panel.prof:SetJustifyH("RIGHT")
  for i, b in ipairs(panel.rows) do
    local estimate, selected = estimates[i], b.key == active
    b.estimate, b.pressed = estimate or false, selected
    box(b, panel, 10, 56 + (i - 1) * rowH, w - 30, rowH - 1)
    box(b.nameLine, b, 11, floor(rowH / 2) - 18, 177, 18)
    box(b.subLine, b, 11, floor(rowH / 2), 180, 16)
    box(b.values[2], b, 200, 0, 82, rowH)
    box(b.values[3], b, 284, 0, 97, rowH)
    box(b.values[4], b, 389, 0, 137, rowH)
    if i == 4 then b.subLine:SetText(MUTED .. "Time at " .. draft.tv .. "g/h|r") end
    show(b.marker, selected)
    if type(b.face) == "table" then
      if selected then b.face:SetColorTexture(0.295, 0.220, 0.128, 1)
      else b.face:SetColorTexture(0.105, 0.08, 0.062, 1) end
    end
    b.values[2]:SetText(estimate and ((estimate.gaps > 0 and RED or "") .. (range - estimate.gaps) .. " / " .. range .. "|r") or "-")
    b.values[3]:SetText(estimate and duration(estimate.time) or "-")
    b.values[4]:SetText(estimate and UI.show(cost(estimate.cost)) or (by.preview.pending and "Calculating..." or "-"))
  end
  box(panel.time, p, 20, y + 8, 251, 20)
  box(panel.limit, p, 300, y + 8, 242, 20)
  box(p.sTime, p, 20, y + 32)
  box(p.eMax, p, 302, y + 31, 103, 25)
  box(p.cSafe, p, 17, y + 68)
  box(panel.help, p, 20, y + 94, 541, 20)
  panel.help:SetText(by.note and by.note.left or "Leave the limit blank for no cap. Extra purchases leave the expected costs above unchanged.")
  box(p.bClose, p, w - 246, y + 122, 90, 29)
  box(p.bApply, p, w - 148, y + 122, 130, 29)
  p.bApply:SetLabel("Update route")
  return true
end
