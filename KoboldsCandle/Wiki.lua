-- Kobold's Candle: the Compendium's logic (ticket M1-035, notes/wiki.md). LOGIC ONLY: no game call, no frame. The
-- window (Compendium.lua) and the page drawing (WikiPage.lua) draw what this file answers.
--
-- A page is a kind and an id ("creature", 1853). Later tickets plug a page kind in with Wiki.register; until a kind
-- is registered, opening it shows the placeholder page ("This page is not built yet.").
--
--   Wiki.register(kind, def)        def = { section = "creatures" (the side tree's section it belongs to),
--                                    title = string | fn(id, variant) -> string,
--                                    crumbs = fn(id, variant) -> { { text, kind, id }, ... } (the path between the
--                                             section and the page; the section and the page's own title are added),
--                                    build = fn(id, variant, ctx) -> page model (below); ctx = { tab, picks } (the
--                                             page's chosen tab and picker choices, from its history entry),
--                                    children = { { title, kind, id, variant }, ... } (lines under its section) }
--                                   -> true, or false and why. The same kind again replaces it.
--   Wiki.registered(kind) -> def | nil
--   Wiki.open(kind [, id [, variant [, tab]]])  a new page: drops what was forward of the current one; the same page as
--                                   the current one is not pushed twice (a tab given then only picks that tab).
--                                   -> true, or false for a kind that is not a string. kind, id and variant are the
--                                   page; links, the breadcrumb and the tree carry all three (review of M1-035)
--   Wiki.setTab(key)                the current page's tab (kept in its history entry: back / forward return to it,
--                                   Wiki.refresh keeps it) -> true when a page is shown
--   Wiki.pick(name, key)            a picker's choice on the current page (a floor), kept in its history entry like the
--                                   tab; the page is built again and repainted in place (as Wiki.refresh)
--   Wiki.picks() -> { [name] = key } of the current page
--   Wiki.back() / Wiki.forward() -> true when it moved;  Wiki.canBack() / Wiki.canForward()
--   Wiki.current() -> { kind, id, variant, tab } | nil  Wiki.history() -> a copy of the stack and the place in it
--   Wiki.model() -> the current page's model, normalised (built once per visit of a page; Wiki.rebuild() asks again)
--   Wiki.breadcrumb() -> { { text, kind, id, current } }: the section, the def's crumbs, the page's title (current)
--   Wiki.tree() -> { shut, rows = { { depth, key, title, kind, id, action, open, hasKids, cur } } }
--                                   (a section is open when the player opened it, else while the page shown is in it;
--                                   the page shown gets a line of its own under its section, as in the prototype)
--   Wiki.toggleSection(key)  Wiki.setTreeShut(bool)  Wiki.toggleTree()
--   Wiki.refresh()                  the current page's data filled in: its model is built again and repainted in place
--   Wiki.listen(fn)                 fn(why): "page" | "tree" | "refresh" | "tab", after every change (a failing
--                                   listener is caught)
--   Wiki.reset()                    forgets the stack and the tree's state (tests); the registry stays
--
-- The page model is plain data (notes/wiki.md has it whole):
--   { title, tag, sub, lead, quality (an item's: the title's colour), titleColour = { r, g, b }, icon (the title's),
--     facts = { line, ... }  (line = { { label, value [, link = { kind, id, variant, quality }] [, icon] }, ... }),
--     sections = { { title, kind = "list" | "text" | "facts" | "empty" | "map", picker = {...}, ... } },
--     tabs = { { key, label, count, sections = { ... } | fn() }, ... }, tabsAt = "body" | "head",
--     infobox = { picture = { zone, x, y, label }, portrait = icon, groups = { { title, rows = { { label, value, link,
--                 icon } } } } },
--     notes = { "a footnote", ... } }
-- An icon is a texture path or file id, or { item = id } / { spell = id } / { key = "class:8" } (Skin's helpers),
-- resolved by WikiPage when drawn; one that cannot be found leaves a blank square. A picker (a section's floors):
--   picker = { name = "floor", label = "Floor", options = { { key, label }, ... } | { "1", "2" }, selected = key,
--              onPick = fn(key) (optional: without it the choice is kept by Wiki.pick and handed to build as ctx.picks) }
-- A value that is nil or "" draws as "no data yet" (WikiPage's one style). Wiki.normalise makes any model safe to draw.
--
-- Added by the creature and item pages (M1-039, notes/wiki-pages.md):
--   Wiki.wait(work)                 a build hands over work that fills its page in slices: work = { step() -> busy,
--                                   done() -> bool, cancel() }; it belongs to the entry being built. WikiPage.pump
--                                   steps the CURRENT entry's work (Wiki.stepWork) and calls Wiki.refresh as it fills
--   Wiki.work() -> work | nil       the current entry's unfinished work;  Wiki.stepWork() one step of it
--   Leaving a page (open, back, forward, reset, an entry dropped) cancels its work: nothing late reaches another page
--   Wiki.hidden(kind, id)           NS.WikiData.hidden or KoboldDB.hidden says it is not in Forever: the page is its title
--                                   and Wiki.HIDDEN ("Not known to be in WoW Forever.") alone
--   Wiki.num, money, pct, levels, rarity, noData, spellName   the page words every page kind shares
--   sections may carry `loading` (still gathering: a quiet line); the info box `model` and `tooltip` (WikiPage)
-- Added by the review of M1-039 (the prototype's layout):
--   a list section's `groups = { { title, sub, rows, limit } }` (each group has headings and a
--   small sub-head over each group; normalise sets `rows` to all of them) and `more = { text, name, key }` (a link
--   under the block: Wiki.pick(name, key), e.g. include unlisted factions)
--   Wiki.mergeLines(rows, key)      one line per thing, the prototype's best (Wiki.rankLess); Wiki.faint(text)
--   Wiki.sliceSort(list, less)      a merge sort in slices -> step() (true while more is to do)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Wiki = NS.Wiki or {}
NS.Wiki = Wiki

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function str(x) return type(x) == "string" and x ~= "" end

Wiki.HISTORY_MAX = 50          -- pages kept for back; the oldest goes first
Wiki.PLACEHOLDER = "This page is not built yet."
Wiki.BROKEN = "This page could not be drawn."
Wiki.TITLE = "Kobold's Compendium"

-- The side tree's sections, in the prototype's order (docs/work/kobolds-compendium/prototype/compendium.html,
-- frozen by the owner 2026-12-12). A section opens the page kind of its own key (its splash) with no id; "map" is
-- an action, not a page (the window's Map seam).
Wiki.SECTIONS = {
  { key = "map", title = "Map", action = "map" },
  { key = "quests", title = "Quests" },
  { key = "creatures", title = "NPCs and monsters" },
  { key = "items", title = "Items and gear" },
  { key = "places", title = "Places" },
  { key = "profs", title = "Professions" },
  { key = "classes", title = "Classes and races" },
  { key = "rep", title = "Reputation" },
  { key = "dungeons", title = "Dungeons and raids" },
  { key = "pvp", title = "PvP" },
}
local sectionBy = {}
for _, s in ipairs(Wiki.SECTIONS) do sectionBy[s.key] = s end
function Wiki.section(key) return sectionBy[key] end

---------------------------------------------------------------------------------------------------------------
-- The registry
---------------------------------------------------------------------------------------------------------------

local registry = {}

function Wiki.register(kind, def)
  if not str(kind) then return false, "a page kind is a string" end
  if not isTable(def) then return false, "a page kind needs a table" end
  if not isFn(def.build) then return false, "a page kind needs build(id)" end
  local d = { kind = kind, build = def.build, title = def.title, crumbs = isFn(def.crumbs) and def.crumbs or nil,
    section = str(def.section) and def.section or (sectionBy[kind] and kind or nil), children = {} }
  for _, c in ipairs(isTable(def.children) and def.children or {}) do
    if isTable(c) and str(c.title or c[1]) then
      local variant = c.variant
      if variant == nil then variant = c[4] end
      d.children[#d.children + 1] = { title = c.title or c[1], kind = c.kind or c[2] or kind, id = c.id or c[3],
        variant = variant, allIds = c.allIds == true }
    end
  end
  -- def.redirect = fn(id, variant) -> kind, id, variant | nil (M1-043, additive): a page that is another kind's page
  -- (a dungeon floor's map number is its dungeon's page); Wiki.open follows it one step
  d.redirect = isFn(def.redirect) and def.redirect or nil
  registry[kind] = d
  Wiki.rebuild()
  return true
end

function Wiki.registered(kind) return registry[kind] end
function Wiki.unregister(kind) registry[kind] = nil Wiki.rebuild() end

---------------------------------------------------------------------------------------------------------------
-- Listeners
---------------------------------------------------------------------------------------------------------------

local listeners = {}
function Wiki.listen(fn) if isFn(fn) then listeners[#listeners + 1] = fn end end
local function tell(why)
  for _, fn in ipairs(listeners) do
    local ok, err = pcall(fn, why)
    if not ok and isFn(NS.caught) then pcall(NS.caught, "the Compendium (" .. tostring(why) .. ")", err) end
  end
end

---------------------------------------------------------------------------------------------------------------
-- The page stack
---------------------------------------------------------------------------------------------------------------

local hist, pos = {}, 0
local tree = { shut = false, open = {} }
local saving = {}

-- The host and the page painter get one chance to save before *any* move,
-- including links that never call Hub.go. Never put a widget or job in visit.
function Wiki.beforeLeave(fn) if isFn(fn) then saving[#saving + 1] = fn end end
function Wiki.visit() return hist[pos] and hist[pos].visit end

local function save()
  local e = hist[pos]
  if not e then return end
  e.tree = tree
  for _, fn in ipairs(saving) do
    local ok, err = pcall(fn, e.visit, e.kind, e.id)
    if not ok and isFn(NS.caught) then pcall(NS.caught, "saving the book", err) end
  end
end

local function cancel(e, sameVisit)
  local w = e.work
  if sameVisit and w and w.sharedAcrossTabs then return end
  e.work = nil
  if w and isFn(w.cancel) then pcall(w.cancel) end
end
local built = { entry = false, model = false }     -- the current page's model, built once per visit
local building = nil                               -- the entry whose build runs now (Wiki.wait ties work to it)

---------------------------------------------------------------------------------------------------------------
-- Work a page waits on (M1-039): data that fills in later (WikiData's slices, a long list read in slices)
---------------------------------------------------------------------------------------------------------------
-- A page's build calls Wiki.wait(work) for what is still being gathered:
--   work = { step = fn() -> busy (one bounded slice; true while more is to do), cancel = fn() (optional: the page
--            was left), done = fn() -> true when finished (optional; without it the last step's answer counts) }
-- The window's pump (WikiPage) steps the CURRENT page's work a little each frame and calls Wiki.refresh as it fills.
-- Leaving the page (open, back, forward, reset) cancels the work of the page left: nothing late reaches another page,
-- and coming back builds the page again (new work). Work of a page built while none is being built is ignored.
function Wiki.wait(work)
  if not (isTable(work) and isFn(work.step)) or not building then return false end
  building.work = work
  return true
end
-- the current page's work while it is not done, else nil
function Wiki.work()
  local e = hist[pos]
  local w = e and e.work
  if not w then return nil end
  if isFn(w.done) then
    local ok, d = pcall(w.done)
    if ok and d then return nil end
  elseif w.finished then
    return nil
  end
  return w
end
-- one slice of the current page's work -> busy (true while more is to do)
function Wiki.stepWork()
  local w = Wiki.work()
  if not w then return false end
  local ok, busy = pcall(w.step)
  if not ok then
    if isFn(NS.caught) then pcall(NS.caught, "the Compendium page's data", busy) end
    w.finished = true
    return false
  end
  if not busy then w.finished = true end
  return busy and true or false
end
-- every page but the current one: its work is cancelled and dropped
local function leaveOthers()
  local cur = hist[pos]
  for _, e in ipairs(hist) do
    if e ~= cur and e.work then
      local w = e.work
      e.work = nil
      if isFn(w.cancel) then
        local ok, err = pcall(w.cancel)
        if not ok and isFn(NS.caught) then pcall(NS.caught, "the Compendium (leaving a page)", err) end
      end
    end
  end
end
Wiki.leaveOthers = leaveOthers

local function same(a, b)
  return isTable(a) and isTable(b) and a.kind == b.kind and a.id == b.id and a.variant == b.variant
end

function Wiki.current()
  local e = hist[pos]
  if not e then return nil end
  return { kind = e.kind, id = e.id, variant = e.variant, tab = e.tab, search = e.search }
end

function Wiki.history()
  local out = {}
  for i, e in ipairs(hist) do out[i] = { kind = e.kind, id = e.id, variant = e.variant, tab = e.tab } end
  return out, pos
end

-- (M1-204 review) The source of the drop row whose item link is being followed ({ holder, id, how }; nil clears
-- it): the item visit opened next keeps it as bookmark.source, and the item page opens its sources on that creature
-- or chest. The caller clears it again after the move, so it never reaches a later, unrelated visit.
local pendingFrom
function Wiki.from(source)
  pendingFrom = isTable(source) and { holder = source.holder, id = source.id, how = source.how } or nil
end

function Wiki.open(kind, id, variant, tab, search)
  if not str(kind) then return false end
  local rd = registry[kind] and registry[kind].redirect      -- M1-043 (additive): one step to another kind's page
  if rd then
    local ok, k2, i2, v2 = pcall(rd, id, variant)
    if ok and str(k2) and k2 ~= kind then kind, id, variant = k2, i2, v2 end
  end
  local e = { kind = kind, id = id, variant = variant, tab = tab, picks = {}, search = search, visit = {} }
  if pendingFrom and kind == "item" then e.bookmark = { source = pendingFrom } end
  pendingFrom = nil
  -- Selecting a rank updates this page. Back should leave the ability, not
  -- walk every rank the player tried.
  local prior = hist[pos]
  if kind == "creature" and prior and (prior.kind == "place" or prior.kind == "hub") then
    e.bookmark = { fromZone = prior.id }
  elseif kind == "creature" and prior and prior.kind == "creature" and prior.bookmark
      and str(variant) and variant:match("^m%d+$") then
    e.bookmark = { localQuery = prior.bookmark.localQuery }
  end
  -- Opening a zone from progress drills into that exact set of quests.
  if kind == "quests" and variant and prior and prior.kind == "questProgress" and prior.variant ~= "chains" then
    local filters = { zone = variant }
    for k, v in pairs(prior.picks.index or {}) do
      if k ~= "zone" and k ~= "topZones" then filters[k] = v end
    end
    e.picks.index = filters
  end
  -- Crossing from a guide to a boss or another fight keeps the right list in
  -- place. Each visit owns its copy, so editing a search cannot rewrite Back.
  if kind == "dungeon" and prior and prior.kind == kind and prior.bookmark
      and (prior.id == id or prior.bookmark.scope == "all" or prior.bookmark.scope == id)
      and str(variant) and variant:match("^boss:") then
    e.bookmark = {}
    for _, k in ipairs({ "scope", "floor", "query", "offset" }) do e.bookmark[k] = prior.bookmark[k] end
  end
  if kind == "spell" and prior and prior.kind == kind and prior.id == id then
    if prior.variant ~= variant then
      cancel(prior)
      prior.variant, built.entry = variant, false
    end
    if search then prior.search = search end
  end
  if same(hist[pos], e) then
    if tab ~= nil and hist[pos].tab ~= tab then
      cancel(hist[pos], true)
      hist[pos].tab = tab
      built.entry = false
    end
    tell("page")
    return true
  end
  save()
  local open = {}
  for k, v in pairs(tree.open) do open[k] = v end
  tree = { shut = tree.shut, open = open }
  for i = #hist, pos + 1, -1 do
    local x = hist[i]
    hist[i] = nil                                    -- what was forward of here goes (its work with it)
    if x.work and isFn(x.work.cancel) then pcall(x.work.cancel) end
  end
  hist[#hist + 1] = e
  while #hist > Wiki.HISTORY_MAX do
    local x = table.remove(hist, 1)
    if x.work and isFn(x.work.cancel) then pcall(x.work.cancel) end
  end
  pos = #hist
  built.entry = false
  leaveOthers()
  tell("page")
  return true
end

-- A link in Quest Chain or Tree returns to this place in this history entry.
function Wiki.rememberQuestScroll(offset)
  if built.entry == hist[pos] and built.model and built.model.tables then built.model.tables.scroll = offset end
end

-- Retain native visits so they are available again when the player re-enables the Hub.
local function destination(step)
  local i = pos + step
  local R = NS.Redesign
  while hist[i] do
    if not R or not R.supported or R.supported(hist[i].kind) then return i end
    i = i + step
  end
end
function Wiki.canBack() return destination(-1) ~= nil end
function Wiki.canForward() return destination(1) ~= nil end

function Wiki.back()
  local target = destination(-1)
  if not target then return false end
  save()
  pos = target
  tree = hist[pos].tree or tree
  built.entry = false
  leaveOthers()
  tell("page")
  return true
end

function Wiki.forward()
  local target = destination(1)
  if not target then return false end
  save()
  pos = target
  tree = hist[pos].tree or tree
  built.entry = false
  leaveOthers()
  tell("page")
  return true
end

function Wiki.rebuild() built.entry = false end

-- A view holding a large, disposable result set can drop it when its
-- window closes. Leave the visit itself (including bookmarks) intact.
function Wiki.suspend(model)
  if model ~= built.model or built.entry ~= hist[pos] then return end
  cancel(built.entry)
  built.entry, built.model = false, false
end

-- The current page's tab: kept in its history entry (back / forward / refresh keep it). The page is built again.
function Wiki.setTab(key)
  local e = hist[pos]
  if not e then return false end
  if e.tab == key then return true end
  cancel(e, true)
  e.tab = key
  built.entry = false
  tell("tab")
  return true
end

-- A picker's choice on the current page (a floor): kept in its history entry; the page is built again and repainted
-- in place (its scroll and lists kept, as Wiki.refresh).
function Wiki.pick(name, key, tab)
  local e = hist[pos]
  if not e or name == nil then return false end
  cancel(e, true)
  e.picks = e.picks or {}
  e.picks[name] = key
  -- A summary link can filter another tab of this visit in one paint.
  if tab ~= nil then
    e.tab = tab
    if e.tables then e.tables[tab] = nil end
  end
  built.entry = false
  -- Trade tabs change the breadcrumb as well as the page body.
  tell(name == "tradeTab" and "page" or tab ~= nil and "tab" or "refresh")
  return true
end
-- (M1-192 beside M1-191) Several choices of the current page made by one press, in one build: { name = key };
-- false clears one, as Wiki.pick(name, false) does.
function Wiki.pickSet(set)
  local e = hist[pos]
  if not e or type(set) ~= "table" or next(set) == nil then return false end
  cancel(e, true)
  e.picks = e.picks or {}
  for name, key in pairs(set) do e.picks[name] = key end
  built.entry = false
  tell("refresh")
  return true
end
function Wiki.picks()
  local e = hist[pos]
  local out = {}
  if e and e.picks then for k, v in pairs(e.picks) do out[k] = v end end
  return out
end

-- The current page's data filled in later (WikiData's slices: ready / wait / progress): build its model again and
-- repaint it in place. The window keeps the page's scroll and each list's sort and filter (by the list's place on
-- the page), never touches the search box, and is not opened by it. -> true when a page is shown in the stack.
-- (review of M1-035: the block-refresh entry point for the async pages)
function Wiki.refresh()
  if not hist[pos] then return false end
  built.entry = false
  tell("refresh")
  return true
end

---------------------------------------------------------------------------------------------------------------
-- The model
---------------------------------------------------------------------------------------------------------------

local function textOf(v)
  if v == nil then return nil end
  if type(v) == "number" then return tostring(v) end
  if type(v) == "string" then return v end
  return nil
end

local function linkOf(l)
  if not isTable(l) then return nil end
  local kind = l.kind or l[1]
  if not str(kind) then return nil end
  local variant = l.variant
  if variant == nil then variant = l[3] end
  -- tab (M1-049 follow-up, additive): a link to a page's own tab; a click opens Wiki.open(kind, id, variant, tab)
  -- (on the page shown it only picks the tab: notes/wiki-class.md)
  return { kind = kind, id = l.id ~= nil and l.id or l[2], variant = variant, quality = tonumber(l.quality), tab = l.tab,
    questReward = l.questReward }
end
Wiki.linkOf = linkOf

-- an icon spec is kept as given (WikiPage resolves it when drawn): a path, a file id, or a table
local function iconOf(i)
  if type(i) == "string" and i ~= "" then return i end
  if type(i) == "number" or isTable(i) then return i end
  return nil
end

-- one fact { label, value [, link] } from either form ({ "Level", "57" } or { label = ..., value = ... })
local function factOf(f)
  if not isTable(f) then return nil end
  local label = f.label or f[1]
  if not str(label) then return nil end
  return { label = label, value = textOf(f.value ~= nil and f.value or f[2]), link = linkOf(f.link or f[3]),
    choice = isTable(f.choice) and f.choice or nil,
    copper = tonumber(f.copper), auction = tonumber(f.auction),
    icon = iconOf(f.icon), factionName = f.factionName, change = f.change, tip = isTable(f.tip) and f.tip or nil }
end

-- facts: a list of lines, each a list of facts; a flat list of facts is one line
local function factLines(t)
  local out = {}
  if not isTable(t) then return out end
  local first = t[1]
  local flat = isTable(first) and (str(first.label) or type(first[1]) == "string")
  local lines = flat and { t } or t
  for _, line in ipairs(lines) do
    local l = {}
    for _, f in ipairs(isTable(line) and line or {}) do
      local x = factOf(f)
      if x then l[#l + 1] = x end
    end
    if #l > 0 then out[#out + 1] = l end
  end
  return out
end
Wiki.factLines = factLines

-- "loading": a block whose data is still being gathered (one quiet line, never "no data yet"; M1-039)
local SECTION_KINDS = { list = true, text = true, facts = true, empty = true, map = true, loading = true,
  characters = true,                             -- two pickers with compatible choices and previews
  grid = true,                                   -- grid: icons placed on a grid (a talent tree; M1-049)
  doors = true }                                 -- doors: the home page's picture doors (M1-050, WikiHome.lua)

local function rgb(c)
  if not isTable(c) then return nil end
  local r, g, b = tonumber(c[1] or c.r), tonumber(c[2] or c.g), tonumber(c[3] or c.b)
  if r and g and b then return { r, g, b } end
  return nil
end

-- a picker: { name, label, options = { { key, label } }, selected, onPick } or nil (no option)
local function pickerOf(p, picks)
  if not isTable(p) then return nil end
  local opts = {}
  for _, o in ipairs(isTable(p.options) and p.options or {}) do
    if isTable(o) then
      local key = o.key
      if key == nil then key = o[1] end
      local label = textOf(o.label or o[2]) or textOf(key)
      if key ~= nil and label then opts[#opts + 1] = { key = key, label = label } end
    else
      local label = textOf(o)
      if label then opts[#opts + 1] = { key = o, label = label } end
    end
  end
  if #opts == 0 then return nil end
  local name = p.name ~= nil and p.name or "pick"
  local sel = p.selected
  if sel == nil and isTable(picks) then sel = picks[name] end
  local found = false
  for _, o in ipairs(opts) do if o.key == sel then found = true end end
  -- p.noDefault (M1-046): a picker split over two rows marks nothing in the row that does not hold the choice
  if not found then sel = (not p.noDefault) and opts[1].key or nil end
  return { name = name, label = textOf(p.label), options = opts, selected = sel, onPick = isFn(p.onPick) and p.onPick or nil }
end

local function sectionList(list, picks)
  local out = {}
  for _, s in ipairs(isTable(list) and list or {}) do
    if isTable(s) then
      local kind = SECTION_KINDS[s.kind] and s.kind or "text"
      local x = { title = textOf(s.title), kind = kind, note = textOf(s.note), loading = s.loading == true or nil }
      -- headLink (M1-045): a link at the right end of the block's head ("all recipes ›"): { text, kind, id, variant }
      if isTable(s.headLink) and textOf(s.headLink.text) and s.headLink.kind ~= nil then
        x.headLink = { text = textOf(s.headLink.text), kind = s.headLink.kind, id = s.headLink.id, variant = s.headLink.variant }
      end
      -- titleLink (M1-048 follow-up, additive): the heading's own title is the link ({ kind, id, variant }), as the
      -- prototype's battleground cards
      if x.title then x.titleLink = linkOf(s.titleLink) end
      if kind == "list" then
        x.key = textOf(s.key)
        if isTable(s.toolbar) and isTable(s.toolbar.controls) and isFn(s.toolbar.change) then
          x.toolbar = s.toolbar
        end
        x.rowKey = isFn(s.rowKey) and s.rowKey or nil
        x.filterHint = textOf(s.filterHint)
        x.clearPickOnFilter = textOf(s.clearPickOnFilter)
        x.acquisition = isTable(s.acquisition) and s.acquisition or nil
        x.gather = isTable(s.gather) and s.gather or nil       -- (M1-192) an item's nodes by zone (WikiPage gatherList)
        x.columns = isTable(s.columns) and s.columns or {}
        local fold = s.questFold
        if isTable(fold) and tonumber(fold.id) and (fold.key == "chain" or fold.key == "graph") then
          x.questFold = { id = tonumber(fold.id), key = fold.key, summary = textOf(fold.summary) }
        end
        x.rows = isTable(s.rows) and s.rows or {}
        x.limit = tonumber(s.limit)
        x.maxVisible = tonumber(s.maxVisible)
        x.initialId = s.initialId
        x.empty = textOf(s.empty)
        x.expandText = isFn(s.expandText) and s.expandText or nil
        x.link = isFn(s.link) and s.link or nil       -- fn(row, key) -> { kind, id }: a link cell's page
        x.tip = isFn(s.tip) and s.tip or nil          -- fn(row) -> { lines }: more lines in a row's tooltip
        x.itemOf = isFn(s.itemOf) and s.itemOf or nil -- fn(row) -> item id: the row's tooltip is the game's own
        x.spellOf = isFn(s.spellOf) and s.spellOf or nil -- fn(row) -> spell id: the game's own spell tooltip (M1-049)
        -- groups (the prototype's grouped table, gdt: one column head, then a small sub-head over each group's rows;
        -- M1-039 review): { { title, sub, rows, limit } }; x.rows is every group's rows, in order
        if isTable(s.groups) then
          local gs, all = {}, {}
          for _, g in ipairs(s.groups) do
            if isTable(g) and isTable(g.rows) and #g.rows > 0 then
              gs[#gs + 1] = { key = textOf(g.key), title = textOf(g.title), sub = textOf(g.sub), rows = g.rows, limit = tonumber(g.limit) }
              for _, r in ipairs(g.rows) do all[#all + 1] = r end
            end
          end
          if #gs > 0 then x.groups, x.rows = gs, all end
        end
      elseif kind == "text" then
        x.text = textOf(s.text)
      elseif kind == "facts" then
        x.facts = factLines(s.facts)
      elseif kind == "map" then
        local p = isTable(s.map) and s.map or {}
        x.map = { zone = textOf(p.zone), x = tonumber(p.x), y = tonumber(p.y), label = textOf(p.label), map = p.map,
          floor = p.floor, embed = isTable(p.embed) and p.embed or nil, preview = p.preview,
          -- M1-046: a dungeon floor's art map (NS.Dungeon.artMap) and its numbered marks { { x, y, text, unsure } }
          art = isTable(p.art) and p.art or nil, marks = isTable(p.marks) and p.marks or nil,
          layer = p.layer }    -- M1-045: the WikiMap layer Show on map switches on (a gathering profession's nodes)
        x.height = tonumber(s.height)
      elseif kind == "characters" then
        if isTable(s.race) and isTable(s.class) and isTable(s.race.list) and isTable(s.class.list) then
          x.summary, x.race, x.class = textOf(s.summary), s.race, s.class
        else x.kind = "empty" end
      elseif kind == "grid" then
        -- a grid of icons (a talent tree, M1-049): cells = { { x, y (0-based), icon, badge, spell, link, cur } },
        -- cols / rows the grid's size; a cell's spell shows the game's own spell tooltip, its link opens a page
        -- (or { pick = name, key } chooses through Wiki.pick)
        local cells = {}
        for _, c in ipairs(isTable(s.cells) and s.cells or {}) do
          if isTable(c) and tonumber(c.x) and tonumber(c.y) then
            cells[#cells + 1] = { x = tonumber(c.x), y = tonumber(c.y), icon = iconOf(c.icon), badge = textOf(c.badge),
              spell = tonumber(c.spell), link = isTable(c.link) and c.link or nil, cur = c.cur == true or nil,
              tip = textOf(c.tip) }
          end
        end
        x.cells, x.cols, x.rows = cells, tonumber(s.cols) or 4, tonumber(s.rows)
      elseif kind == "doors" then
        -- the home page's doors (M1-050): { title, line, kind (the section's landing), icon, picture, focus, icons
        -- (rows of icon names), iconSize, count (a line), counting, nodata }
        local doors = {}
        for _, d in ipairs(isTable(s.doors) and s.doors or {}) do
          if isTable(d) and textOf(d.title) and d.kind ~= nil then
            doors[#doors + 1] = { title = textOf(d.title), line = textOf(d.line), kind = d.kind, icon = iconOf(d.icon),
              picture = type(d.picture) == "string" and d.picture or nil, focus = tonumber(d.focus),
              icons = isTable(d.icons) and d.icons or nil, iconSize = tonumber(d.iconSize), count = textOf(d.count),
              counting = d.counting == true or nil, nodata = d.nodata == true or nil }
          end
        end
        x.doors = doors
      else
        x.what = textOf(s.what)
      end
      x.picker = pickerOf(s.picker, picks)
      -- more: a link under the block that is a choice of the page: Wiki.pick(name, key)
      if isTable(s.more) and textOf(s.more.text) and s.more.name ~= nil then
        -- tab: the tab the pick opens (Wiki.pick's third value); active: the link drawn as the current choice
        -- (M1-224: both read by WikiPage's moreLink, dropped here before)
        x.more = { text = textOf(s.more.text), name = s.more.name, key = s.more.key, tab = s.more.tab,
          active = s.more.active == true or nil }
      end
      out[#out + 1] = x
    end
  end
  return out
end

-- Any model -> one that is safe to draw: every field of the right type, unknown section kinds as "text".
-- ctx = { tab, picks } (the history entry's): the tab shown and the pickers' choices.
function Wiki.normalise(m, fallbackTitle, ctx)
  m = isTable(m) and m or {}
  ctx = isTable(ctx) and ctx or {}
  local out = {
    title = textOf(m.title) or fallbackTitle or "Untitled", titleItem = tonumber(m.titleItem),
    tag = textOf(m.tag), sub = textOf(m.sub), lead = textOf(m.lead),
    quality = tonumber(m.quality), titleColour = rgb(m.titleColour), icon = iconOf(m.icon),
    -- M1-224: a quest's difficulty colour key ("green", "grey"...) for the sub line's "Level N" (WikiPage head)
    levelColour = type(m.levelColour) == "string" and m.levelColour or nil,
    facts = factLines(m.facts), sections = {}, notes = {}, infobox = nil,
    placeholder = m.placeholder == true, broken = m.broken,
    gear = isTable(m.gear) and m.gear or nil,
    offers = isTable(m.offers) and m.offers or nil,
    fieldGuide = textOf(m.fieldGuide),
    questIndex = isTable(m.questIndex) and m.questIndex or nil,
    ribbon = pickerOf(m.ribbon, ctx.picks),
    tradeTabs = pickerOf(m.tradeTabs, ctx.picks),
    questTrees = isTable(m.questTrees) and m.questTrees or nil,
    encounter = isTable(m.encounter) and m.encounter or nil,
    bare = m.bare == true or nil,                -- M1-050: no page header (the home page: doors only)
  }
  out.sections = sectionList(m.sections, ctx.picks)
  -- tabs: the page's own sections stay above the tab bar; the chosen tab's follow it
  if isTable(m.tabs) then
    local tabs, chosen = {}, nil
    for _, t in ipairs(m.tabs) do
      if isTable(t) then
        local key = t.key
        if key == nil then key = t[1] end
        local label = textOf(t.label or t[2]) or textOf(key)
        if key ~= nil and label then tabs[#tabs + 1] = { key = key, label = label, count = textOf(t.count), src = t } end
      end
    end
    if #tabs > 0 then
      for _, t in ipairs(tabs) do if t.key == ctx.tab then chosen = t end end
      -- m.tab: the tab shown when the page's entry has none chosen yet (M1-047: a faction's Items when it has no quests)
      if not chosen and m.tab ~= nil then for _, t in ipairs(tabs) do if t.key == m.tab then chosen = t end end end
      chosen = chosen or tabs[1]
      out.tabs, out.tab, out.tabsAt = {}, chosen.key, m.tabsAt == "head" and "head" or "body"
      for i, t in ipairs(tabs) do out.tabs[i] = { key = t.key, label = t.label, count = t.count, cur = t == chosen } end
      local secs = chosen.src.sections
      if isFn(secs) then
        local ok, got = pcall(secs)
        secs = ok and got or nil
        if not ok and isFn(NS.caught) then pcall(NS.caught, "the Compendium tab " .. tostring(chosen.key), got) end
      end
      out.tabFrom = #out.sections + 1            -- the first section drawn under the tab bar
      for _, x in ipairs(sectionList(secs, ctx.picks)) do out.sections[#out.sections + 1] = x end
    end
  end
  local notes = m.notes
  if type(notes) == "string" then notes = { notes } end
  for _, n in ipairs(isTable(notes) and notes or {}) do if str(n) then out.notes[#out.notes + 1] = n end end
  -- The expanded place map supplies its own facts and result rail.
  local ib = m.infobox
  if out.tab == "map" and out.sections[1] and out.sections[1].map and out.sections[1].map.embed then
    out.lead, out.facts, ib = nil, {}, nil
  end
  if isTable(ib) then
    local box = { title = textOf(ib.title), groups = {}, summaryFirst = ib.summaryFirst == true, detail = ib.detail == true or nil,
      labelShare = tonumber(ib.labelShare),
      stackedNote = textOf(ib.stackedNote),
      progress = isTable(ib.progress) and ib.progress or nil, note = textOf(ib.note) }
    if isTable(ib.picture) then
      local p = ib.picture
      box.picture = { zone = textOf(p.zone), x = tonumber(p.x), y = tonumber(p.y), label = textOf(p.label),
        map = p.map, preview = p.preview }
    end
    box.portrait = iconOf(ib.portrait)
    -- a creature's figure (a model frame of ours; none drawn when the game has no model loaded) and an item's own
    -- tooltip (the game's lines on a dark card), each at the box's top (M1-039)
    if isTable(ib.model) and (tonumber(ib.model.creature) or tonumber(ib.model.display)) then
      box.model = { creature = tonumber(ib.model.creature), display = tonumber(ib.model.display) }
    end
    if isTable(ib.tooltip) and tonumber(ib.tooltip.item) then
      box.tooltip = { item = tonumber(ib.tooltip.item), kind = textOf(ib.tooltip.kind),
        icon = iconOf(ib.tooltip.icon), variant = ib.tooltip.variant }
    end
    for _, g in ipairs(isTable(ib.groups) and ib.groups or {}) do
      if isTable(g) then
        -- (M1-189) count: words at the heading's right; lines: the group's own list of link rows (WikiPage boxLines)
        -- entries (M1-191): a group of linked entries with their own lines (an item's quests), drawn by WikiPage
        local grp = { title = textOf(g.title), rows = {}, count = g.count and textOf(g.count) or nil,
          lines = isTable(g.lines) and g.lines or nil, entries = isTable(g.entries) and g.entries or nil }
        for _, r in ipairs(isTable(g.rows) and g.rows or {}) do
          local f = factOf(r)
          if f then grp.rows[#grp.rows + 1] = f end
        end
        box.groups[#box.groups + 1] = grp
      end
    end
    out.infobox = box
  end
  return out
end

local function defTitle(d, e)
  if not d then return nil end
  if type(d.title) == "string" then return d.title end
  if isFn(d.title) then
    local ok, t = pcall(d.title, e.id, e.variant)
    if ok and str(t) then return t end
  end
  return nil
end

-- the title a page has before it is built (a section's name for a section's own page)
local function plainTitle(e)
  local s = sectionBy[e.kind]
  if s and e.id == nil then return s.title end
  local t = defTitle(registry[e.kind], e)
  if t then return t end
  if e.id ~= nil then return e.kind .. " " .. tostring(e.id) end
  return e.kind
end
Wiki.plainTitle = plainTitle

-- The placeholder: one plain line (owner's frame, ticket M1-035)
function Wiki.placeholder(e)
  e = isTable(e) and e or {}
  return Wiki.normalise({ title = plainTitle({ kind = e.kind or "?", id = e.id, variant = e.variant }),
    lead = Wiki.PLACEHOLDER, placeholder = true })
end

-- builds the page of an entry -> the normalised model
function Wiki.page(e)
  if not isTable(e) or not str(e.kind) then return Wiki.normalise({ title = Wiki.TITLE, placeholder = true, lead = Wiki.PLACEHOLDER }) end
  local d = registry[e.kind]
  if not d then return Wiki.placeholder(e) end
  local picks = {}
  if isTable(e.picks) then for k, v in pairs(e.picks) do picks[k] = v end end
  -- A crate link starts on its matching order. Seed once per visit so
  -- changing the tab or clearing the selection survives later repaints.
  if e.kind == "crate" and not picks.tradeTab then
    picks.tradeTab, picks.crate = "crates", e.id
    if e.variant == "A" or e.variant == "H" then picks.tradeSide = e.variant end
    if e.visit then e.picks = picks end
  end
  -- Keep only navigation state, never rows or frames, on a history entry.
  e.bookmark = e.bookmark or {}
  if (e.kind == "quests" or e.kind == "questProgress") and e.bookmark.draft then
    e.picks.index, picks.index, e.bookmark.draft = e.bookmark.draft, e.bookmark.draft, nil
  end
  local ctx = { tab = e.tab, picks = picks, bookmark = e.bookmark, full = e.visit ~= nil }
  building = e
  local ok, m = pcall(d.build, e.id, e.variant, ctx)
  building = nil
  if not ok then
    if isFn(NS.caught) then pcall(NS.caught, "the Compendium page " .. e.kind, m) end
    return Wiki.normalise({ title = plainTitle(e), lead = Wiki.BROKEN, broken = tostring(m) })
  end
  if not isTable(m) then return Wiki.placeholder(e) end
  local model = Wiki.normalise(m, plainTitle(e), ctx)
  if m.profile and NS.WikiCreature then NS.WikiCreature.profile(model, m.profile, ctx) end
  -- Table positions belong to a single visit and tab. Only scalar fields
  -- per section survive navigation, never the data or its widgets.
  e.tables = e.tables or {}
  local tab = model.tab or e.tab or false
  e.tables[tab] = e.tables[tab] or {}
  model.tables = e.tables[tab]
  model.visit = e.visit
  return model
end

function Wiki.model()
  local e = hist[pos]
  if not e then return nil end
  if built.entry ~= e then
    built.entry, built.model = e, Wiki.page(e)
  end
  return built.model
end

-- the section a page belongs to (nil: none)
local function sectionOf(e)
  if not e then return nil end
  if sectionBy[e.kind] and e.id == nil then return e.kind end
  local d = registry[e.kind]
  if d and d.section then return d.section end
  if sectionBy[e.kind] then return e.kind end
  return nil
end
Wiki.sectionOf = sectionOf

function Wiki.breadcrumb()
  local e = hist[pos]
  if not e then return { { text = Wiki.TITLE, current = true } } end
  local out = {}
  local sk = sectionOf(e)
  local s = sk and sectionBy[sk]
  local isSection = s and e.kind == sk and e.id == nil
  if s and not isSection then out[#out + 1] = { text = s.title, kind = s.key } end
  local d = registry[e.kind]
  if d and d.crumbs then
    local ok, list = pcall(d.crumbs, e.id, e.variant)
    if ok and isTable(list) then
      for _, c in ipairs(list) do
        local text = isTable(c) and textOf(c.text or c[1])
        if text then
          local kind = c.kind or c[2]
          local variant = c.variant
          if variant == nil then variant = c[4] end
          out[#out + 1] = { text = text, kind = str(kind) and kind or nil, id = c.id ~= nil and c.id or c[3],
            variant = variant }
        end
      end
    end
  end
  local m = Wiki.model()
  out[#out + 1] = { text = m and m.title or plainTitle(e), current = true }
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The side tree
---------------------------------------------------------------------------------------------------------------



function Wiki.treeShut() return tree.shut end
function Wiki.setTreeShut(v) tree.shut = v == true tell("tree") end
function Wiki.toggleTree() Wiki.setTreeShut(not tree.shut) end

-- a section's children: every registered kind of that section lends its lines
local function childrenOf(key)
  local out = {}
  local kinds = {}
  for k in pairs(registry) do kinds[#kinds + 1] = k end
  table.sort(kinds)
  for _, k in ipairs(kinds) do
    local d = registry[k]
    if d.section == key then for _, c in ipairs(d.children) do out[#out + 1] = c end end
  end
  return out
end

local function isOpen(key, curSec)
  local v = tree.open[key]
  if v ~= nil then return v end
  return key == curSec
end

function Wiki.toggleSection(key)
  if not sectionBy[key] then return false end
  local e = hist[pos]
  tree.open[key] = not isOpen(key, sectionOf(e))
  tell("tree")
  return true
end

function Wiki.tree()
  local e = hist[pos]
  local function currentChild(c)
    return same(c, e) or (c.allIds and e and e.kind == c.kind and c.variant == e.variant)
  end
  local curSec = sectionOf(e)
  local rows = {}
  for _, s in ipairs(Wiki.SECTIONS) do
    local kids = s.action and {} or childrenOf(s.key)
    -- the page shown, when it is in this section and is not the section's own page nor one of its lines, gets a line
    -- of its own under the section (the prototype's tree: "NPCs and monsters", then "Scarlet Spellbinder")
    local here = e ~= nil and curSec == s.key and not (e.kind == s.key and e.id == nil)
    if here then
      for _, c in ipairs(kids) do if currentChild(c) then here = false end end
    end
    local hasKids = #kids > 0 or here
    local open = hasKids and isOpen(s.key, curSec)
    rows[#rows + 1] = { depth = 0, key = s.key, title = s.title, kind = not s.action and s.key or nil,
      action = s.action, hasKids = hasKids, open = open,
      cur = e ~= nil and e.kind == s.key and e.id == nil }
    if open then
      for _, c in ipairs(kids) do
        rows[#rows + 1] = { depth = 1, key = s.key, title = c.title, kind = c.kind, id = c.id, variant = c.variant,
          cur = e ~= nil and currentChild(c) }
      end
      if here then
        local m = Wiki.model()
        rows[#rows + 1] = { depth = 1, key = s.key, title = m and m.title or plainTitle(e), kind = e.kind, id = e.id,
          variant = e.variant, cur = true }
      end
    end
  end
  return { shut = tree.shut, rows = rows }
end

---------------------------------------------------------------------------------------------------------------
-- Words and numbers the page kinds share (M1-039; logic, plain text)
---------------------------------------------------------------------------------------------------------------

-- "2,319"; nil for what is not a number; a fraction keeps up to two places ("0.75")
function Wiki.num(n)
  n = tonumber(n)
  if not n then return nil end
  local neg = n < 0
  if neg then n = -n end
  local whole, frac = string.format("%.2f", n):match("^(%d+)%.(%d+)$")
  if not whole then return tostring(n) end
  frac = frac:gsub("0+$", "")
  local out = whole:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  if frac ~= "" then out = out .. "." .. frac end
  return (neg and "-" or "") .. out
end
-- copper -> "2g 88s 15c" (the parts that are not 0; 0 is "0c"); nil for what is not a number
function Wiki.money(c)
  c = tonumber(c)
  if not c then return nil end
  c = math.floor(c + 0.5)
  if c > 0 and NS.Skin and NS.Skin.coins then return NS.Skin.coins(c) end
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = Wiki.num(g) .. "g" end
  if s > 0 then out[#out + 1] = s .. "s" end
  if k > 0 or #out == 0 then out[#out + 1] = k .. "c" end
  return table.concat(out, " ")
end
-- a chance in percent, the prototype's DB.pct (compendium.html): "35%" (10 and up: whole), "5.1%", "0.75%", "0.06%";
-- nil for none
-- The prototype's export rounds first (tools/export_db.py drow: under 0.005 two significant digits, else two
-- decimals), then DB.pct words it: 10 and up whole, 1 and up one decimal (".0" dropped), below 1 as the number is.
function Wiki.pct(v)
  v = tonumber(v)
  if not v then return nil end
  if v > 0 and v < 0.005 then return (string.format("%.2g", v)) .. "%" end
  v = math.floor(v * 100 + 0.5) / 100
  local s
  if v >= 10 then s = tostring(math.floor(v + 0.5))
  elseif v >= 1 then s = (string.format("%.1f", v):gsub("%.0$", ""))
  else s = (string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", "")) end
  return s .. "%"
end

-- Display order only. Never use the highest percentage to decide between competing records.
-- key(row) -> the thing the line is about (an item and its way). Kept per list while its length is the same.
local function rankLess(a, b)
  local an, bn = a.n ~= nil, b.n ~= nil
  if an ~= bn then return an end
  local ao, bo = a.label == "open", b.label == "open"
  if ao ~= bo then return ao end
  local ac, bc = tonumber(a.chance) or -1, tonumber(b.chance) or -1
  if ac ~= bc then return ac > bc end
  return (tonumber(a.item or a.id) or 0) < (tonumber(b.item or b.id) or 0)
end
Wiki.rankLess = rankLess
-- Some gathering spells describe the same method on the same creature. Keep the most substantial
-- count without adding overlapping samples. For tied evidence keep the row, but withhold the number.
local function preferred(a, b)
  local an, bn = tonumber(a.n) or 0, tonumber(b.n) or 0
  if an ~= bn then return an > bn and a or b end
  if (a.label == "open") ~= (b.label == "open") then return a.label == "open" and a or b end
  if a.chance == b.chance or a.disputed then return a end
  if a.chance == nil then return b end
  if b.chance == nil then return a end
  local copy = {}
  for k, v in pairs(a) do copy[k] = v end
  copy.chance, copy.disputed = nil, true
  return copy
end
local merged = setmetatable({}, { __mode = "k" })
function Wiki.mergeLines(rows, key)
  if not isTable(rows) then return {} end
  local per = merged[rows]
  if not per then per = setmetatable({}, { __mode = "k" }) merged[rows] = per end
  local hit = per[key]
  if hit and hit.n == #rows then return hit.out end
  local best, order = {}, {}
  for _, r in ipairs(rows) do
    local k = key(r)
    if k ~= nil then
      if r.quest ~= nil or r.group ~= nil or r.difficulty ~= nil then
        k = tostring(k) .. ":" .. tostring(r.quest) .. ":" .. tostring(r.group) .. ":" .. tostring(r.difficulty)
      end
      local b = best[k]
      if b == nil then best[k] = r order[#order + 1] = k
      else best[k] = preferred(b, r) end
    end
  end
  local out = {}
  for i, k in ipairs(order) do out[i] = best[k] end
  table.sort(out, rankLess)
  per[key] = { n = #rows, out = out }
  return out
end

-- A quieter text inside a cell ("Stonetusk Boar  skinning"): WikiPage paints it; plain without the painter.
function Wiki.faint(t)
  if t == nil then return nil end
  if isFn(Wiki.faintPaint) then
    local ok, v = pcall(Wiki.faintPaint, t)
    if ok and type(v) == "string" then return v end
  end
  return t
end

-- A sort done in slices (the landing lists, should-fix 6 of the M1-039 review: 25,000 names were sorted in one
-- frame): a bottom-up merge sort, about `budget` element moves a step. Wiki.sliceSort(list, less [, budget]) -> a
-- stepper: step() -> true while more is to do; when it answers false the list is sorted in place.
function Wiki.sliceSort(list, less, budget)
  budget = budget or 4000
  local n = #list
  local run, src, dst = 1, list, {}
  local lo, i, j, k, mid, hi = 1, nil, nil, nil, nil, nil
  local function startPair()
    mid = math.min(lo + run - 1, n)
    hi = math.min(lo + 2 * run - 1, n)
    i, j, k = lo, mid + 1, lo
  end
  local done = n <= 1
  if not done then startPair() end
  return function()
    if done then return false end
    local moves = 0
    while moves < budget do
      if k > hi then
        lo = hi + 1
        if lo > n then
          src, dst = dst, src
          run = run * 2
          lo = 1
          if run >= n then
            if src ~= list then for x = 1, n do list[x] = src[x] end end
            done = true
            return false
          end
        end
        startPair()
      end
      if i <= mid and (j > hi or not less(src[j], src[i])) then dst[k] = src[i] i = i + 1
      else dst[k] = src[j] j = j + 1 end
      k = k + 1
      moves = moves + 1
    end
    return true
  end
end
-- "57", "57 to 58"; nil when neither is a number
function Wiki.levels(lo, hi)
  lo, hi = tonumber(lo), tonumber(hi)
  if not lo then lo = hi end
  if not lo then return nil end
  if not hi or hi == lo then return tostring(lo) end
  return lo .. " to " .. hi
end
-- the word for how often (the prototype's): always, common, uncommon, rare, very rare; nil for no rate
function Wiki.rarity(p)
  p = tonumber(p)
  if not p then return nil end
  if p >= 100 then return "always" end
  if p >= 25 then return "common" end
  if p >= 5 then return "uncommon" end
  if p >= 1 then return "rare" end
  return "very rare"
end
-- Texts the drawing side paints (WikiPage sets the painters at load; logic files only ask): "no data yet" in its one
-- style, for a list cell; the client's name of a spell (nil when the client has none). Without the painter: plain.
-- Wiki.noData(text): another text in the same style (a name not known yet: "item 12345"; 2026-12-13, additive)
function Wiki.noData(text)
  if isFn(Wiki.nodataPaint) then
    local ok, t = pcall(Wiki.nodataPaint, text)
    if ok and type(t) == "string" then return t end
  end
  return text ~= nil and tostring(text) or "no data yet"
end
function Wiki.spellName(id)
  if not tonumber(id) or not isFn(Wiki.spellNameOf) then return nil end
  local ok, n = pcall(Wiki.spellNameOf, tonumber(id))
  if ok and type(n) == "string" and n ~= "" then return n end
  return nil
end
-- The client's facts of a spell (M1-049; WikiPage's painter asks the game): { name, castMs, minRange, maxRange,
-- costs = { { type, cost, pct } }, cooldownMs, text (the game's description, its numbers filled), subtext } or nil.
-- Each field nil when the client did not answer.
function Wiki.spellFacts(id)
  if not tonumber(id) or not isFn(Wiki.spellFactsOf) then return nil end
  local ok, f = pcall(Wiki.spellFactsOf, tonumber(id))
  if ok and isTable(f) then return f end
  return nil
end

-- Is this thing left out of the Compendium (content not known to be in WoW Forever)? The seams, in order:
-- NS.WikiData.hidden(kind, id) and KoboldDB.hidden(kind, id) (M1-041's part), each a function answering true or a
-- table { [kind] = { [id] = true } }. Neither there: false.
Wiki.HIDDEN = "Not known to be in WoW Forever."
function Wiki.hidden(kind, id, env)
  local M = NS.Model
  if kind == "quest" and M and isFn(M.notInGameHidden) then
    env = env or (isFn(NS.env) and NS.env())
    if M.notInGameHidden(id, env) then return true end
  end
  local WD = NS.WikiData
  local K = rawget(_G, "KoboldDB")
  for _, h in ipairs({ isTable(WD) and WD.hidden or false, isTable(K) and K.hidden or false }) do
    if isFn(h) then
      local ok, v, why = pcall(h, kind, id)
      if ok and v == true then
        if kind == "quest" and M and isFn(M.questExcluded) then return M.questExcluded(id, v, why) end
        return true
      end
    elseif isTable(h) and isTable(h[kind]) and h[kind][id] then
      return true
    end
  end
  return false
end

-- The first page of a fresh window: the book's own page. One plain line until a home page is designed.
Wiki.HOME = "Pick a section on the left. Its pages come as they are built."
Wiki.register("home", { title = Wiki.TITLE, build = function()
  return { title = Wiki.TITLE, lead = Wiki.HOME }
end })

function Wiki.reset()
  for _, e in ipairs(hist) do
    if e.work and isFn(e.work.cancel) then pcall(e.work.cancel) end
    e.work = nil
  end
  hist, pos = {}, 0
  built.entry, built.model = false, false
  tree.shut, tree.open = false, {}
end
