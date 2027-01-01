-- Kobold's Candle: suggestions under the hub's search box (slice S14, ticket M1-073, 2026-12-14; notes/hub-suggest.md).
-- DRAWING: the game only through type() checks and pcall, as the kit (Skin.lua) does. NOT SEEN IN GAME: nothing here
-- has been tried in the game.
--
-- While the player types in the hub's search box (on the map or a wiki page), a small list hangs under the box: a few matches
-- of each available kind, each kind under a small capital label with its count, and
-- a last line "All results for ..." that does what Enter does. A row opens that thing. (hub-a-spec.md part 5,
-- acceptance line 58; the groups follow the Search screen: one kind "NPCs and monsters", 4b line 6.)
--
--   NS.HubSuggest.onText(text, user)   what the box's text became (NS.HubBar.onText hands it in; user = typed)
--   NS.HubSuggest.close([why])         closes the list (the window's popup way)
--   NS.HubSuggest.press(line)          a row (or the last line) pressed: the player's act
--   NS.HubSuggest.shown() -> bool      NS.HubSuggest.frame() -> the list's frame | nil (nil until the hub's box is typed in)
--   NS.HubSuggest.lines(res, env, text) -> lines    the list as a model (logic: no game call)
--   NS.HubSuggest.settle([n])          tests and pictures: the search stepped to its end at once
--   NS.HubSuggest.view, .stats         what the last paint drew; the measures (tests, /candle view)
--
-- The rules this file keeps (CLAUDE.md, hard rules; the brief's points):
--   * THE KEYBOARD: the list never takes it. A paint never sets the box's text or clears its focus. Only a row
--     press clears focus here. The box's own Escape releases the keyboard and dismisses the list in one press.
--   * A POPUP: the list goes through NS.Window.popup(frame, onClose, "suggest") and nothing else; no strata is set.
--     The window's catcher sits one strata above the window, over the search box. The window's seam keeps the box
--     above it while the list shows (NS.Window.liftSearchBox(box, on), notes/hub.md 3.3.3), so a click in the box is
--     not "outside"; a click into the box with the list closed and 3 letters or more opens it again (its OnMouseDown).
--     Kept only for a window without the seam: the click closes the list as "outside", the close sees the pointer
--     over the box (IsMouseOver) and opens it again. Either way a click into the box keeps the text and the keyboard.
--   * A PRESS opens exactly what the row showed when the button went down, or nothing. A press on the list may
--     take the keyboard from the box on its way down (the likely cause of the dead rows seen in game 2026-12-14; the
--     client's part not confirmed): the list stays through that press (HubSuggest.focusLost). While a newer text's search
--     runs, the older text's rows stay dimmed and dead (they may not match the text typed now).
--   * SPEED: the search is SearchView's own (SV.start's job in the lane "suggest", so the results' search can run at the
--     same time without either taking the other's buffers, M1-222; its index, its step of SV.STEP_MS ms): one step a frame
--     from the list's OnUpdate, only while the list shows; a new key drops the old job; the rows shown before stay
--     until the new search is whole. The index, when not built yet, is built by SV.step a slice a frame the same way.
--     Nothing runs under SV.MIN letters (a quest's number typed runs at once, as in Search).
--   * ONLY WHAT IS IN FOREVER: the Search view's own rules, by being its search: the hidden lists and the junk rule in
--     its index, the other faction's quests left out and counted (Candle's own Search, not the Compendium's), a quest
--     not yet in game hidden by name until Settings allows it. Quest IDs still work. Tagged names via SV.questRow;
--     a creature told apart by its level and zone.
--   * Never one text beside another by an estimated width: a row's detail is anchored to the row's right edge and the
--     name ends at the detail's own left edge. The matched letters are lit with colour codes in the same text.
--   * With the hub off nothing of this file exists: the box that hands text in is the hub's own, built only with the
--     hub on; the frame is made on the first letter typed there. Name no function `click` (noauto_test rule 6).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubSuggest = NS.HubSuggest or {}
NS.HubSuggest = HubSuggest

local type, ipairs, pairs, pcall, tostring, tonumber = type, ipairs, pairs, pcall, tostring, tonumber
local floor, max, min = math.floor, math.max, math.min
local find, lower, sub, upper = string.find, string.lower, string.sub, string.upper

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end
local function SV() return isTable(NS.SearchView) and NS.SearchView or nil end
local parchment = {
  hubPanel={.082,.064,.054},hubFrame={.42,.33,.21},hubWin={.082,.064,.054},
  hubText={.97,.87,.72},hubGold={1,.80,.45},hubDim={.79,.70,.58},hubFaint={.59,.51,.44}
}

-- Preview density. The scrollable list itself includes every matching result.
HubSuggest.PER = 3            -- per kind at the top of the mixed overview
HubSuggest.MAX = 12           -- rows in all at most (the heads, notes and the last line aside)
-- Small game icons, using the same files as the Compendium home and creature pages.
HubSuggest.GROUPS = {
  { key = "people", title = "NPCs and monsters", icon = "Interface\\Icons\\Achievement_Character_Orc_Male" },
  { key = "items", title = "Items", icon = "Interface\\Icons\\INV_Sword_27" },
  { key = "spells", title = "Spells", icon = "Interface\\Icons\\INV_Misc_Book_09" },
  { key = "quests", title = "Quests", icon = "Interface\\GossipFrame\\AvailableQuestIcon" },
  { key = "zones", title = "Places", icon = "Interface\\Icons\\INV_Misc_Spyglass_03" },
  { key = "dungeons", title = "Dungeons and raids", icon = "Interface\\Icons\\INV_Misc_Key_03" },
  { key = "bgs", title = "Battlegrounds", icon = "Interface\\Icons\\INV_BannerPVP_01" },
  { key = "factions", title = "Factions", icon = "Interface\\Icons\\INV_Misc_GroupLooking" },
  { key = "classes", title = "Classes", icon = "Interface\\Icons\\INV_Helmet_03" },
  { key = "races", title = "Races", icon = "Interface\\Icons\\Achievement_Character_Human_Male" },
  { key = "profs", title = "Professions", icon = "Interface\\Icons\\Trade_BlackSmithing" },
}
-- Twelve hits, five headings, two omission actions and All results need 411 pixels.
HubSuggest.SIZE = { gap = 4, maxH = 411, pad = 4, padX = 10, icon = 15, iconGap = 7, row = 21, head = 18,
  note = 18, all = 25, minW = 470, maxW = 560, edge = 4, missHead = 32, missX = 4, missSize = 17 }
-- Seconds a place's short name waits for another key before it is looked for and offered (review R3-1). Ordinary
-- typing puts the next key 0.1 to 0.2 s after the last (6 to 12 frames at 60 a second) and a slow hand about 0.3 s;
-- 0.35 s is clear of both and still reads as the list answering the pause, not as a wait.
HubSuggest.SHORT_PAUSE = 0.35
HubSuggest.WORDS = {
  searching = "Searching ...",
  building = "Getting the search ready ... %d%%",
  failed = "The search could not be made ready.",
  all = "All results for \"%s\"",
}
HubSuggest.SEP = " \194\183 "                    -- " · ", as the Search view's own lines

HubSuggest.view = { lines = {}, shown = false, text = nil, paints = 0, stale = false }
HubSuggest.stats = { keys = 0, jobs = 0, dropped = 0, slices = 0, indexSlices = 0, worstSlice = 0, worstKey = 0,
  lastRowsMs = nil, lastRowsFrames = nil, reopened = 0, closes = {}, presses = 0 }

local o = nil            -- the list: { frame, lines = pool, box, bar, ... } made on the first letter typed

---------------------------------------------------------------------------------------------------------------
-- The model (logic: no game call; SearchView's own words for each row)
---------------------------------------------------------------------------------------------------------------

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- the matched letters lit in the name (colour codes inside the same text: no width is estimated). Only a plain name
-- (no escape) and a plain text (ASCII), the first place it is found; else the name as it is.
local function hex(c) return string.format("ff%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5)) end
function HubSuggest.lit(name, folded, colour)
  name = tostring(name or "")
  if type(folded) ~= "string" or folded == "" or find(name, "|", 1, true) or find(folded, "[\128-\255]") then return name, false end
  local a, b = find(lower(name), folded, 1, true)
  if not a then return name, false end
  local c = colour or (isTable(K()) and K().C.hubGold) or { 1, 0.8, 0.3 }
  return sub(name, 1, a - 1) .. "|c" .. hex(c) .. sub(name, a, b) .. "|r" .. sub(name, b + 1), true
end

local function levelText(lo, hi)
  if not lo then return nil end
  if hi and hi ~= lo then return "levels " .. lo .. " to " .. hi end
  return "level " .. lo
end

-- one row of group g from a Search row r -> line
local function rowOf(g, r, env, folded, includeSide)
  local S, SEP = SV(), HubSuggest.SEP
  local l = { kind = "row", group = g }
  if g == "quests" then
    local q = S.questRow(r.id, env, includeSide)
    l.id, l.name, l.detail = r.id, q.name, q.right
    l.notInGame, l.grey = q.notInGame, q.notInGame ~= nil
  elseif g == "people" then
    l.id, l.name = r.id, r.name
    local parts = {}
    if type(r.rk) == "number" and r.rk > 0 then parts[#parts + 1] = "level " .. floor(r.rk) end
    local okP, pl = pcall(S.placeOf, r.id, env)
    if okP and isTable(pl) and pl.zone then parts[#parts + 1] = tostring(pl.zone) l.zone = pl.zoneKey end
    l.detail = #parts > 0 and table.concat(parts, SEP) or "creature"
  elseif g == "spells" then
    l.id, l.name, l.detail, l.icon = r.id, r.name, r.detail, r.icon
  elseif g == "items" then
    l.id, l.name, l.quality = r.id, r.name, r.quality
    l.icon = r.icon
    local slot = NS.SearchKeys.SLOT[r.slot]
    if slot then l.detail = slot
    elseif isTable(r.needed) and #r.needed > 0 then l.detail = "Quest item"
    elseif isTable(r.starts) and #r.starts > 0 then l.detail = "Starts a quest"
    elseif isTable(r.reward) and #r.reward > 0 then l.detail = "Quest reward"
    else l.detail = "Item" end
  elseif r.page then
    l.id, l.name, l.detail, l.page = r.id, r.name, r.page, r.page
  else
    local z = S.zoneRow(r, env)
    l.key, l.name = r.key, z.name
    local lv = levelText(z.lo, z.hi)
    l.detail = tostring(z.word or "zone") .. (lv and (SEP .. lv) or "")
  end
  l.detail = r.reason or l.detail
  if NS.CompendiumSearch then
    l.destination,l.detail = NS.CompendiumSearch.destination(g,r,l.detail,env.side)
    l.icon = NS.CompendiumSearch.icon(g,r,l.icon)
    if g=="trainers" then
      local place=S.placeOf(r.id,env)
      if place.zone then l.zone=place.zone end
    end
  end
  l.text, l.lit = HubSuggest.lit(l.name, folded)
  return l
end

-- The list for a search's result (res, SearchView's), the text typed now and the env -> lines:
--   { kind = "head", group, title, n } | { kind = "row", group, id | key, name, text (lit), detail, grey, quality }
--   | { kind = "note", text, dim } | { kind = "all", text }
-- res nil: still searching (no rows of an older text to show).
function HubSuggest.lines(res, env, text)
  if NS.CompendiumSearch then res=NS.CompendiumSearch.results(res,true) end
  env = isTable(env) and env or {}
  local W = HubSuggest.WORDS
  local out = {}
  local typed = tostring(text or "")
  local allLine = { kind = "all", text = W.all:format(typed) }
  if not isTable(res) or res.preparing then
    out[1] = { kind = "note", text = W.searching, dim = true }
    out[2] = allLine
    return out
  end
  if res.building then
    local S = SV()
    local p = S and S.progress and S.progress[env.side == "H" and "H" or "A"] or 0
    out[1] = { kind = "note", text = W.building:format(floor((tonumber(p) or 0) * 100 + 0.5)), dim = true }
    out[2] = allLine
    return out
  end
  if res.failed then
    out[1] = { kind = "note", text = W.failed, dim = true }
    return out
  end
  local S = SV()
  local total = (S and isFn(S.total)) and S.total(res) or 0
  if total == 0 and not res.additional then
    -- Nothing found (M1-197): the Search's own lines (SV.missLines: quests left out and the way to see them, the
    -- menus that narrowed it, other names that do find something), then the last line as always: Enter still opens
    -- the full results. Here every one is a note: the heading (heading = true), the help, and a name offered with
    -- how many it finds after it in the same text (no width estimated; the colours are the painter's).
    for _, l in ipairs(S.missLines(res, env)) do
      if l.kind == "alt" then
        out[#out + 1] = { kind = "note", action = "alt", query = l.query, name = l.text, count = l.right,
          text = l.text .. HubSuggest.SEP .. l.right, miss = true }
      elseif l.kind == "miss" then
        out[#out + 1] = { kind = "note", text = l.text, title = true, heading = true, miss = true }
      else
        out[#out + 1] = l
      end
    end
    out[#out + 1] = allLine
    return out
  end
  local shown, left = 0, 0
  for _, group in ipairs(res.groups or HubSuggest.GROUPS) do if (res.found[group.key] or 0) > 0 then left = left + 1 end end
  local groups, exactOnly = S.suggestGroups(res, res.groups or HubSuggest.GROUPS)
  for _, gdef in ipairs(groups) do
    local g = gdef.key
    local n = isTable(res.found) and tonumber(res.found[g]) or 0
    if n > 0 and shown < HubSuggest.MAX then
      out[#out + 1] = { kind = "head", group = g, title = res.scopeLabel or gdef.title, n = n }
      local per = o and o.wide and 5 or HubSuggest.PER
      local rows = S.rows(res, g, per)
      left = left - 1
      for i = 1, min(#rows, per, HubSuggest.MAX - shown - left) do
        if shown >= HubSuggest.MAX then break end
        if exactOnly[g] and rows[i].score > 0 then break end
        local okR, l = pcall(rowOf, g, rows[i], env, res.folded, res.includeSide)
        if okR and l then
          l.icon = l.icon or gdef.icon
          out[#out + 1] = l
          shown = shown + 1
        else
          caught("a suggestion row", l)
        end
      end
    end
  end
  S.visibilityLines(out, res)
  out[#out + 1] = allLine
  return out
end

-- the height of each kind of line
local function heightOf(l)
  local Z = HubSuggest.SIZE
  if l.kind == "type" then return 19 end
  if l.heading then return Z.missHead end
  if l.kind == "head" then return Z.head elseif l.kind == "note" then return Z.note elseif l.kind == "all" then return Z.all end
  return Z.row
end
HubSuggest.heightOf = heightOf

-- the lines cut to a height: rows go from the kind that has the most, a kind's head with its last row; the last
-- line and the notes stay -> lines, height
function HubSuggest.fit(lines, room)
  local Z = HubSuggest.SIZE
  local function total(ls) local h = 2 * Z.pad for _, l in ipairs(ls) do h = h + heightOf(l) end return h end
  local h = total(lines)
  local guard = 0
  while h > room and guard < 64 do
    guard = guard + 1
    local count, lastOf = {}, {}
    for i, l in ipairs(lines) do
      if l.kind == "row" then count[l.group] = (count[l.group] or 0) + 1 lastOf[l.group] = i end
    end
    local best, bn = nil, 0
    -- Ties drop the last group first so a promoted exact match is kept.
    for g, n in pairs(count) do
      if n > bn or (n == bn and best and lastOf[g] > lastOf[best]) then best, bn = g, n end
    end
    if not best then break end
    local cut = {}
    for i, l in ipairs(lines) do
      local drop = (i == lastOf[best]) or (bn == 1 and l.kind == "head" and l.group == best)
      if not drop then cut[#cut + 1] = l end
    end
    lines = cut
    h = total(lines)
  end
  return lines, h
end

---------------------------------------------------------------------------------------------------------------
-- The search: SearchView's job, a step a frame
---------------------------------------------------------------------------------------------------------------

local function clock()
  local S = SV()
  if S and isFn(S.realClock) then local ok, t = pcall(S.realClock) if ok and type(t) == "number" then return t end end
  return os.clock() * 1000
end

local function hubHost() local H = NS.Hub return isTable(H) and isFn(H.host) and H.host() or nil end
local function envNow()
  local h = hubHost()
  if isTable(h) and isFn(h.env) then local ok, e = pcall(h.env) if ok and isTable(e) then return e end end
  if isFn(NS.env) then local ok, e = pcall(NS.env) if ok and isTable(e) then return e end end
  return {}
end
local function searchSurface()
  local H = NS.Hub
  if not (isTable(H) and isFn(H.on) and H.on()) then return false end
  local ok, w = pcall(H.where)
  if ok and w=="page" and NS.CompendiumSearch.current() then return "results" end
  if ok and w == "view" and o and o.results and o.bar.host.state.view == "search" then return "results" end
  return ok and (w == "hub" or w == "page") and w
end
local function boxFocused()
  if not (o and o.box) then return false end
  local ok, has = call(o.box, "HasFocus")
  return ok and has == true
end
local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local paint, showList, tickOn, tickOff

-- Is a text under SV.MIN letters the short name players type for a place, its initials or a nickname (M1-197: the
-- mock-up's "WC")? No two-letter search runs: SV.shortOffer only reads the index's small table of places.
local function shortName(S, clean)
  if tonumber(clean) or not isFn(S.shortOffer) then return false end
  local ok, yes = pcall(S.shortOffer, clean)
  return ok and yes == true
end
-- Does a text under SV.MIN letters still open the list? A number (a quest's) at once; a place's short name only
-- once its place is found (shortLook below).
local function shortOpens(S, clean) return tonumber(clean) ~= nil or shortName(S, clean) end
-- a look for a place's short name that is under way, out of sight, is dropped (a key, the list closing, a restore)
local function dropShort()
  if not (o and o.shortLook) then return end
  o.shortLook = nil
  if not HubSuggest.shown() then o.results = nil end      -- (set ahead of a list that now does not open)
end

local function sameContext()
  local S = SV()
  return S and o.filters == (o.surface=="results" and o.bar.filters or nil) and o.scope == o.bar.scope and o.includeSide == o.bar.includeSide and o.surface == searchSurface()
    and o.contextKey == S.suggestKey(envNow())
end

-- A place's short name (two letters: "WC", "ST"; review R2-2). Two letters are on the way to a longer word far more
-- often than they are a place, so NOTHING is shown for them while the place is looked for: the look (SearchView's
-- SV.fixStart: the index's small table of places, then each place searched for) runs out of sight, a step a frame
-- through NS.after, and the list opens only when it has a place to offer, with that offer. It ends by itself; a key,
-- the list closing or a restore drops it (o.shortLook is then no longer this one). The index not built yet (the
-- first thing typed after a login): built first, a slice a frame, by this same chain (never beside the list's own).
local function shortLook(S, text, env, opts)
  local token = { text = text }
  o.shortLook = token
  local side = env.side == "H" and "H" or "A"
  local surface = o.surface
  local function after(fn) return isFn(NS.after) and NS.after(0, fn) end
  local function finish(res)
    if o.shortLook ~= token then return end
    o.shortLook = nil
    local alts = isTable(res) and isTable(res.miss) and res.miss.alts or nil
    if alts and #alts > 0 and o.text == text and surface and searchSurface() == surface then
      o.res, o.resText = res, text
      if HubSuggest.shown() then paint() else showList() end
      return
    end
    -- no place to offer: as any other two letters, the list is shut
    if o.res and o.res.short then o.res, o.resText = nil, nil end
    if HubSuggest.shown() and not o.types and o.text == text then HubSuggest.close("short")
    elseif not HubSuggest.shown() then o.results = nil end
  end
  local function look()
    if o.shortLook ~= token then return end
    local okS, job = pcall(S.start, text, env, opts)
    if not okS or not isTable(job) then caught("the suggestions' short name", job) return finish(nil) end
    local res = job.res
    if not (res.short and isFn(S.fixWanted) and S.fixWanted(res)) then return finish(nil) end
    local fix = S.fixStart(res, env, "suggest")
    local function step()
      while o.shortLook == token do
        local t0 = clock()
        local ok, done = pcall(fix.step, fix, S.STEP_MS - 0.5)
        local ms = clock() - t0
        HubSuggest.stats.slices = HubSuggest.stats.slices + 1
        if ms > HubSuggest.stats.worstSlice then HubSuggest.stats.worstSlice = ms end
        if not ok then caught("the suggestions' short name", done) return finish(nil) end
        if done then return finish(res) end
        if after(step) then return end              -- (no timer: the rest at once)
      end
    end
    if not after(step) then step() end
  end
  if isFn(S.ready) and not S.ready(side) then
    local function build()
      while o.shortLook == token do
        local t0 = clock()
        local ok, done, frac = pcall(S.step, side)
        local ms = clock() - t0
        HubSuggest.stats.indexSlices = HubSuggest.stats.indexSlices + 1
        if ms > (HubSuggest.stats.worstIndexSlice or 0) then HubSuggest.stats.worstIndexSlice = ms end
        if not ok then caught("the suggestions' index", done) return finish(nil) end
        if isTable(S.progress) then S.progress[side] = done and 1 or frac end
        if done then return look() end
        if after(build) then return end
      end
    end
    if not after(build) then build() end
  else
    look()
  end
  return "short"
end

-- a new search for the text typed now (the old one is dropped: never stepped again). -> "short" when the text is a
-- place's short name: nothing was searched and nothing is to be shown yet (shortLook above)
local startSearch

-- A place's short name TYPED waits for a pause in the typing before it is looked for at all (review R3-1). The look
-- takes one to three frames and the next key of a longer word comes six to twelve frames after ("sm" on the way to
-- "smelt"), so a list opened as soon as the place was found still flashed between two keys. Nothing is done and
-- nothing is shown until HubSuggest.SHORT_PAUSE has passed with the box still holding those letters; any key, the
-- list closing, Enter, Escape or a restore drops it (the same token as the look's: o.shortLook). One timer, set by
-- the key; no work of any frame. A click into the box, or Back to the letters, does not wait (HubSuggest.boxPressed).
local function shortPause(text)
  local token = { text = text, waiting = true }
  o.shortLook = token
  local function go()
    if o.shortLook ~= token then return end
    o.shortLook = nil
    if o.text ~= text or not searchSurface() or not boxFocused() then return end
    startSearch(text)
  end
  if not (isFn(NS.after) and NS.after(HubSuggest.SHORT_PAUSE, go)) then go() end   -- (no timer: looked for at once)
end

function startSearch(text)
  local S = SV()
  if o.job and not o.job.done then HubSuggest.stats.dropped = HubSuggest.stats.dropped + 1 end
  o.job, o.building, o.fix, o.shortLook = nil, false, nil, nil
  local env = envNow()
  local key = S.suggestKey(env)
  local surface = searchSurface()
  local filters = surface=="results" and o.bar.filters or nil
  local folded = isFn(S.fold) and S.fold(trim(text)) or lower(trim(text))
  local short = #folded < (2) and shortName(S, trim(text))
  -- (a short name's own offer stays up while it is looked for again: nothing is said in between)
  local keep = short and o.res and o.res.short and o.resText == text
  if not keep and (filters ~= o.filters or key ~= o.contextKey or surface ~= o.surface or o.scope ~= o.bar.scope or o.includeSide ~= o.bar.includeSide) then
    o.res, o.resText = nil, nil
  end
  o.contextKey, o.scope, o.includeSide, o.surface = key, o.bar.scope, o.bar.includeSide, surface
  o.env, o.filters = env, filters
  local state=surface=="results" and NS.CompendiumSearch.current()
  local wide = surface=="page" or (surface=="results" and (state and not state.fromMap or o.bar.fromBook))
  -- its own lane (M1-222): the results' search can run at the same time, and neither takes the other's buffers
  local opts = S.options(o.bar.scope, wide, o.bar.includeSide, filters)
  if NS.CompendiumSearch then opts.redesign=true end
  opts.lane = "suggest"
  if short then return shortLook(S, text, env, opts) end
  local ok, job = pcall(S.start, text, env, opts)
  if not ok or not isTable(job) then caught("the suggestions' search", job) return end
  if not job.res.short then HubSuggest.stats.jobs = HubSuggest.stats.jobs + 1 end   -- a short text is not searched
  if job.res.building then
    o.building = true
    o.res = job.res
    o.resText = text
    return
  end
  o.job = job
  if job.done then o.res, o.resText = job.res, text end
end

-- The base index knows nothing about supplemental matches. Avoid a full
-- spelling scan after a successful trainer, talent, recipe or trade lookup.
local function wantsCorrection(S,res)
  if not S.fixWanted(res) then return false end
  return not (res.opts and res.opts.redesign and NS.CompendiumSearch.results(res,true).additional)
end

-- one bounded piece of work a frame: the index a slice, else the search a step
local function work(t0)
  if not o then return false end
  local S = SV()
  t0 = t0 or clock()
  local more, ms = false, nil
  -- A data part can arrive without a log or Settings event. Retire the
  -- old job before it reads a replaced index or publishes stale rows.
  if not sameContext() then
    startSearch(o.text)
    more = true
  elseif o.building then
    local side = (o.env and o.env.side == "H") and "H" or "A"
    local ok, done, frac = pcall(S.step, side)
    HubSuggest.stats.indexSlices = HubSuggest.stats.indexSlices + 1
    local ims = clock() - t0
    if ok and not done then ms = ims end -- only the final slice also starts the query
    if ims > (HubSuggest.stats.worstIndexSlice or 0) then HubSuggest.stats.worstIndexSlice = ims HubSuggest.stats.worstIndexAt = HubSuggest.stats.indexSlices end
    -- the first slice adopts SearchView's ready-made list whole (SV.adopt, its own one-time work): measured apart
    if HubSuggest.stats.indexSlices > 1 and ims > (HubSuggest.stats.worstIndexLater or 0) then HubSuggest.stats.worstIndexLater = ims end
    if not ok then
      caught("the suggestions' index", done)
      o.building = false
      o.res = { failed = true, text = o.text }
    else
      if isTable(S.progress) then S.progress[side] = frac end
      if done then
        if isTable(S.progress) then S.progress[side] = 1 end
        startSearch(o.text)
      end
      more = true
    end
  elseif o.job and not o.job.done then
    -- This frame also checks context, measures the work and paints the
    -- visible suggestions. Keep some of the shared 4 ms for those calls.
    local ok, done = pcall(o.job.step, o.job, nil, S.STEP_MS - 1.5)
    HubSuggest.stats.slices = HubSuggest.stats.slices + 1
    if not ok then
      caught("the suggestions' search", done)
      o.job = nil
    elseif done then
      o.res, o.resText = o.job.res, o.text
    end
    more = true
  elseif o.res and o.res.opts and o.res.opts.redesign and NS.CompendiumSearch.prepare(o.res) then
    more = true
  elseif o.fix then
    -- the look for other names after a miss (M1-197; SearchView's SV.fixStart): a slice a frame, in its own lane
    local fix = o.fix
    local ok, done = pcall(fix.step, fix, S.STEP_MS - 0.5)   -- the look keeps a margin of its own back (SV.FIX_MARGIN)
    if not ok then
      caught("the suggestions' look for other names", done)
      fix.res.miss = fix.res.miss or { alts = {}, done = true }
      done = true
    end
    if done then o.fix = nil end
    more = true
  elseif o.res and o.resText == o.text and wantsCorrection(S,o.res) then
    o.fix = S.fixStart(o.res, o.env, "suggest")
    more = true
  end
  ms = ms or clock() - t0
  if ms > HubSuggest.stats.worstSlice then HubSuggest.stats.worstSlice = ms end
  o.workMs = (o.workMs or 0) + ms
  return more
end

-- nothing left to do for the text typed: the search is whole, and so is the look for other names when it found
-- nothing
local function settled()
  if not o then return o end
  if o.building or (o.job ~= nil and not o.job.done) or o.fix then return false end
  if o.res and o.res.opts and o.res.opts.redesign and NS.CompendiumSearch.pending(o.res) then return false end
  local S = SV()
  return not (S and o.res and o.resText == o.text and wantsCorrection(S,o.res))
end

-- the list's OnUpdate: work only while the list shows; a repaint when the search is whole
local function tick()
  if not (o and HubSuggest.shown()) then tickOff() return end
  if o.endOnTick then o.endOnTick = nil HubSuggest.pressEnded() if not HubSuggest.shown() then return end end
  o.frames = (o.frames or 0) + 1
  local wasText = o.resText
  local t0 = clock()
  work(t0)
  local function measure()                     -- the frame's whole share: the work and the paint
    local ms = clock() - t0
    if ms > HubSuggest.stats.worstSlice then HubSuggest.stats.worstSlice = ms end
  end
  if settled() then
    tickOff()
    -- a text too short to search whose place found nothing after all (a Type that has none of it): the list goes,
    -- as it stays shut for any other two letters
    if o.res and o.res.short and o.resText == o.text and not tonumber(o.text)
        and not (isTable(o.res.miss) and isTable(o.res.miss.alts) and #o.res.miss.alts > 0) then
      HubSuggest.close("short")
      return
    end
    local tp = clock()
    paint()
    o.workMs = (o.workMs or 0) + (clock() - tp)        -- the paint counts in the key's time too
    measure()
    if o.resText == o.text and o.keyAt then
      HubSuggest.stats.lastRowsMs = o.workMs or 0
      HubSuggest.stats.lastRowsFrames = o.frames
      if (o.workMs or 0) > HubSuggest.stats.worstKey then HubSuggest.stats.worstKey = o.workMs or 0 end
      o.keyAt = nil
    end
  else
    if o.building or wasText ~= o.resText then paint() end
    measure()
  end
end
function tickOn() if o and o.frame then call(o.frame, "SetScript", "OnUpdate", function() tick() end) o.ticking = true end end
function tickOff() if o and o.frame and o.ticking then call(o.frame, "SetScript", "OnUpdate", nil) o.ticking = false end end

---------------------------------------------------------------------------------------------------------------
-- The drawing
---------------------------------------------------------------------------------------------------------------

-- a line's own key: the pool is keyed by it (the wave-2 rule), and a press acts only on the line it went down on
local function keyOf(l)
  if not isTable(l) then return nil end
  if l.kind == "row" then return "row:" .. tostring(l.group) .. ":" .. tostring(l.id or l.key) end
  if l.kind == "type" then return "type:" .. l.text end
  if l.kind == "head" then return "head:" .. tostring(l.group) .. ":" .. tostring(l.start) end
  if l.kind == "all" then return "all" end
  return "note:" .. tostring(l.text)
end
HubSuggest.keyOf = keyOf

-- A stationary pointer does not get another OnEnter when scrolling reuses a row.
local function itemHover(p)
  local l = p.line
  local id = p.over and p.live and l and l.kind == "row" and l.group == "items" and l.id or nil
  if p.overItem == id then return end
  if p.overItem then pcall(K().tipHide) end
  p.overItem = id
  if not id then return end
  local rows = { { text = l.name or l.text }, { text = l.detail } }
  local qs = NS.QuestSheet
  if not (qs and qs.itemTip and qs.itemTip(p.b, id, rows)) then pcall(K().tipShow, p.b, rows) end
end

local function newLine()
  local Sk, C, Z = K(), K().C, HubSuggest.SIZE
  local b = CreateFrame("Button", nil, o.frame)
  local p = { b = b }
  p.bg = Sk.rect(b, C.hubGold, "BACKGROUND", 0, 0.17)
  p.edge = Sk.rect(b, C.hubGold, "ARTWORK")
  call(p.edge, "SetPoint", "TOPLEFT", b, "TOPLEFT", 0, 0)
  call(p.edge, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(p.edge, "SetWidth", 3)
  call(p.edge, "Hide")
  call(p.bg, "SetAllPoints", b)
  call(p.bg, "Hide")
  p.highlight = Sk.rect(b, C.hubGold, "HIGHLIGHT", 0, 0.13)
  call(p.highlight, "SetAllPoints", b)
  p.icon = b:CreateTexture(nil, "ARTWORK")
  call(p.icon, "SetSize", Z.icon, Z.icon)
  call(p.icon, "SetPoint", "LEFT", b, "LEFT", Z.padX, 0)
  p.name = Sk.text(b, "body", C.hubText)
  p.detail = Sk.text(b, "pgSub", C.hubDim)
  call(p.detail, "SetJustifyH", "RIGHT")
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  -- a press opens exactly what the row showed when the button went down, or nothing (review S14 MF2: a repaint
  -- between the press and the release must never open another thing)
  call(b, "SetScript", "OnMouseDown", function(_, btn)
    p.down = p.live and keyOf(p.line) or nil
    HubSuggest.seen.down = tostring(btn) .. " on " .. tostring(keyOf(p.line)) .. (p.live and "" or " (dead)")
    HubSuggest.seen.up, HubSuggest.seen.click = "none", "none"
  end)
  -- the release (on this row, wherever the pointer is now): once the click has had its turn, a press that opened
  -- nothing and took the keyboard closes the list (review SS1: a press dragged off a row, a right-button press)
  call(b, "SetScript", "OnMouseUp", function(_, btn)
    HubSuggest.seen.up = tostring(btn)
    HubSuggest.afterPress()
  end)
  call(b, "SetScript", "OnClick", function(_, button)
    local down = p.down
    p.down = nil
    if not (down and p.live and p.line and keyOf(p.line) == down) then
      HubSuggest.stats.ignored = (HubSuggest.stats.ignored or 0) + 1
      HubSuggest.seen.click = "ignored (not what went down)"
      HubSuggest.pressEnded()
      return
    end
    HubSuggest.seen.click = "acted on " .. tostring(down)
    if p.line.kind == "row" and p.line.group == "items" and Sk.itemPress(button, p.line.id) then return end
    HubSuggest.press(p.line)
  end)
  local function leave()
    p.over = nil
    itemHover(p)
  end
  call(b, "SetScript", "OnHide", leave)
  call(b, "SetScript", "OnEnter", function()
    if not (p.live and p.line) then return end
    p.over = true
    call(p.bg, "Show")
    itemHover(p)
  end)
  call(b, "SetScript", "OnLeave", function()
    leave()
    if not p.live or (p.line.kind ~= "head" and p.key ~= o.selected) then call(p.bg, "Hide") end
  end)
  o.pool[#o.pool + 1] = p
  return p
end

-- live: the line can be pressed (a row of the text typed now, or the last line). stale rows (an older text's, while
-- the new search runs) are dimmed and dead: they may not match what is typed now, and a press on them could only open
-- something the player no longer asked for.
local function paintLine(p, l, y, w, live)
  local Sk, C, Z = K(), o.palette, HubSuggest.SIZE
  if p.line ~= l and keyOf(p.line) ~= keyOf(l) then p.down = nil end
  p.line, p.key, p.live = l, keyOf(l), live
  local h = heightOf(l)
  local native=C==parchment
  call(p.edge,"SetShown",native and live and p.key==o.selected)
  if native and l.kind=="head" then Sk.fill(p.bg,{.16,.13,.11})
  else Sk.fill(p.bg,C.hubGold,.17) end
  call(p.b, "ClearAllPoints")
  call(p.b, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 1, -y)
  call(p.b, "SetPoint", "TOPRIGHT", o.frame, "TOPRIGHT", o.scrollable and -11 or -1, -y)
  call(p.b, "SetHeight", h)
  call(p.bg, "SetShown", (live and p.key == o.selected) or (l.kind == "type" and o.bar.scope == l.scope))
  call(p.highlight, "SetShown", live)
  call(p.name, "ClearAllPoints")
  Sk.ink(p.detail, C.hubDim)
  call(p.detail, "ClearAllPoints")
  call(p.name, "SetWidth", 0)
  call(p.b, "EnableMouse", live)
  call(p.b, "SetAlpha", (l.kind == "row" and not live) and 0.45 or 1)
  if l.kind == "row" then
    local icon = l.icon
    if l.group == "people" then
      local PD = NS.WikiPlaceData
      local k = PD and isFn(PD.kindOf) and PD.kindOf(l.id)
      icon = (k and Sk.CREATURE_ICON[k.type]) or icon
    end
    call(p.icon, "SetTexture", icon)
    call(p.icon, "SetAlpha", l.grey and 0.45 or 1)
    call(p.icon, "Show")
    Sk.font(p.name, native and "line" or "body", 13)
    if l.grey then Sk.ink(p.name, C.hubFaint)
    elseif l.group == "items" and type(l.quality) == "number" and isFn(Sk.qualityColour) then
      local r, g, b = Sk.qualityColour(l.quality)
      call(p.name, "SetTextColor", r, g, b, 1)
    else Sk.ink(p.name, C.hubText) end
    call(p.name, "SetText", l.text or l.name or "")
    call(p.detail, "SetText", (l.detail or "")..(l.group=="trainers" and l.zone and HubSuggest.SEP..l.zone or ""))
    call(p.detail, "Show")
    call(p.name, "SetPoint", "LEFT", p.icon, "RIGHT", Z.iconGap, 0)
    -- Use room left by a short detail for long names, still reserving space for
    -- both fields. Only client measurements can override the normal name share.
    if type(w) == "number" and w > 0 and isFn(Sk.textWidth) then
      local free = w - (o.scrollable and 12 or 2) - 2 * Z.padX - Z.icon - Z.iconGap - 10
      local cap = floor(free * HubSuggest.NAME_SHARE)
      local okD, dw, source = pcall(Sk.textWidth, p.detail, "body")
      if okD and source == "client" and type(dw) == "number" then cap = max(cap, free - dw - 2) end
      local okW, nw, how = pcall(Sk.textWidth, p.name, "body")
      if okW and how == "client" and type(nw) == "number" and nw > cap then call(p.name, "SetWidth", max(1, cap)) end
    end
    call(p.detail, "SetPoint", "LEFT", p.name, "RIGHT", 10, 0)
    call(p.detail, "SetPoint", "RIGHT", p.b, "RIGHT", -Z.padX, 0)
  elseif l.kind == "head" then
    call(p.icon, "Hide")
    call(p.detail, "Hide")
    call(p.bg, "Show")
    Sk.font(p.name, "pgLabel", 11)
    Sk.ink(p.name, C.hubGold)
    call(p.name, "SetText", (native and l.title or upper(tostring(l.title))) .. "  " .. tostring(l.n) .. (l.start and l.start > 1 and "  (continued)" or ""))
    call(p.detail, "SetText", native and l.group=="quests" and "All quests >" or
      l.scope and (native and ("All "..l.n.." >") or "See all") or "All types")
    call(p.detail, "SetPoint", "RIGHT", p.b, "RIGHT", -Z.padX, 0)
    call(p.detail, "Show")
    call(p.name, "SetPoint", "LEFT", p.b, "LEFT", Z.padX, 0)
    call(p.name, "SetPoint", "RIGHT", p.detail, "LEFT", -8, 0)
  elseif native and l.kind=="all" then
    call(p.icon,"Hide")
    Sk.font(p.name,"pgSub")
    Sk.ink(p.name,C.hubDim)
    call(p.name,"SetText","Up / Down   Move       Enter   Open       Esc   Close")
    call(p.name,"SetPoint","LEFT",p.b,"LEFT",Z.padX,0)
    call(p.detail,"SetText","See all "..o.total.." >")
    call(p.detail,"SetPoint","RIGHT",p.b,"RIGHT",-Z.padX,0)
    Sk.ink(p.detail,C.hubGold)
    call(p.detail,"Show")
    call(p.name,"SetPoint","RIGHT",p.detail,"LEFT",-10,0)
  elseif l.miss then
    -- A search that found nothing (M1-197), as the chosen mock-up draws it and as the results draw it: a gold
    -- heading with air above it, the help in the second-rank colour, what can be pressed in the link colour (the
    -- dark theme's, on both of the list's grounds: the same colour as in the results).
    call(p.icon, "Hide")
    call(p.detail, "Hide")
    local link = (Sk.MIDNIGHT and Sk.MIDNIGHT.pgLink) or C.hubGold
    local text = l.text or ""
    if l.heading then
      Sk.font(p.name, "name", Z.missSize)   -- the mock-up's size for the list's heading (17; 23 in the results)
      Sk.ink(p.name, C.hubGold)
      call(p.name, "SetPoint", "BOTTOMLEFT", p.b, "BOTTOMLEFT", Z.padX + Z.missX, 5)
    else
      Sk.font(p.name, "pgBody")
      if l.action == "alt" then
        Sk.ink(p.name, link)
        text = "|c" .. hex(link) .. tostring(l.name) .. "|r|c" .. hex(C.hubDim) .. HubSuggest.SEP .. tostring(l.count) .. "|r"
      elseif l.action then Sk.ink(p.name, link)
      else Sk.ink(p.name, l.dim and C.hubDim or C.hubText) end
      call(p.name, "SetPoint", "LEFT", p.b, "LEFT", Z.padX + Z.missX, 0)
    end
    call(p.name, "SetText", text)
    call(p.name, "SetPoint", "RIGHT", p.b, "RIGHT", -Z.padX, 0)
  else
    call(p.icon, "Hide")
    call(p.detail, "Hide")
    Sk.font(p.name, (l.kind == "all" or l.title) and "body" or "pgBody")
    local gold = l.action or l.kind == "all" or (l.kind == "type" and o.bar.scope == l.scope)
    Sk.ink(p.name, gold and C.hubGold or (l.dim and C.hubDim or C.hubText))
    call(p.name, "SetText", l.text or "")
    call(p.name, "SetPoint", "LEFT", p.b, "LEFT", Z.padX, 0)
    call(p.name, "SetPoint", "RIGHT", p.b, "RIGHT", -Z.padX, 0)
  end
  call(p.b, "Show")
  if p.over then
    local ok, over = call(p.b, "IsMouseOver")
    if not live or (ok and over == false) then p.over = nil end
    itemHover(p)
  end
  return h
end
HubSuggest.NAME_SHARE = 0.62

-- Slide the left edge back across the map when the field itself extends over the quest log.
-- The map's real rectangle also accounts for a shorter window or a folded shelf.
local function room()
  local Z, W = HubSuggest.SIZE, NS.Window
  local wf = W.frame()
  local R = W.view and W.view.hubRects
  local bounds = R and R.map
  -- On a wiki page the entire body is available, including the map's side and shelf.
  if searchSurface() == "page" and R and R.bar and R.side then
    bounds = { x = R.bar.x, y = R.bar.y + R.bar.h, w = R.bar.w, h = R.side.h }
  end
  local _, bw = call(o.box, "GetWidth")
  local w = o.types and 185 or min(Z.maxW, max(Z.minW, tonumber(bw) or 0))
  o.wide = bounds and bounds.w>=1100
  if not o.types then w=o.wide and 640 or 520 end
  call(o.frame, "ClearAllPoints")
  if bounds and wf then
    local _, bl = call(o.box, "GetLeft")
    local _, wl = call(wf, "GetLeft")
    local left = bl and wl and floor(bl - wl) or bounds.x
    w = min(w, bounds.w)
    local x = max(bounds.x, min(left, bounds.x + bounds.w - w))
    call(o.frame, "SetPoint", "TOPLEFT", wf, "TOPLEFT", x, -bounds.y)
    return min((o.wide and 460 or 380), bounds.h - Z.edge), w, x
  end
  call(o.frame, "SetPoint", "TOPLEFT", o.box, "BOTTOMLEFT", 0, -Z.gap)
  return Z.maxH, w
end

-- Keep the overview balanced even in a short window, then continue each group's remaining rows in order.
-- A run stores only two indices. Seeking to the end never constructs the thousands of rows in between.
HubSuggest.scopes = { people = "Creature", items = "Item", quests = "Quest", zones = "Place", spells = "Spell",
  dungeons = "Instances", bgs = "Battleground", factions = "Faction", classes = "Class", races = "Race", profs = "Profession" }
local function overview(res, roomH)
  local Z, S = HubSuggest.SIZE, SV()
  local cached = o.overview
  if cached and cached.res == res and cached.roomH == roomH and cached.text == o.text then return cached end
  local preview = HubSuggest.fit(HubSuggest.lines(res, o.env, o.text), roomH)
  local runs, seen, tail, total, space = {}, {}, {}, 0, roomH - 2 * Z.pad
  local function append(g, from, n)
    if n <= 0 then return end
    local run = runs[#runs]
    if run and run.g == g then run.n = run.n + n
    else
      runs[#runs + 1] = { g = g, base = total, from = from, n = n }
    end
    total = total + n
  end
  for _, l in ipairs(preview) do
    if l.kind == "row" then
      seen[l.group] = (seen[l.group] or 0) + 1
    elseif l.kind ~= "head" then
      tail[#tail + 1] = l
      space = space - heightOf(l)
    end
  end
  local groups = S.suggestGroups(res, res.groups or HubSuggest.GROUPS)
  for _, g in ipairs(groups) do append(g, 1, seen[g.key] or 0) end
  local initial = total
  for _, g in ipairs(groups) do
    local n = seen[g.key] or 0
    append(g, n + 1, (res.listed[g.key] or 0) - n)
  end
  -- Work backwards to find the last scroll position that still fills the viewport.
  local remaining, last = space, total
  for i = #runs, 1, -1 do
    local n = min(runs[i].n, max(0, floor((remaining - Z.head) / Z.row)), HubSuggest.MAX - total + last)
    last = last - n
    remaining = remaining - Z.head - n * Z.row
    if n < runs[i].n then break end
  end
  -- In the unfiltered view the opening preview always stops after three of each kind.
  if not res.scope and total > initial then last = max(1, last) end
  o.overview = { res = res, roomH = roomH, text = o.text, runs = runs, tail = tail,
    total = total, space = space, last = last, initial = initial }
  return o.overview
end

local function visibleLines(res, roomH)
  local Z, S = HubSuggest.SIZE, SV()
  local m = overview(res, roomH)
  o.offset = min(m.last, max(0, o.offset or 0))
  local out, remaining, at = {}, m.space, o.offset
  local limit = (at == 0 and not res.scope) and m.initial or at + HubSuggest.MAX
  for _, run in ipairs(m.runs) do
    if at < run.base + run.n then
      if remaining < Z.head + Z.row or at >= limit then break end
      local g = run.g.key
      local head = { kind = "head", group = g, n = res.found[g], title = res.scopeLabel or run.g.title,
        start = run.from, scope = not res.scope and (HubSuggest.scopes[g] or
          ({recipes="Item",boards="Profession",bosses="Instances",trainers="NPC",talents="Spell"})[g]) or nil }
      out[#out + 1] = head
      remaining = remaining - Z.head
      while at < run.base + run.n and remaining >= Z.row and at < limit do
        local i = run.from + at - run.base
        local r = S.rowAt(res, g, i)
        if r then
          local l = rowOf(g, r, o.env, res.folded, res.includeSide)
          l.icon, l.pos = l.icon or run.g.icon, at + 1
          out[#out + 1] = l
        end
        remaining, at = remaining - Z.row, at + 1
      end
    end
  end
  for _, l in ipairs(m.tail) do out[#out + 1] = l end
  o.maxOffset, o.total, o.last = m.last, m.total, at
  return out
end

function HubSuggest.scrollTo(offset)
  if not HubSuggest.shown() or not o.scrollable or HubSuggest.view.stale then return end
  local to = min(o.maxOffset, max(0, floor(offset + 0.5)))
  if to == o.offset then return end
  o.offset = to
  paint()
end

local function drawScroll(y, lv)
  local track = o.track
  call(track, "SetShown", o.scrollable)
  if not o.scrollable then return end
  local Z = HubSuggest.SIZE
  local h = y - Z.pad - Z.all
  local thumb = min(h, max(18, floor(h * (o.last - o.offset) / o.total)))
  o.travel = max(1, h - thumb)
  call(track, "SetHeight", h)
  call(track, "SetFrameLevel", (tonumber(lv) or 1) + 2)
  call(o.thumb, "SetSize", 5, thumb)
  call(o.thumb, "ClearAllPoints")
  call(o.thumb, "SetPoint", "TOP", track, "TOP", 0, -floor(o.travel * o.offset / o.maxOffset))
end

function paint()
  if not (o and o.frame) then return end
  local Z = HubSuggest.SIZE
  local res = (o.resText ~= nil) and o.res or nil
  if o.res and o.res.building then res = o.res end
  if NS.CompendiumSearch then res=NS.CompendiumSearch.results(res,true) end
  local lines = {}
  local maxH, w, x = room()
  local Sk = K()
  local page = o.bar.model and o.bar.model.box == "wiki"
  local palette = page and (NS.HubBar and NS.HubBar.palette and NS.HubBar.palette() or Sk.MIDNIGHT) or Sk.C
  palette=parchment
  if o.palette ~= palette then
    o.palette = palette
    Sk.fill(o.bg, page and palette.hubPanel or palette.hubWin)
    Sk.edgeColour(o.edge, page and palette.hubFrame or palette.hubGold)
  end
  o.maxOffset, o.last, o.total = 0, 0, 0
  if o.recents then
    lines=NS.CompendiumSearch.recentLines()
  elseif o.types then
    for _, t in ipairs(NS.SearchKeys.SCOPES) do
      if NS.SearchKeys.scopeAvailable(t.key) then
        lines[#lines + 1] = { kind = "type", text = t.label, scope = t.key }
      end
    end
  elseif res and res.listed and (res.additional or SV().total(res) > 0) then
    lines = visibleLines(res, maxH)
  else
    lines = HubSuggest.fit(HubSuggest.lines(res, o.env, o.text), maxH)
  end
  o.scrollable = o.maxOffset > 0
  local stale = not o.types and not o.recents and o.resText ~= nil and o.resText ~= o.text and not (o.res and o.res.building)
  if o.selected and not stale and (o.types or (res and not res.building)) then
    local keep = false
    for _, l in ipairs(lines) do if keyOf(l) == o.selected then keep = true break end end
    if not keep then o.selected = nil end
  end
  -- the pool keyed by each line's own key: a line kept from the last paint keeps its button
  if not stale and not o.selected and not o.types then
    for _,l in ipairs(lines) do
      if l.kind=="row" or l.action=="alt" then o.selected=keyOf(l) break end
    end
  end
  local byKey, used, free = {}, {}, {}
  for _, p in ipairs(o.pool) do if p.key and p.b then byKey[p.key] = byKey[p.key] or p end end
  local pick = {}
  for i, l in ipairs(lines) do
    local p = byKey[keyOf(l)]
    if p and not used[p] then pick[i] = p used[p] = true end
  end
  for _, p in ipairs(o.pool) do if not used[p] then free[#free + 1] = p end end
  local y = Z.pad
  local okL, lv = call(o.frame, "GetFrameLevel")
  for i, l in ipairs(lines) do
    local p = pick[i]
    if not p then p = table.remove(free, 1) or newLine() end
    local live = l.kind == "type" or l.kind == "all" or ((l.action or l.kind == "row" or l.kind == "head") and not stale)
    y = y + paintLine(p, l, y, o.scrollable and w - 10 or w, live)
    -- each row a level above the list's own (the popup rule)
    if okL and type(lv) == "number" then call(p.b, "SetFrameLevel", lv + 1) end
    used[p] = true
  end
  for _, p in ipairs(free) do
    if not used[p] then p.line, p.key, p.live, p.down = nil, nil, false, nil call(p.b, "Hide") end
  end
  call(o.frame, "SetHeight", y + Z.pad)
  if w then call(o.frame, "SetWidth", w) end
  local v = HubSuggest.view
  v.lines, v.text, v.height, v.width = lines, o.text, y + Z.pad, w
  drawScroll(y, lv)
  v.offset, v.last, v.total = o.offset or 0, o.last, o.total
  v.stale, v.x, v.selected = stale, x, o.selected
  v.paints = v.paints + 1
end

-- Refit an open popup on a resize without restarting the search or touching the edit box.
function HubSuggest.layout()
  if HubSuggest.shown() then paint() end
end

-- the shown button of a line (tests): the pool entry whose line is l (by key)
function HubSuggest.buttonOf(l)
  if not (o and o.pool) then return nil end
  local k = keyOf(l)
  for _, p in ipairs(o.pool) do if p.key == k and p.line then return p.b, p end end
  return nil
end

local function build()
  local Sk, C, Z = K(), K().C, HubSuggest.SIZE
  local W = NS.Window
  local parent = (isTable(W) and isFn(W.frame) and W.frame()) or UIParent
  local f = CreateFrame("Frame", nil, parent)
  o.frame = f
  o.pool = {}
  call(f, "Hide")
  call(f, "SetSize", Z.minW, 60)
  call(f, "EnableMouse", true)                      -- a click on the list's own ground is not "outside"
  -- a press on the ground (or on a dimmed row, which takes no mouse) ends here: the box lost the keyboard to it
  call(f, "SetScript", "OnMouseUp", function() HubSuggest.pressEnded() end)
  o.bg = Sk.rect(f, C.hubWin, "BACKGROUND")
  call(o.bg, "SetAllPoints", f)
  o.edge = Sk.edge(f, C.hubGold)
  call(f, "EnableMouseWheel", true)
  call(f, "SetScript", "OnMouseWheel", function(_, delta)
    HubSuggest.scrollTo((o.offset or 0) - (tonumber(delta) or 0) * 2)
  end)
  local track = CreateFrame("Button", nil, f)
  o.track = track
  call(track, "EnableMouse", true)
  call(track, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -1, -Z.pad)
  call(track, "SetWidth", 10)
  call(Sk.rect(track, C.hubTrack, "BACKGROUND"), "SetAllPoints", track)
  call(Sk.rect(track, C.hubGold, "HIGHLIGHT", 0, 0.18), "SetAllPoints", track)
  o.thumb = Sk.rect(track, C.hubGold, "ARTWORK")
  local function follow()
    if not (o.scrollable and HubSuggest.shown()) then return end
    local cursor = rawget(_G, "GetCursorPosition")
    if not isFn(cursor) then return end
    local ok, _, y = pcall(cursor)
    local _, top = call(track, "GetTop")
    local _, scale = call(track, "GetEffectiveScale")
    if not (ok and tonumber(y) and tonumber(top) and tonumber(scale) and scale > 0) then return end
    local _, th = call(o.thumb, "GetHeight")
    local pos = top - y / scale
    if not o.grab then
      local start = o.travel * o.offset / o.maxOffset
      local within = pos - start
      o.grab = within >= 0 and within <= (th or 0) and within or (th or 0) / 2
    end
    HubSuggest.scrollTo((pos - o.grab) * o.maxOffset / o.travel)
  end
  call(track, "SetScript", "OnMouseDown", function()
    o.lostOnPress = nil
    follow()
    call(track, "SetScript", "OnUpdate", follow)
  end)
  local function stop() o.grab = nil call(track, "SetScript", "OnUpdate", nil) end
  call(track, "SetScript", "OnMouseUp", stop)
  call(track, "SetScript", "OnHide", stop)
  -- under the box, its left edge on the box's (hub-a-spec.md part 5: 4 px gap)
  call(f, "SetPoint", "TOPLEFT", o.box, "BOTTOMLEFT", 0, -Z.gap)
end

-- THE WINDOW'S SEAM (review S11 must-fix 4; notes/hub.md 3.3.3): NS.Window.liftSearchBox(box, on), the bar's search
-- box kept above the catcher while the list shows, following Win.restrata (the window's own state: W.view.boxLifted).
-- No strata is set here.
HubSuggest.LIFT = "liftSearchBox"
function HubSuggest.hasSeam()
  local W = NS.Window
  return isTable(W) and isFn(W[HubSuggest.LIFT]) or false
end
local function lift(on)
  local W = NS.Window
  local fn = isTable(W) and W[HubSuggest.LIFT] or nil
  if not (isFn(fn) and o and o.box) then return false end
  local ok, err = pcall(fn, o.box, on == true)
  if not ok then caught("the window's seam for the search box", err) return false end
  HubSuggest.view.lifted = on == true
  return true
end
HubSuggest.lift = lift

-- the list's own close (any way the window closes it): the work stops; a click on the box itself opens it again
local function onClose(why)
  HubSuggest.stats.closes[tostring(why)] = (HubSuggest.stats.closes[tostring(why)] or 0) + 1
  HubSuggest.view.shown = false
  o.lostOnPress, o.types, o.selected, HubSuggest.view.selected = nil, nil, nil, nil
  o.overview, o.results, o.recents = nil, nil, nil
  tickOff()
  -- the fallback for a window without the seam (the box under the catcher): a click on the box closes the list as
  -- "outside"; the pointer over the box opens it again. With the seam the box is above the catcher and a click on it
  -- is never "outside": the box's own OnMouseDown (boxPressed) opens a closed list instead.
  if why == "outside" and not HubSuggest.hasSeam() and boxFocused() and o.text and o.reopen ~= false then
    local okM, over = call(o.box, "IsMouseOver")
    if okM and over == true then
      HubSuggest.stats.reopened = HubSuggest.stats.reopened + 1
      showList()                                       -- queued by the window: opened once this close is over
      return                                           -- (the box stays lifted: the list comes straight back)
    end
  end
  lift(false)
  o.job, o.building, o.fix = nil, false, nil
end

function showList()
  local W = NS.Window
  if not (isTable(W) and isFn(W.popup)) then return false end
  local cur = isFn(W.popupShown) and W.popupShown() or nil
  local ok, why = W.popup(o.frame, onClose, "suggest")
  if ok then
    HubSuggest.view.shown = true
    if why ~= "queued" then lift(true) end
    if cur ~= o.frame then paint() end
    if not settled() then tickOn() end
  end
  return ok, why
end

-- the box's focus and the state's news close the list (once per box: the hooks stay with the box)
local function attach()
  local B = NS.HubBar
  local bar = isTable(B) and isFn(B.built) and B.built() or nil
  local box = isTable(bar) and bar.box or nil
  if not box then return false end
  o = o or {}
  if o.box == box then return true end
  o.box, o.bar = box, bar
  if not o.frame then build() else call(o.frame, "ClearAllPoints") call(o.frame, "SetPoint", "TOPLEFT", box, "BOTTOMLEFT", 0, -HubSuggest.SIZE.gap) end
  if isFn(box.HookScript) then
    pcall(box.HookScript, box, "OnEditFocusLost", function() HubSuggest.focusLost() end)
    -- The box's own Escape releases focus first. A mouse button held over the list can defer its dismissal
    -- until mouse-up (focusLost). Escape cancels that press too.
    pcall(box.HookScript, box, "OnEscapePressed", function()
      if HubSuggest.shown() then HubSuggest.close("escape") end
    end)
    pcall(box.HookScript, box, "OnEditFocusGained", function() if o then o.lostOnPress = nil end end)
    pcall(box.HookScript, box, "OnMouseDown", function() HubSuggest.boxPressed() end)
  end
  local h = hubHost()
  local st = isTable(h) and h.state or nil
  if isTable(st) and isFn(st.listen) and not o.listening then
    o.listening = true
    st:listen(function(sc) if isTable(sc) and (sc.map or sc.view) and HubSuggest.shown() then HubSuggest.close("zone") end end)
  end
  return true
end
HubSuggest.attach = attach

---------------------------------------------------------------------------------------------------------------
-- The calls
---------------------------------------------------------------------------------------------------------------

function HubSuggest.frame() return o and o.frame or nil end
function HubSuggest.built() return o end

function HubSuggest.shown()
  if not (o and o.frame) then return false end
  local W = NS.Window
  return isTable(W) and isFn(W.popupShown) and W.popupShown() == o.frame or false
end

function HubSuggest.close(why)
  if not (o and o.frame) then return false end
  o.reopen = false
  o.lostOnPress = nil
  local W = NS.Window
  local done = false
  if HubSuggest.shown() then done = W.popupClose(o.frame, why or "asked") end
  o.reopen = nil
  tickOff()
  o.job, o.building, o.fix = nil, false, nil
  dropShort()
  HubSuggest.view.shown = false
  return done
end

-- The menu and suggestions share a single popup. Neither claims keyboard focus.
function HubSuggest.toggleTypes()
  if not attach() then return end
  local was = o.types
  if not was and not o.bar.scope then
    o.grouped = { text = o.text, offset = o.offset, selected = o.selected }
  end
  HubSuggest.close("type selector")
  if was then return end
  o.types = true
  showList()
end

function HubSuggest.arrow(key)
  if not HubSuggest.shown() or not boxFocused() or (key ~= "UP" and key ~= "DOWN") then return end
  local choices, at, lastRow = {}, nil, nil
  for _, l in ipairs(HubSuggest.view.lines) do
    if l.kind == "type" or l.kind == "all" or ((l.action or l.kind == "row") and not HubSuggest.view.stale) then
      choices[#choices + 1] = keyOf(l)
      if l.kind == "row" then lastRow = #choices end
      if keyOf(l) == o.selected then at = #choices end
    end
  end
  if #choices == 0 then return end
  local delta = key == "DOWN" and 1 or -1
  if o.scrollable and not HubSuggest.view.stale then
    local target
    if at == #choices then
      if delta == 1 then HubSuggest.scrollTo(0) target = 1
      else HubSuggest.scrollTo(o.maxOffset) target = o.total end
    elseif at and delta == 1 and at == lastRow and o.last < o.total then
      target = o.last + 1
      HubSuggest.scrollTo(o.offset + 1)
      if o.last < target then HubSuggest.scrollTo(target - 1) end
    elseif at == 1 and delta == -1 and o.offset > 0 then
      target = o.offset
      HubSuggest.scrollTo(o.offset - 1)
    end
    if target then
      for _, l in ipairs(HubSuggest.view.lines) do
        if l.pos == target then o.selected = keyOf(l) paint() return end
      end
    end
  end
  at = at or (delta == 1 and 0 or #choices + 1)
  o.selected = choices[(at - 1 + delta) % #choices + 1]
  paint()
end

-- No explicit keyboard selection means Enter always goes to full results.
function HubSuggest.choose()
  if not (HubSuggest.shown() and boxFocused() and o.selected) then return false end
  for _, l in ipairs(HubSuggest.view.lines) do
    if keyOf(l) == o.selected and (l.kind == "type" or l.kind == "all" or ((l.action or l.kind == "row") and not HubSuggest.view.stale)) then
      HubSuggest.press(l)
      return true
    end
  end
  return false
end

-- A click into the box (its own OnMouseDown, hooked): with 3 letters or more and no list shown, the list opens again
-- (hub-a-spec.md part 5). Nothing here takes the keyboard: the click itself gives the box the focus (the game's).
-- Only with the window's seam (without it the box is under the catcher and the close above does the same).
-- Reopen on an explicit click only. Ordinary arrows on the results
-- page still navigate the full list.
function HubSuggest.fromResults()
  if not attach() then return end
  o.results, o.offset, o.selected = true, 0, nil
  if not HubSuggest.boxPressed() then o.results = nil end
end

function HubSuggest.boxPressed()
  if not o and not attach() then return false end
  if o and o.types then HubSuggest.close("edit") end
  if not (o and o.box and o.frame) or HubSuggest.shown() or not HubSuggest.hasSeam() then return false end
  if not searchSurface() then return false end
  local okT, t = call(o.box, "GetText")
  local clean = trim(okT and t or "")
  if clean=="" and NS.CompendiumSearch.hasRecents() then
    o.text,o.recents,o.selected,o.res,o.resText="",true,nil,nil,nil
    return showList()
  end
  local S = SV()
  if not S then return false end
  local folded = isFn(S.fold) and S.fold(clean) or lower(clean)
  local minimum = 2
  if #folded < minimum and not shortOpens(S, clean) then return false end
  o.text = clean
  if o.res and o.res.short and o.resText ~= clean then o.res, o.resText = nil, nil end
  -- a place's short name: looked for out of sight; the list opens by itself once there is a place to offer
  if #folded < minimum and shortName(S, clean) then
    o.res, o.resText = nil, nil
    return startSearch(clean) == "short"
  end
  if o.resText ~= clean or not settled() or not sameContext() then
    o.keyAt, o.frames, o.workMs = clock(), 0, 0
    startSearch(clean)
  end
  local ok = showList()
  if ok then HubSuggest.stats.reopened = HubSuggest.stats.reopened + 1 end
  return ok and true or false
end

-- The box lost the keyboard. Seen in game 2026-12-14: "clicking on an item from this search does nothing". The cause
-- found in the code (the client's part ASSUMED, not yet confirmed in game): the press on a row takes the keyboard from
-- the box on the way DOWN (the client's own act on a press elsewhere), and closing the list here
-- hid the row before the button came up, so its OnClick never fired. A loss while a mouse button is held over the
-- list is that press: the list stays until the press ends (a row's click closes it as it opens its thing; a press that
-- opens nothing closes it then, the box no longer having the keyboard). Any other loss (Enter, Escape, a click
-- elsewhere) closes it at once, as before.
HubSuggest.seen = { down = "none", up = "none", click = "none", lost = "none" }
local function held()
  local down = rawget(_G, "IsMouseButtonDown")
  if not isFn(down) then return false, "no IsMouseButtonDown" end
  for _, a in ipairs({ false, "LeftButton", "RightButton" }) do
    local okD, h
    if a then okD, h = pcall(down, a) else okD, h = pcall(down) end
    if okD and h then return true, "held" end
  end
  return false, "not held"
end
local function pressOnList()
  if not (o and o.frame and HubSuggest.shown()) then return false, "list not shown" end
  local okO, over = call(o.frame, "IsMouseOver")
  if not (okO and over == true) then return false, "pointer not over the list" end
  return held()
end
HubSuggest.pressOnList = pressOnList
function HubSuggest.focusLost()
  local yes, why = pressOnList()
  HubSuggest.seen.lost = yes and "on a press over the list: kept open" or ("closed (" .. tostring(why) .. ")")
  if yes then
    o.lostOnPress = true
    HubSuggest.stats.lostOnPress = (HubSuggest.stats.lostOnPress or 0) + 1
    return
  end
  HubSuggest.close("focus")
end
-- a press on the list that opened nothing ended: the keyboard went with it, so the list goes too
local function pressEnded()
  if o and o.lostOnPress and not boxFocused() then o.lostOnPress = nil HubSuggest.close("focus") end
end
HubSuggest.pressEnded = pressEnded
-- a row's release: pressEnded once the click has had its turn (the next frame; the game runs OnClick after
-- OnMouseUp). Without a timer, the list's next OnUpdate does it; the list is never left open with nothing to close it.
function HubSuggest.afterPress()
  if not (o and o.lostOnPress) then return end
  local CT = rawget(_G, "C_Timer")
  if isTable(CT) and isFn(CT.After) and pcall(CT.After, 0, pressEnded) then return end
  o.endOnTick = true
  tickOn()
end

-- What the box holds now (NS.HubBar.onText): typed by the player -> the list follows; set by the addon -> nothing
function HubSuggest.onText(text, user)
  if user ~= true then return end
  if o then o.recents=nil end
  if o and o.types then HubSuggest.close("typing") end
  dropShort()                      -- a short name being looked for is of the text before this key
  if not searchSurface() then if o then HubSuggest.close("another view") end return end
  if not attach() then return end
  if not boxFocused() then return end
  local t0 = clock()
  HubSuggest.stats.keys = HubSuggest.stats.keys + 1
  local S = SV()
  local clean = trim(text)
  local folded = (S and isFn(S.fold)) and S.fold(clean) or lower(clean)
  local minLetters = 2
  local tooShort = not S or (#folded < minLetters and not shortOpens(S, clean))
  if clean == o.text and ((HubSuggest.shown() and sameContext()) or tooShort) then return end
  local changed = o.text ~= clean
  if changed then o.selected=nil end
  if changed then o.offset, o.grouped, o.overview = 0, nil, nil end
  o.text = clean
  -- what was said of a text too short to search says nothing of any other text: never kept up over the next one
  -- (the three-letter search then shows "Searching ..." as ever; review R2-2)
  if o.res and o.res.short and o.resText ~= clean then o.res, o.resText = nil, nil end
  if tooShort then
    HubSuggest.close("short")
    o.res, o.resText = nil, nil
    return
  end
  -- a place's short name: the list is shut, and stays shut while the player goes on typing. It is looked for once
  -- the typing has paused (shortPause) and the list opens by itself when there is a place to offer.
  if #folded < minLetters and shortName(S, clean) then
    if changed and HubSuggest.shown() then HubSuggest.close("short") end
    shortPause(clean)
    return
  end
  o.keyAt, o.frames, o.workMs = t0, 0, 0
  startSearch(clean)
  if not HubSuggest.shown() then showList() else paint() end
  if HubSuggest.shown() and not settled() then tickOn() end
  if settled() and o.keyAt then
    HubSuggest.stats.lastRowsMs, HubSuggest.stats.lastRowsFrames = 0, 0
    o.keyAt = nil
  end
  local ms = clock() - t0
  if o.keyAt then o.workMs = (o.workMs or 0) + ms end            -- the key's own handler counts in its time
  if ms > HubSuggest.stats.worstSlice then HubSuggest.stats.worstSlice = ms end
end

-- Game's handlers run first. Refresh a visible list only when its character, log or zone actually changed.
-- A closed list stays closed. Reopening it checks the same key, even when the text has not changed.
if isFn(NS.on) then
  local function refresh()
    NS.CompendiumSearch.refreshVisibility()
    if not HubSuggest.shown() or o.types or sameContext() then return end
    -- Settings may have returned to the list without giving the box focus.
    startSearch(o.text)
    paint()
    if not settled() then tickOn() end
  end
  if NS.WorldMap and isFn(NS.WorldMap.listen) then
    NS.WorldMap.listen(function(why) if why == "settings" then refresh() end end)
  end
  for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
      "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
    pcall(NS.on, event, refresh)
  end
end

-- Read the map in view. A continent can still have the last zone's shelf under it.
-- A result's zone label only names one of possibly several zones the creature inhabits.
local function pickLocal(h, id)
  local H, P, D, shelf = NS.Hub, NS.HubPicks, NS.HubShelfData, NS.HubShelf
  if not (isTable(P) and isFn(P.mapNow) and isFn(P.of) and isTable(D) and isFn(D.creatureAt)
    and isTable(shelf) and isFn(shelf.pickCreature) and isFn(H.slots) and H.slots().sidePage) then return false end
  local zone, art = P.mapNow()
  local row = zone and not art and D.creatureAt(id, zone)
  if not row or P.of(row, zone).total == 0 then return false end
  return shelf.pickCreature(h and h.state, row)
end

-- A quest, local creature or ability opens beside the map. Book results open full pages.
-- The last line does what Enter does. The player's press releases the keyboard first.
-- Remember the row before closing the popup. A map or page visit owns
-- only these scalar values, and can reopen the list without taking focus.
function HubSuggest.bookmark()
  if not o then return end
  if o.leaving then return o.leaving end
  if HubSuggest.shown() and not o.types and settled() and not HubSuggest.view.stale then
    return { text = o.text, scope = o.bar.scope, selected = o.selected, offset = o.offset, grouped = o.grouped }
  end
end

function HubSuggest.returnTo(origin)
  if not (o and origin) then return end
  -- origin.draft (M1-197): the list was open over the results, on other words than theirs; it opens there again
  if origin.draft then o.results = true end
  local ok, typed = false, nil
  if searchSurface() then ok, typed = call(o.box, "GetText") end
  if not ok or trim(typed) ~= origin.text then
    if origin.draft then o.results = nil end
    return
  end
  if o.bar.scope ~= origin.scope then NS.HubBar.setScope(origin.scope) o.resText = nil end
  o.selected, o.offset, o.grouped = origin.selected, origin.offset, origin.grouped
  if not HubSuggest.boxPressed() and origin.draft then o.results = nil end
end

local function openResults(text, scope)
  local state = NS.CompendiumSearch.current()
  return NS.CompendiumSearch.open(text, scope, {
    fromMap = NS.Hub.where() == "hub" or state and state.fromMap,
    includeSide = o.bar.includeSide, filters = o.bar.filters })
end

function HubSuggest.press(l)
  if not (isTable(l) and o) then return false end
  if (l.kind=="all" or l.kind=="head" or l.action=="recent" or l.action=="clearRecent") then
    local text,scope=l.query or o.text,o.bar.scope
    if l.kind=="head" then scope=l.group=="quests" and "Quest" or l.scope end
    if l.action=="recent" then scope=l.recentScope end
    o.leaving=HubSuggest.bookmark()
    HubSuggest.close("all results")
    call(o.box,"ClearFocus")
    local result
    if l.action=="clearRecent" then NS.CompendiumSearch.clearRecent() result=true
    else result=openResults(text,scope) end
    o.leaving=nil
    return result
  end
  HubSuggest.stats.presses = HubSuggest.stats.presses + 1
  local S, H = SV(), NS.Hub
  if l.action == "side" then
    o.lostOnPress = nil   -- the click changed this list, so pressEnded must keep it open
    o.bar.includeSide = not o.bar.includeSide or nil
    o.res, o.resText, o.selected, o.offset = nil, nil, nil, 0
    startSearch(o.text)
    paint()
    if not settled() then tickOn() end
    return true
  elseif l.action == "list.notInGame" then
    HubSuggest.close("settings")
    return NS.Settings.open(l.action, HubSuggest.boxPressed)
  elseif l.action == "alt" or l.action == "typed.clear" then
    -- A name offered after a miss (or the words without the typed filters): its full results, as the last line
    -- opens them. The list's place is remembered first, so Back returns to the words typed (M1-197).
    o.leaving = HubSuggest.bookmark()
    if o.leaving and searchSurface() == "results" then o.leaving.draft = true end
    HubSuggest.close("another name")
    call(o.box, "ClearFocus")
    local ok, done = pcall(openResults, l.query, o.bar.scope)
    o.leaving = nil
    if not ok then caught("the suggestions' other name", done) return false end
    HubSuggest.view.pressed = "alt " .. tostring(l.query)
    return done == true
  elseif l.action == "filters.clear" then
    -- the menus back to all: the results' zone and level (when the list is open over them), then All types
    o.lostOnPress = nil
    if o.results and o.bar.filters then NS.HubBar.filterResults(nil) end
    if o.bar.scope then return HubSuggest.press({ kind = "type" }) end
    o.res, o.resText, o.selected, o.offset = nil, nil, nil, 0
    startSearch(o.text)
    paint()
    if not settled() then tickOn() end
    return true
  end
  if l.kind == "type" or l.kind == "head" then
    if l.kind == "head" and not o.bar.scope then
      o.grouped = { text = o.text, offset = o.offset, selected = o.selected }
    end
    HubSuggest.close("type chosen")
    local back = not l.scope and o.grouped and o.grouped.text == o.text and o.grouped
    o.offset = back and back.offset or 0
    o.selected = back and back.selected or nil
    local applied=NS.HubBar.setScope(l.scope)
    o.res, o.resText = nil, nil
    if not applied then HubSuggest.boxPressed() end
    return true
  end
  if l.kind == "all" then
    local fn = o.box and isFn(o.box.GetScript) and o.box:GetScript("OnEnterPressed") or nil
    o.leaving = HubSuggest.bookmark()
    HubSuggest.close("all results")
    if isFn(fn) then
      local ok, err = pcall(fn, o.box)
      if not ok then caught("the suggestions' last line", err) end
    end
    o.leaving = nil
    HubSuggest.view.pressed = "all"
    return true
  end
  if l.kind ~= "row" then return false end
  local origin = HubSuggest.bookmark()
  local fromResults = o.results
  if origin then origin.selected = keyOf(l) end
  HubSuggest.close("pressed")
  local function page(...)
    o.leaving = origin
    local opened = H.go(...)
    o.leaving = nil
    return opened
  end
  call(o.box, "ClearFocus")
  local h = hubHost()
  local done = false
  local surface = fromResults and "page" or searchSurface()
  if surface=="hub" and l.group=="quests" then
    local st=h and h.state
    if st and isFn(st.openQuest) then done=pcall(st.openQuest,st,l.id) end
  elseif l.destination and not (surface=="hub" and (l.group=="spells" or l.group=="people")) then
    local d=l.destination
    NS.CompendiumSearch.remember(o.text,o.bar.scope)
    done = page(d.kind,d.id,d.variant)==true
  elseif l.group == "quests" and surface ~= "page" then
    local st = isTable(h) and h.state or nil
    if isTable(st) and isFn(st.openQuest) then done = pcall(st.openQuest, st, l.id) end
  elseif l.group == "spells" then
    if not NS.WikiClassData.ability(l.id) then return false end
    if surface == "page" then
      done = page("spell", l.id, tostring(l.id)) == true
    elseif surface == "hub" then
      local st = h and h.state
      if st and st.open then st:back() end
      local origin = { text = o.text, scope = o.bar.scope, selected = keyOf(l), offset = o.offset }
      H.select({ kind = "spell", id = l.id, name = l.name, variant = tostring(l.id), origin = origin })
      done = true
    end
  elseif l.group == "people" or l.group == "items" or l.group == "quests" then
    local kind = S and S.WIKI_KIND and S.WIKI_KIND[l.group]
    if l.group == "people" and surface == "hub" then
      done = pickLocal(h, l.id)
      if not done and isTable(H) and isFn(H.selected) and isFn(H.select) then
        local old = H.selected()
        if old and old.kind == "creature" then H.select(nil) end
      end
    end
    if not done and kind and S.hasWiki(l.group) and isTable(H) and isFn(H.go) then
      if l.destination then NS.CompendiumSearch.remember(o.text, o.bar.scope) end
      done = page(kind, l.id) == true
    end
  elseif l.page and S.pageAvailable(l.group, l.id) then
    done = page(S.WIKI_KIND_WIDE[l.group], l.id) == true
  elseif l.group == "zones" or l.group == "dungeons" or l.group == "bgs" then
    local kind, id
    if S and isFn(S.zonePage) then kind, id = S.zonePage(l.key) end
    if kind and isTable(H) and isFn(H.go) then done = page(kind, id) == true end
    if not done and isTable(h) and isFn(h.openZone) then done = h.openZone(l.key) == true end
  end
  HubSuggest.view.pressed = tostring(l.group) .. " " .. tostring(l.id or l.key)
  return done
end

-- What the owner can read in game if a click on a row still does nothing (plain text, reads only): the list shown,
-- the box's keyboard, the rows live, and what the last press met (down, up, click, the keyboard lost).
function HubSuggest.debug()
  local s, v, n = HubSuggest.stats, HubSuggest.seen, 0
  local live, rows = 0, 0
  if o and o.pool then
    for _, p in ipairs(o.pool) do
      if p.line and p.line.kind == "row" then rows = rows + 1 if p.live then live = live + 1 end end
    end
  end
  local okH = held()
  n = rawget(_G, "IsMouseButtonDown") and "yes" or "NO"
  return ("suggestions: list shown %s, box has the keyboard %s, rows live %d of %d; last press: down %s, up %s, click %s;"
    .. " keyboard lost: %s; kept open on a press %d, presses acted %d, ignored %d, closed by focus %d;"
    .. " IsMouseButtonDown there %s (held now %s)")
    :format(HubSuggest.shown() and "YES" or "no", boxFocused() and "YES" or "no", live, rows, v.down, v.up, v.click,
      v.lost, s.lostOnPress or 0, s.presses or 0, s.ignored or 0, s.closes.focus or 0, n, okH and "yes" or "no")
end

-- tests and pictures: the search stepped to its end now (n steps at most), then painted
function HubSuggest.settle(n)
  if not o then return false end
  local guard = 0
  while not settled() and guard < (n or 100000) do work() guard = guard + 1 end
  if settled() then tickOff() o.keyAt = nil end
  if HubSuggest.shown() then paint() end
  return settled()
end

---------------------------------------------------------------------------------------------------------------
-- What is typed in the hub's box comes here (registered at load: it only stores the function; the box exists only
-- while the hub is on)
---------------------------------------------------------------------------------------------------------------

do
  local B = NS.HubBar
  if isTable(B) and isFn(B.onText) then
    B.onText(function(text, user) HubSuggest.onText(text, user) end)
  end
  -- (M1-236) the small face taken late: an open list's names were cut by the fall back's widths (paintLine measures
  -- them). The list is a popup, not painted by the window's full paint: it paints itself again, LAST, after the
  -- window has painted (its place and width come from the search box and the window's rectangles). Shut: nothing.
  local Sk = K()
  if isTable(Sk) and isFn(Sk.onSmallFace) then
    Sk.onSmallFace(function() HubSuggest.layout() end, true)
  end
end
