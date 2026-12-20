-- Kobold's Candle: the wiki menu (ticket M1-096, 2026-12-15; notes/wiki-menu.md). DRAWING, with its small logic part
-- at the top (no game call there). NOT SEEN IN GAME.
--
-- The owner, in game on 2026-12-14: "right click open wiki page on mobs/npc. Can also add a keybind (unset
-- originally) and a small spot in the corner on an item to open up its wiki. Copy Name of an item can be there as
-- well".
--
--   * ONE small menu for a subject { kind = "creature" | "npc" | "item" | "object" | "quest", id, name }: a dim line
--     with the name, then two rows, "Open wiki page" (greyed, "no page for this", when our data has no page for it)
--     and "Copy name". A popup of the window's catcher (NS.Window.popup), each row its own box a level above the
--     popup's with a HIGHLIGHT texture; it closes on a click outside, on Escape, and when a row is pressed. It opens
--     at the mouse (GetCursorPosition, probed), else under the control pressed, else in the window's middle. It is
--     opened only by a press on a control of our window, so the window is always shown (Win.popup refuses
--     otherwise: then nothing opens and the press is said in WikiMenu.log).
--   * "Open wiki page": NS.Hub.go(page kind, id), the one way pages are opened with the hub on and off (notes/hub.md).
--   * "Copy name": a small box with the name in an edit box, selected. THE ONE EDIT BOX OF OURS THAT TAKES THE
--     KEYBOARD WITHOUT A CLICK IN IT: the player asked for it by pressing "Copy name" (the typing rule: a box takes the
--     keyboard only when the player's own press asks for it). Read only (a key typed puts the name back, selected);
--     the keyboard goes back on Escape, Enter, a click outside, and whenever the box closes (its popup's onClose). An
--     addon cannot write the clipboard: the player presses the game's copy key (Ctrl+C), as /candle copy asks.
--   * The corner spot (WikiMenu.spot): a small "i" (Skin.resolve("wiki:spot")) at an item icon's corner of our rows,
--     shown while the pointer is on the row; its click opens the same menu.
--   * The key (Bindings.xml KOBOLDSCANDLE_WIKI, unset; KoboldsCandle_WikiUnderMouse in Keys.lua): WikiMenu.underMouse
--     opens the page of what is under the mouse, no menu: a frame of ours carrying a subject (WikiMenu.tag), else
--     the game's tooltip (GetItem, GetUnit and the unit's GUID), else UnitGUID("mouseover"); else one quiet chat line.
--     Only getters of the game's are called; nothing is written on the tooltip or any Blizzard table.
-- Nothing here acts on the game: it opens pages of ours and shows a name to copy (noauto_test, actions_mock).
--
--   WikiMenu.subject(kind, id [, name]) -> subject | nil            a subject, normalised
--   WikiMenu.subjectOfRow(tabKey, row) -> subject | nil              a shelf row (notes/hub.md's row) as a subject
--   WikiMenu.pageOf(subject) -> pageKind, id | nil                    the page kind of ours (an object has none)
--   WikiMenu.hasPage(subject) -> bool, name                           our data has a page for it (its name)
--   WikiMenu.nameOf(subject) -> name | nil                            the name to copy
--   WikiMenu.guidOf(guid) -> kind, id | nil                           "Creature-0-...-3143-..." -> "creature", 3143
--   WikiMenu.itemOfLink(link) -> id | nil                             "|Hitem:2589:..." -> 2589
--   WikiMenu.open(subject [, anchor]) -> ok, why                      the menu
--   WikiMenu.openForRow(tabKey, row [, anchor]) -> ok, why            the same for a shelf row
--   WikiMenu.press(key) -> ok, why                                   a row of the open menu ("open" | "copy")
--   WikiMenu.openPage(subject) -> ok, why                            the page, no menu
--   WikiMenu.copy(subject [, at]) -> ok, why                         the copy box
--   WikiMenu.closeCopy([why]) / WikiMenu.close([why])
--   WikiMenu.tag(frame, fn) / WikiMenu.tagOf(frame) -> fn            a frame of ours carrying a subject (for the key)
--   WikiMenu.spot(row, icon, fn [, size, outX, outY]) -> spot        the corner spot on an item row of ours
--   WikiMenu.underMouse() -> ok, what / WikiMenu.subjectUnderMouse() -> subject, how
--   WikiMenu.view(), WikiMenu.log, WikiMenu.probes, WikiMenu.WORDS, WikiMenu.SIZE

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WM = NS.WikiMenu or {}
NS.WikiMenu = WM

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end
local function guard(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then caught(where, err) end
  return ok, err
end
local function say(text) if isFn(NS.print) then pcall(NS.print, text) end end

WM.WORDS = {
  open = "Open wiki page", copy = "Copy name", noPage = "no page for this",
  copyHint = "Ctrl+C copies it. Escape closes.",
  nothing = "Nothing under the mouse that Candle has a page for.",
  noPageFor = "Candle has no page for ",
  spotTip = "Its wiki page, or copy its name",
  rightHint = "Right-click: its wiki page, or copy its name",
}
-- row: a row's height; head: the name line's; padX: a row's text inset; gap: between a label and its note; minW / maxW:
-- the menu's width bounds (the width is the client's measure of the texts, never an estimate: a long name is cut by
-- the game in the head line); spot: the corner spot's side; copyW / boxH: the copy box
-- spot: 9, hung out of the icon's far corner by spotOutX to the right (short of the name) and spotOutY down (inside the
-- row: an 18 px icon in a 22 px row leaves 2): 4 x 7 px of it on the icon, about 9% of an 18 px icon (review M2)
WM.SIZE = { row = 22, head = 20, padX = 10, padY = 4, gap = 8, minW = 150, maxW = 320, spot = 9, spotOutX = 5, spotOutY = 2, spotFont = 8,
  copyW = 260, boxH = 22, copyPad = 8 }
WM.KINDS = { creature = "creature", npc = "creature", item = "item", quest = "quest" }   -- subject kind -> page kind
WM.log = { opens = 0, refused = 0, pages = 0, noPage = 0, copies = 0, keys = 0, nothing = 0, last = "none yet" }
WM.probes = {}            -- what the last key press read (focus, tooltip, unit), for the checklist

---------------------------------------------------------------------------------------------------------------
-- Logic (no game call)
---------------------------------------------------------------------------------------------------------------

local SUBJECT_KINDS = { creature = true, npc = true, item = true, object = true, quest = true }

function WM.subject(kind, id, name)
  if not SUBJECT_KINDS[kind] then return nil end
  id = tonumber(id)
  if not id or id <= 0 then return nil end
  return { kind = kind, id = id, name = (type(name) == "string" and name ~= "") and name or nil }
end

-- a shelf row (notes/hub.md: kind "quest" | "creature" | "item" | "node" | "recipe" | "place") -> a subject
function WM.subjectOfRow(tabKey, row)
  if not isTable(row) then return nil end
  local k = row.kind
  local name = type(row.base) == "string" and row.base or row.name
  if k == "creature" then
    local npc = tabKey == "npc" or row.vendor == true or row.prof ~= nil or row.profId ~= nil
    return WM.subject(npc and "npc" or "creature", row.id, name)
  elseif k == "quest" then
    return WM.subject("quest", row.id or (isTable(row.link) and row.link.id), name)
  elseif k == "item" or k == "recipe" then
    local id = row.id
    if k == "recipe" and isTable(row.link) and row.link.kind == "item" then id = row.link.id end
    return WM.subject("item", id, name)
  elseif k == "node" then
    return WM.subject("object", row.id, name)
  end
  return nil
end

function WM.pageOf(s)
  if not isTable(s) then return nil end
  local p = WM.KINDS[s.kind]
  if not p or not tonumber(s.id) then return nil end
  return p, tonumber(s.id)
end

-- the name our data gives a page kind's id (the page's own title reader), nil when it has no record
local function dataName(pageKind, id)
  local mod = (pageKind == "creature" and NS.WikiCreature) or (pageKind == "item" and NS.WikiItem)
    or (pageKind == "quest" and NS.WikiQuest) or nil
  if not (isTable(mod) and isFn(mod.name)) then return nil end
  local ok, n = pcall(mod.name, id)
  return (ok and type(n) == "string" and n ~= "") and n or nil
end

function WM.hasPage(s)
  local p, id = WM.pageOf(s)
  if not p then return false, isTable(s) and s.name or nil end
  local n = dataName(p, id)
  return n ~= nil, n or (isTable(s) and s.name or nil)
end

function WM.nameOf(s)
  if not isTable(s) then return nil end
  if s.name then return s.name end
  local p, id = WM.pageOf(s)
  local n = p and dataName(p, id) or nil
  if n then return n end
  if s.kind == "item" then                                       -- the game's name, when it has the item (Skin.item)
    local Sk = Skin()
    local ok, it = pcall(Sk and Sk.item, s.id)
    if ok and isTable(it) and type(it.name) == "string" and it.name ~= "" then return it.name end
  end
  return nil
end

-- a GUID's kind and id: "Creature-0-1-0-1-3143-0000000001" (PLAN.md 7: a creature's GUID on mouseover has this shape,
-- its NPC id in it). Vehicle is a creature too; GameObject an object; anything else nil: a player, and a pet (its name
-- is the player's own text, its page a generic beast's: review L5).
local GUID_KIND = { Creature = "creature", Vehicle = "creature", GameObject = "object" }
function WM.guidOf(guid)
  if type(guid) ~= "string" then return nil end
  local parts = {}
  for p in (guid .. "-"):gmatch("([^%-]*)%-") do parts[#parts + 1] = p end
  local kind = GUID_KIND[parts[1]]
  local id = tonumber(parts[6])
  if not kind or not id or id <= 0 then return nil end
  return kind, id
end

function WM.itemOfLink(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

---------------------------------------------------------------------------------------------------------------
-- The menu
---------------------------------------------------------------------------------------------------------------

local menu = nil          -- { frame, bg, edge, head, rows = { open = r, copy = r } }
local copyBox = nil       -- { frame, hint, box, text }
local cur = nil           -- the subject the menu or the copy box is for
local lastAt = nil        -- where the menu was put: { how, x, y } (the copy box opens there)
WM.made = 0

local function make(kind, parent)
  if not isFn(rawget(_G, "CreateFrame")) then return nil end
  local ok, f = pcall(CreateFrame, kind, nil, parent)
  if ok and isTable(f) then WM.made = WM.made + 1 return f end
  return nil
end
local function win() return isTable(NS.Window) and NS.Window or nil end
local function home()
  local W = win()
  local okF, f = false, nil
  if W and isFn(W.frame) then okF, f = pcall(W.frame) end
  return (okF and isTable(f)) and f or rawget(_G, "UIParent")
end

local function newRow(m, key)
  local Sk, C, Z = Skin(), Skin().C, WM.SIZE
  local b = make("Button", m.frame)
  if not b then return nil end
  local r = { key = key, b = b }
  r.fs = Sk.text(b, "line", C.hubText)
  call(r.fs, "SetPoint", "LEFT", b, "LEFT", Z.padX, 0)
  r.note = Sk.text(b, "small", C.hubFaint)
  call(r.note, "SetPoint", "LEFT", r.fs, "RIGHT", Z.gap, 0)     -- hung from the label's own edge, never estimated
  call(r.note, "Hide")
  local hl = isFn(b.CreateTexture) and b:CreateTexture(nil, "HIGHLIGHT") or nil
  if hl then call(hl, "SetAllPoints", b) call(hl, "SetColorTexture", 1, 1, 1, 0.08) end
  r.hl = hl
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() guard("the wiki menu: a row", WM.press, r.key) end)
  end
  return r
end

local function buildMenu()
  local Sk, C = Skin(), Skin().C
  local f = make("Frame", home())
  if not f then return nil end
  call(f, "Hide")
  local m = { frame = f, rows = {} }
  m.bg = Sk.rect(f, C.hubPanel, "BACKGROUND")
  call(m.bg, "SetAllPoints", f)
  m.edge = Sk.edge(f, C.hubLine)
  m.head = Sk.text(f, "small", C.hubDim)
  call(m.head, "SetPoint", "TOPLEFT", f, "TOPLEFT", WM.SIZE.padX, -WM.SIZE.padY)
  call(m.head, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -WM.SIZE.padX, -WM.SIZE.padY)
  call(m.head, "SetHeight", WM.SIZE.head - 4)
  m.rows.open = newRow(m, "open")
  m.rows.copy = newRow(m, "copy")
  call(f, "SetClampedToScreen", true)
  return m
end

local function width(fs, role)
  local Sk = Skin()
  local ok, w = pcall(Sk.textWidth, fs, role)
  return (ok and type(w) == "number") and floor(w + 0.5) or 0
end

-- a top left corner (UIParent's units, from its bottom left) kept so the whole frame is on the screen: pulled left
-- off the right edge, up off the bottom (the game's SetClampedToScreen is asked too; this does not rely on it)
local function clampXY(f, x, y)
  local UI = rawget(_G, "UIParent")
  local okW, sw = call(UI, "GetWidth")
  local okH, sh = call(UI, "GetHeight")
  local okFW, fw = call(f, "GetWidth")
  local okFH, fh = call(f, "GetHeight")
  fw = (okFW and type(fw) == "number") and fw or 0
  fh = (okFH and type(fh) == "number") and fh or 0
  if okW and type(sw) == "number" and sw > 0 then x = max(0, min(x, floor(sw - fw))) end
  if okH and type(sh) == "number" and sh > 0 then y = min(floor(sh), max(y, ceil(fh))) end
  return x, y
end
WM.clampXY = clampXY

-- the menu (or the copy box) at the mouse; else under the anchor; else in the window's middle. -> how
local function placeAt(f, anchor, keep)
  call(f, "ClearAllPoints")
  if keep and isTable(lastAt) then
    if lastAt.how == "cursor" then
      local x, y = clampXY(f, lastAt.x, lastAt.y)
      call(f, "SetPoint", "TOPLEFT", rawget(_G, "UIParent"), "BOTTOMLEFT", x, y)
      WM.state.xy = { x, y }
      return "cursor"
    elseif lastAt.how == "anchor" and isTable(lastAt.anchor) then
      call(f, "SetPoint", "TOPLEFT", lastAt.anchor, "CENTER", 0, 0)
      return "anchor"
    end
  end
  local gcp = rawget(_G, "GetCursorPosition")
  local UI = rawget(_G, "UIParent")
  if isFn(gcp) and isTable(UI) then
    local ok, x, y = pcall(gcp)
    local okS, es = call(f, "GetEffectiveScale")
    if ok and type(x) == "number" and type(y) == "number" and okS and type(es) == "number" and es > 0 then
      x, y = floor(x / es + 0.5) + 2, floor(y / es + 0.5) - 2
      lastAt = { how = "cursor", x = x, y = y }
      x, y = clampXY(f, x, y)
      call(f, "SetPoint", "TOPLEFT", UI, "BOTTOMLEFT", x, y)
      WM.state.xy = { x, y }
      WM.probes.cursor = "GetCursorPosition"
      return "cursor"
    end
    WM.probes.cursor = "GetCursorPosition answered no position"
  else
    WM.probes.cursor = "no GetCursorPosition"
  end
  if isTable(anchor) then
    call(f, "SetPoint", "TOPLEFT", anchor, "CENTER", 0, 0)
    lastAt = { how = "anchor", anchor = anchor }
    return "anchor"
  end
  local W = win()
  local okF, wf = false, nil
  if W and isFn(W.frame) then okF, wf = pcall(W.frame) end
  if okF and isTable(wf) then call(f, "SetPoint", "CENTER", wf, "CENTER", 0, 0) end
  lastAt = { how = "window" }
  return "window"
end

local function paintMenu(m, s)
  local Sk, C, Z, Wd = Skin(), Skin().C, WM.SIZE, WM.WORDS
  local has, name = WM.hasPage(s)
  name = WM.nameOf(s) or name
  call(m.head, "SetText", name or "")
  local o, c = m.rows.open, m.rows.copy
  call(o.fs, "SetText", Wd.open)
  call(c.fs, "SetText", Wd.copy)
  if has then
    Sk.ink(o.fs, C.hubText)
    call(o.note, "Hide")
    call(o.b, "Enable")
    if o.hl then call(o.hl, "Show") end
  else
    Sk.ink(o.fs, C.hubFaint)
    call(o.note, "SetText", Wd.noPage)
    call(o.note, "Show")
    call(o.b, "Disable")
    if o.hl then call(o.hl, "Hide") end
  end
  local canCopy = name ~= nil
  Sk.ink(c.fs, canCopy and C.hubText or C.hubFaint)
  call(c.b, canCopy and "Enable" or "Disable")
  -- the width: the client's measure of each line (the head is cut by the game at maxW)
  local wOpen = width(o.fs, "line") + (has and 0 or (Z.gap + width(o.note, "small") + Z.padX))   -- room after the note too
  local wHead = width(m.head, "small")
  local w = max(Z.minW, min(Z.maxW, max(wOpen, width(c.fs, "line"), wHead) + 2 * Z.padX))
  local h = Z.padY + Z.head + 2 * Z.row + Z.padY
  call(m.frame, "SetSize", w, h)
  local y = -(Z.padY + Z.head)
  for _, r in ipairs({ o, c }) do
    call(r.b, "ClearAllPoints")
    call(r.b, "SetPoint", "TOPLEFT", m.frame, "TOPLEFT", 0, y)
    call(r.b, "SetSize", w, Z.row)
    call(r.b, "Show")
    y = y - Z.row
  end
  return has, name, w, h
end

local function relevel(f, rows)
  local okL, lv = call(f, "GetFrameLevel")
  if okL and type(lv) == "number" then
    for _, r in ipairs(rows) do call(r.b or r, "SetFrameLevel", lv + 1) end
  end
end

WM.state = { menu = false, copy = false }

function WM.open(s, anchor)
  if not isTable(s) then return false, "nothing to open" end
  local W = win()
  if not (W and isFn(W.popup)) then WM.log.refused = WM.log.refused + 1 return false, "no window" end
  menu = menu or buildMenu()
  if not menu then return false, "no frame" end
  cur = s
  local has = paintMenu(menu, s)
  local ok, why = W.popup(menu.frame, function()
    WM.state.menu = false
  end, "wikiMenu")
  if not ok then
    WM.log.refused = WM.log.refused + 1
    WM.log.last = "menu refused: " .. tostring(why)
    return false, why
  end
  WM.state.menu = true
  relevel(menu.frame, { menu.rows.open, menu.rows.copy })
  WM.state.at = placeAt(menu.frame, anchor)
  WM.log.opens = WM.log.opens + 1
  WM.log.last = "menu " .. s.kind .. " " .. tostring(s.id) .. (has and "" or " (no page)")
  return true
end

function WM.openForRow(tabKey, row, anchor)
  local s = WM.subjectOfRow(tabKey, row)
  if not s then return false, "not a row of a creature, a person, an item or a quest" end
  return WM.open(s, anchor)
end

function WM.close(why)
  local W = win()
  if menu and W and isFn(W.popupClose) then return W.popupClose(menu.frame, why or "asked") end
  return false
end

function WM.press(key)
  local s = cur
  if not s then return false, "no subject" end
  if key == "open" then
    local has = WM.hasPage(s)
    if not has then return false, "no page" end
    WM.close("picked")
    return WM.openPage(s)
  elseif key == "copy" then
    return WM.copy(s, true)
  end
  return false, "no such row"
end

function WM.openPage(s)
  local p, id = WM.pageOf(s)
  local has, name = WM.hasPage(s)
  if not (p and has) then
    WM.log.noPage = WM.log.noPage + 1
    WM.log.last = "no page: " .. tostring(isTable(s) and s.kind) .. " " .. tostring(isTable(s) and s.id)
    return false, "no page", name
  end
  local H = NS.Hub
  local ok, res = false, nil
  if isTable(H) and isFn(H.go) then
    ok, res = pcall(H.go, p, id)
  elseif isTable(NS.Wiki) and isFn(NS.Wiki.open) then
    ok, res = pcall(NS.Wiki.open, p, id)
  end
  if not ok then caught("the wiki menu: opening a page", res) return false, "raised" end
  WM.log.pages = WM.log.pages + 1
  WM.log.last = "page " .. p .. " " .. tostring(id)
  return res ~= false, p
end

---------------------------------------------------------------------------------------------------------------
-- The copy box
---------------------------------------------------------------------------------------------------------------

local function buildCopy()
  local Sk, C, Z = Skin(), Skin().C, WM.SIZE
  local f = make("Frame", home())
  if not f then return nil end
  call(f, "Hide")
  local c = { frame = f }
  c.bg = Sk.rect(f, C.hubPanel, "BACKGROUND")
  call(c.bg, "SetAllPoints", f)
  c.edge = Sk.edge(f, C.hubLine)
  c.hint = Sk.text(f, "small", C.hubDim)
  call(c.hint, "SetPoint", "TOPLEFT", f, "TOPLEFT", Z.copyPad, -Z.copyPad)
  call(c.hint, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -Z.copyPad, -Z.copyPad)
  call(c.hint, "SetText", WM.WORDS.copyHint)
  local box = Sk.editBox(f, "input", Z.copyW - 2 * Z.copyPad, Z.boxH)
  if not box then return nil end
  WM.made = WM.made + 1
  c.box = box
  call(box, "SetPoint", "TOPLEFT", c.hint, "BOTTOMLEFT", 0, -6)
  call(box, "SetPoint", "TOPRIGHT", c.hint, "BOTTOMRIGHT", 0, -6)
  call(box, "SetTextColor", C.hubText[1], C.hubText[2], C.hubText[3], 1)
  if isFn(box.SetScript) then
    box:SetScript("OnEscapePressed", function() guard("the copy box", WM.closeCopy, "escape") end)
    box:SetScript("OnEnterPressed", function() guard("the copy box", WM.closeCopy, "enter") end)
    -- read only: a key typed puts the name back, selected (as /candle copy's window)
    box:SetScript("OnTextChanged", function(me, user)
      local okT, t = call(me, "GetText")
      if user and c.text and okT and t ~= c.text then
        call(me, "SetText", c.text)
        call(me, "HighlightText")
      end
    end)
    box:SetScript("OnEditFocusGained", function(me) call(me, "HighlightText") end)
  end
  call(f, "SetClampedToScreen", true)
  return c
end

-- the copy box's size: as tall as its hint's line is measured (asked again when the small face takes late)
local function sizeCopy(c)
  local Z = WM.SIZE
  local okH, hh = pcall(Skin().textHeight, c.hint, "small")
  local hintH = (okH and type(hh) == "number") and floor(hh + 0.5) or 12
  call(c.frame, "SetSize", Z.copyW, Z.copyPad + hintH + 6 + Z.boxH + Z.copyPad)
end

function WM.copy(s, fromMenu)
  local name = WM.nameOf(s)
  if not name then return false, "no name" end
  local W = win()
  if not (W and isFn(W.popup)) then return false, "no window" end
  copyBox = copyBox or buildCopy()
  if not copyBox then return false, "no frame" end
  local c, Z = copyBox, WM.SIZE
  call(c.box, "ClearFocus")
  c.text = name
  call(c.box, "SetText", name)
  sizeCopy(c)
  cur = s
  local ok, why = W.popup(c.frame, function()
    call(c.box, "ClearFocus")                           -- however it closes, the keyboard goes back to the game
    WM.state.copy = false
  end, "wikiCopy")
  if not ok then WM.log.refused = WM.log.refused + 1 return false, why end
  -- queued (asked from inside another popup's close): not shown yet, so no keyboard yet (review L7)
  if why == "queued" then WM.log.last = "copy queued" return true, "queued" end
  WM.state.copy = true
  relevel(c.frame, { c.box })
  placeAt(c.frame, nil, fromMenu == true)
  -- the player pressed "Copy name": THIS press asks for the keyboard (the one box of ours that takes it without a
  -- click in it), the name selected for the game's copy key
  call(c.box, "SetFocus")
  call(c.box, "HighlightText")
  WM.log.copies = WM.log.copies + 1
  WM.log.last = "copy " .. tostring(name)
  return true
end

function WM.closeCopy(why)
  if not copyBox then return false end
  call(copyBox.box, "ClearFocus")
  local W = win()
  if W and isFn(W.popupClose) then return W.popupClose(copyBox.frame, why or "asked") end
  call(copyBox.frame, "Hide")
  return true
end

-- (M1-236) the small face taken late: the menu and the copy box are popups, sized once as they open by the measure
-- of their lines and painted by nobody after that. One that is open is sized again for the new letters, and put
-- back at the mouse's place it opened at (the place is kept on the screen by the frame's size); one that is shut is
-- sized when it next opens, as always.
if isTable(NS.Skin) and isFn(NS.Skin.onSmallFace) then
  NS.Skin.onSmallFace(function()
    local atMouse = isTable(lastAt) and lastAt.how == "cursor"
    if menu and WM.state.menu and cur then
      paintMenu(menu, cur)
      if atMouse then placeAt(menu.frame, nil, true) end
    end
    if copyBox and WM.state.copy then
      sizeCopy(copyBox)
      if atMouse then placeAt(copyBox.frame, nil, true) end
    end
  end)
end

---------------------------------------------------------------------------------------------------------------
-- Frames of ours carrying a subject (the key reads them) and the corner spot
---------------------------------------------------------------------------------------------------------------

local tags = setmetatable({}, { __mode = "k" })     -- frame of ours -> fn() -> subject | nil (never a field on it)
function WM.tag(frame, fn) if isTable(frame) and isFn(fn) then tags[frame] = fn end end
function WM.tagOf(frame) return tags[frame] end

local function over(f)
  local ok, v = call(f, "IsMouseOver")
  return ok and v == true
end

-- a click with a modifier held (shift: the chat link; ctrl, alt) belongs to the row, never to the spot
local function modified()
  for _, fn in ipairs({ rawget(_G, "IsShiftKeyDown") or false, rawget(_G, "IsControlKeyDown") or false,
      rawget(_G, "IsAltKeyDown") or false }) do
    if isFn(fn) then
      local ok, v = pcall(fn)
      if ok and v then return true end
    end
  end
  return false
end
-- the row's own script, run as the game would on the row (the spot sits on the row: what is not the spot's goes on)
local function onRow(row, script, ...)
  local ok, fn = call(row, "GetScript", script)
  if ok and isFn(fn) then
    local okR, err = pcall(fn, row, ...)
    if not okR then caught("the wiki spot: the row's " .. script, err) end
  end
end

-- row: our row button; icon: the region whose corner the spot sits in; fn() -> the row's subject (nil: no spot).
-- outX and outY are the space to use right of and below the icon. Defaults suit an 18 px icon in a 22 px row.
-- It takes ONE thing: a plain left click on itself, the menu. Any other click on it (shift: the
-- chat link, the right button: the row's own) goes to the row's own OnClick as if the spot were not there; the row's
-- hover (its fill, its tooltip) stays while the pointer is on the spot (review M2).
function WM.spot(row, icon, fn, size, outX, outY)
  if not (isTable(row) and isFn(fn)) then return nil end
  local Sk, C, Z = Skin(), Skin().C, WM.SIZE
  local b = make("Button", row)
  if not b then return nil end
  local sp = { b = b, row = row }
  local side = size or Z.spot
  call(b, "SetSize", side, side)
  call(b, "SetPoint", "BOTTOMRIGHT", isTable(icon) and icon or row, "BOTTOMRIGHT", outX or Z.spotOutX, -(outY or Z.spotOutY))
  sp.bg = Sk.rect(b, C.hubShade, "BACKGROUND", nil, 0.92)
  call(sp.bg, "SetAllPoints", b)
  sp.edge = Sk.edge(b, C.hubGold)
  local r = Sk.resolve("wiki:spot")
  sp.fs = Sk.text(b, "badge", C.hubGold)
  Sk.font(sp.fs, "badge", Z.spotFont)
  call(sp.fs, "SetJustifyH", "CENTER")
  call(sp.fs, "SetPoint", "CENTER", b, "CENTER", 0, 0)
  call(sp.fs, "SetText", r and r.glyph or "i")
  local okL, lv = call(row, "GetFrameLevel")
  if okL and type(lv) == "number" then call(b, "SetFrameLevel", lv + 3) end
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
  local function subject() local ok, s = pcall(fn) return ok and isTable(s) and s or nil end
  WM.tag(b, subject)
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      if (button == nil or button == "LeftButton") and not modified() then
        guard("the wiki spot", WM.open, subject(), b)
      else
        onRow(row, "OnClick", button or "LeftButton")
      end
    end)
    b:SetScript("OnEnter", function() call(b, "Show") onRow(row, "OnEnter") end)
    b:SetScript("OnLeave", function()
      if not over(row) then onRow(row, "OnLeave") call(b, "Hide") end
    end)
  end
  -- shown while the pointer is on the row (or on the spot itself): the row's own scripts are kept, ours hooked after
  if isFn(row.HookScript) then
    pcall(row.HookScript, row, "OnEnter", function() if subject() then call(b, "Show") end end)
    pcall(row.HookScript, row, "OnLeave", function() if not over(b) then call(b, "Hide") end end)
    pcall(row.HookScript, row, "OnHide", function() call(b, "Hide") end)
  end
  call(b, "Hide")
  return sp
end

---------------------------------------------------------------------------------------------------------------
-- The key: what is under the mouse (only the game's getters; nothing written)
---------------------------------------------------------------------------------------------------------------

local function foci()
  local out = {}
  local gf = rawget(_G, "GetMouseFoci")
  if isFn(gf) then
    local ok, t = pcall(gf)
    if ok and isTable(t) then
      for _, f in ipairs(t) do out[#out + 1] = f end
      WM.probes.focus = "GetMouseFoci"
      return out
    end
  end
  local g1 = rawget(_G, "GetMouseFocus")
  if isFn(g1) then
    local ok, f = pcall(g1)
    if ok and isTable(f) then out[1] = f end
    WM.probes.focus = "GetMouseFocus"
    return out
  end
  WM.probes.focus = "none"
  return out
end

local function ofOurs()
  for _, f in ipairs(foci()) do
    local fr, n = f, 0
    while isTable(fr) and n < 8 do
      local fn = tags[fr]
      if fn then
        local ok, s = pcall(fn)
        if ok and isTable(s) then return s end
      end
      local ok, p = call(fr, "GetParent")
      fr = ok and p or nil
      n = n + 1
    end
  end
  return nil
end

-- what a probe keeps of a GUID: a creature's or an object's whole; of anything else (a player, a pet) its kind
-- only, never its realm and id (a player is never stored: review M4)
function WM.guidProbe(guid)
  if guid == nil then return "nil" end
  if WM.guidOf(guid) then return tostring(guid) end
  local k = type(guid) == "string" and guid:match("^(%a+)%-") or nil
  return (k or "unknown") .. " (not kept)"
end

local function fromGuid(guid, name)
  local kind, id = WM.guidOf(guid)
  if not kind then return nil end
  return WM.subject(kind, id, name)
end

function WM.subjectUnderMouse()
  local s = ofOurs()
  if s then WM.probes.under = "ours" return s, "ours" end
  local T = rawget(_G, "GameTooltip")
  local okV, vis = call(T, "IsShown")
  if okV and vis == true then
    local okI, iname, link, iid = call(T, "GetItem")
    if okI then
      local id = tonumber(iid) or WM.itemOfLink(link)
      WM.probes.tipItem = id and ("item " .. id) or "no item"
      if id then
        s = WM.subject("item", id, iname)
        if s then WM.probes.under = "tooltip item" return s, "tooltip item" end
      end
    else
      WM.probes.tipItem = "no GetItem"
    end
    local okU, uname, unit = call(T, "GetUnit")
    if okU and unit then
      local ug = rawget(_G, "UnitGUID")
      local okG, guid = false, nil
      if isFn(ug) then okG, guid = pcall(ug, unit) end
      WM.probes.tipUnit = okG and WM.guidProbe(guid) or "no UnitGUID"
      s = okG and fromGuid(guid, uname) or nil
      if s then WM.probes.under = "tooltip unit" return s, "tooltip unit" end
    else
      WM.probes.tipUnit = okU and "no unit" or "no GetUnit"
    end
  end
  local ug = rawget(_G, "UnitGUID")
  if isFn(ug) then
    local okG, guid = pcall(ug, "mouseover")
    WM.probes.mouseover = okG and WM.guidProbe(guid) or "raised"
    if okG and guid then
      local un = rawget(_G, "UnitName")
      local okN, nm = false, nil
      if isFn(un) then okN, nm = pcall(un, "mouseover") end
      s = fromGuid(guid, okN and nm or nil)
      if s then WM.probes.under = "mouseover" return s, "mouseover" end
    end
  end
  WM.probes.under = "nothing"
  return nil, "nothing"
end

-- the key's press: the page of what is under the mouse, directly (no menu); one quiet line when there is none
function WM.underMouse()
  WM.log.keys = WM.log.keys + 1
  local s, how = WM.subjectUnderMouse()
  if not s then
    WM.log.nothing = WM.log.nothing + 1
    WM.log.last = "key: nothing under the mouse"
    say(WM.WORDS.nothing)
    return false, "nothing"
  end
  local ok, why, name = WM.openPage(s)
  if not ok and why == "no page" then
    say(WM.WORDS.noPageFor .. (WM.nameOf(s) or name or "that") .. ".")
  end
  WM.log.last = "key (" .. tostring(how) .. "): " .. WM.log.last
  return ok, how
end

---------------------------------------------------------------------------------------------------------------
-- What is drawn (tests, pictures)
---------------------------------------------------------------------------------------------------------------

function WM.view()
  local v = { menu = WM.state.menu, copy = WM.state.copy, at = WM.state.at, subject = cur }
  if menu then
    v.menuFrame = menu.frame
    local okT, ht = call(menu.head, "GetText")
    v.head = okT and ht or nil
    v.rows = {}
    for _, k in ipairs({ "open", "copy" }) do
      local r = menu.rows[k]
      if r then
        local okE, en = call(r.b, "IsEnabled")
        local okN, nshown = call(r.note, "IsShown")
        v.rows[k] = { text = select(2, call(r.fs, "GetText")), b = r.b, hl = r.hl, enabled = not (okE and en == false),
          note = (okN and nshown) and select(2, call(r.note, "GetText")) or nil }
      end
    end
  end
  if copyBox then
    v.copyFrame, v.copyBoxFrame, v.copyText = copyBox.frame, copyBox.box, copyBox.text
    v.copyHint = select(2, call(copyBox.hint, "GetText"))
  end
  return v
end

-- a fight starting closes the copy box: the keyboard goes back to the game, so the action keys work (review L3). It
-- only ever closes a box of ours: nothing is done to the game.
if isFn(NS.on) then
  pcall(NS.on, "PLAYER_REGEN_DISABLED", function() if WM.state.copy then guard("the copy box", WM.closeCopy, "combat") end end)
end

return WM
