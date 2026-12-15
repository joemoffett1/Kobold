-- tests/lua/hub_seam_scenes.lua: the one window's skeleton (slice S01a, 2026-12-13; notes/hub-seams.md), loaded by
-- tests/lua/picture_scenes.lua (Scenes.loadHub). Candle's own window with the hub switched on: the working map with its
-- marks (the wave's character in Tirisfal Glades, as candle-whole), and the four other parts as labelled empty areas
-- (top bar, shelf, side column, the map's tools) until their slices register the slots.
-- Compared with docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png: the screen is that picture's own size
-- (Scenes.HUB_SCREEN) and the window sits where the mock-up's does (80, 60), 1200 x 740:
--   python tools/picture.py hub-seams --under ../docs/work/kobolds-compendium/prototype/tools/shots/hub_0.png --opacity 0.5
-- The three fit scenes were the owner's question M1-060-D1 (how the map sits in its box), one picture per answer.
-- SINCE 2026-12-14 (the owner saw the hub in game: "we need to find a way to make the map a little bigger") the
-- map's column is cut to the map's own picture, so the three fits give the SAME boxes and the same picture: the
-- whole zone, no band. The scenes stay (their names are quoted in the notes) and their captions say so. What lay on
-- the map (legend, note, coordinates, buttons) is the strip under it (tests/lua/hub_maptools_scenes.lua).

local Scenes = ...

-- the window at x, y (from the screen's top left) and w x h, the hub on, the map's fit chosen (nil: Hub.FIT)
local function hubWindow(pc, o, spec)
  spec = spec or {}
  o.screen = spec.screen or Scenes.HUB_SCREEN
  local NS = Scenes.wholeBoot(pc, o)
  if spec.fit then NS.Hub.FIT = spec.fit end
  local at = spec.at or Scenes.HUB_AT
  local ww, hh = spec.w or NS.Hub.SIZE.w, spec.h or NS.Hub.SIZE.h
  NS.settings().candleWin = { w = ww, h = hh, x = at.x, y = o.screen.h - at.y }
  if spec.before then spec.before(NS) end
  NS.Hub.set(true)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  if spec.full then NS.Window.setFull(true) end
  if spec.after then spec.after(NS) end
  local v = NS.Window.view
  local R, m = v.hubRects, v.map
  local function box(r) return r and (r.w .. "x" .. r.h .. "@" .. r.x .. "," .. r.y) or "none" end
  o.note = ("hub %s; window %sx%s; bar %s, map box %s, strip %s, shelf %s (%s rows), side %s (spare %s); map picture %sx%s at %s,%s (%s); side holds %s; %d marks")
    :format(tostring(NS.Hub.on()), tostring(v.w), tostring(v.h), box(R and R.bar), box(R and R.map), box(R and R.tools), box(R and R.shelf),
      tostring(R and R.rows), box(R and R.side), tostring(R and R.spare), tostring(m and m.w), tostring(m and m.h), tostring(m and m.x),
      tostring(m and m.y), tostring(m and m.fit), tostring(v.hubSide), #(v.markers or {}))
  return NS
end
Scenes.hubWindow = hubWindow

Scenes.add("hub-seams", "the one window's skeleton (S01a): the hub on at the mock-up's size and place (lay hub_0.png under it): the working map with its marks in its box, the top bar, the shelf, the side column and the map's tools as labelled empty areas", function(pc, o)
  hubWindow(pc, o)
end)

-- The three fit scenes draw, ON THE PICTURE ONLY (scene textures, not the addon's), what the stand-in's flat tiles
-- cannot show: the zone's own edge as a bright line and a grid at 10 to 90 across and down, labelled, so a cut part
-- is plainly missing. And a caption under the window says what each answer costs (review S01a MF3). Draw the three
-- in one go, so they hold the same parts:
--   python tools/picture.py hub-seams-fit-a && python tools/picture.py hub-seams-fit-b && python tools/picture.py hub-seams-fit-c
local function fitMarks(NS, o, caption)
  local b = NS.Window.built()
  local m = b and b.map
  local K = NS.Skin
  if not (m and m.frame and K) then return end
  local mw, mh = m.w, m.h
  local lay = CreateFrame("Frame", nil, m.frame)
  lay:SetAllPoints(m.frame)
  lay:SetFrameLevel((m.frame:GetFrameLevel() or 1) + 2)
  local function line(x, y, w2, h2, c, a)
    local t = lay:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(c[1], c[2], c[3], a)
    t:SetPoint("TOPLEFT", lay, "TOPLEFT", x, -y)
    t:SetSize(w2, h2)
  end
  local ink, edge = { 0.10, 0.08, 0.05 }, { 1.0, 0.25, 0.15 }
  for i = 1, 9 do
    local x, y = math.floor(mw * i / 10 + 0.5), math.floor(mh * i / 10 + 0.5)
    line(x, 0, 1, mh, ink, 0.55)
    line(0, y, mw, 1, ink, 0.55)
    local ta = K.text(lay, "line", K.C.text or { 1, 1, 1 }, "OVERLAY")       -- across, on the middle row
    ta:SetText(tostring(i * 10))
    ta:SetPoint("BOTTOM", lay, "TOPLEFT", x, -math.floor(mh / 2) + 2)
    local td = K.text(lay, "line", K.C.text or { 1, 1, 1 }, "OVERLAY")       -- down, at the zone's left edge
    td:SetText(tostring(i * 10))
    td:SetPoint("LEFT", lay, "TOPLEFT", 6, -y)
  end
  line(0, 0, mw, 3, edge, 1)                 -- the zone's own edge
  line(0, mh - 3, mw, 3, edge, 1)
  line(0, 0, 3, mh, edge, 1)
  line(mw - 3, 0, 3, mh, edge, 1)
  local cap = CreateFrame("Frame", nil, UIParent)
  cap:SetFrameStrata("DIALOG")
  cap:SetSize(1200, 40)
  cap:SetPoint("TOPLEFT", o.window, "BOTTOMLEFT", 0, -8)
  local ct = K.text(cap, "line", K.C.text or { 1, 1, 1 }, "OVERLAY")
  ct:SetPoint("TOPLEFT", cap, "TOPLEFT", 4, -4)
  ct:SetText(caption)
  o.caption = caption
end

-- the map's own foot texts stood in, so the pictures prove NEITHER shows on the map any more: a real pin (its key
-- is said by the strip's legend) and the note (CandleMap's explored warning, said in the strip under the map)
local NOTE = "Drawn from what you have explored: parts of Tirisfal Glades may look unexplored."
local function footShown(NS, pc)
  local m = NS.Window.built() and NS.Window.built().map
  if not m then return "no map" end
  local said = {}
  if (m.note:GetText() or "") == "" then m.note:SetText(NOTE) said[#said + 1] = "note stood in" end
  m.note:Show()
  if not (m.legend:IsShown() and (m.legend:GetText() or "") ~= "") then
    m.legend:SetText("|cffffd100*|r Quest start") m.legend:Show() said[#said + 1] = "key stood in"
  end
  pc.client.tick(0.3)
  local h = NS.Window.hubHolder("mapTools")
  local HT = NS.HubMapTools
  if h and type(HT) == "table" and type(HT.parts) == "function" and type(HT.refresh) == "function" then
    for _, k in ipairs({ h:GetChildren() }) do
      local t = HT.parts(k)
      if t then
        HT.refresh(t)
        said[#said + 1] = "strip: legend " .. tostring(t.how and t.how.legend) .. ", note " .. tostring(t.how and t.how.note)
      end
    end
  end
  return #said > 0 and table.concat(said, ", ") or "the map's own"
end

local function fitScene(pc, o, fit, say)
  local NS = hubWindow(pc, o, { fit = fit, before = function(NS2)
    NS2.Pins.add({ map = 1420, x = 46, y = 38, kind = "start", text = "a pin, for the key" })
  end })
  local foot = footShown(NS, pc)
  local v = NS.Window.view
  local R, m = v.hubRects, v.map
  local cap = say(R, m)
  fitMarks(NS, o, cap)
  local keys = {}
  for k in pairs(NS.Hub.slots() or {}) do keys[#keys + 1] = k end
  table.sort(keys)
  o.note = o.note .. "; foot: " .. foot .. "; caption: " .. cap .. "; slots registered: " .. table.concat(keys, ",")
end

-- what every fit gives since 2026-12-14: the red edge (the zone's own) on all four sides of the box, the 10 to 90
-- grid whole, no band
local function fitSays(name)
  return function(R, m)
    local band = math.floor((R.map.w - m.w) / 2)
    local cut = math.max(0, m.h - R.map.h) + math.max(0, m.w - R.map.w)
    return ("fit \"%s\" (since 2026-12-14 all three fits give this): the whole zone %d x %d, bands of %d px, %d px cut; the shelf %d high, %d rows")
      :format(name, m.w, m.h, band, cut, R.shelf.h, R.rows or -1)
  end
end

Scenes.add("hub-seams-fit-a", "was M1-060-D1 option A (bands at the map's sides). Since 2026-12-14 the map's column is as wide as the map's picture: the whole zone, NO band, the red zone edge on all four sides of the box (grid and edge drawn by the scene)", function(pc, o)
  fitScene(pc, o, "whole", fitSays("whole"))
end)

Scenes.add("hub-seams-fit-b", "was M1-060-D1 option B (the box as tall as the map needs). Since 2026-12-14 the same picture as fit-a: the whole zone, no band, the shelf its six rows (grid and edge drawn by the scene)", function(pc, o)
  fitScene(pc, o, "tall", fitSays("tall"))
end)

Scenes.add("hub-seams-fit-c", "was M1-060-D1 option C (the box filled, a fifth of the zone cut). Since 2026-12-14 the same picture as fit-a: the box IS the map's shape, so filling it cuts nothing (grid and edge drawn by the scene)", function(pc, o)
  fitScene(pc, o, "fill", fitSays("fill"))
end)

Scenes.add("hub-seams-shut", "the skeleton with the shelf folded (HubShelf.setShut): the map's box takes the height it can use, the shelf's holder is its tab line ALONE right under the strip, and what the map could not use is the window's plain ground (no empty box; review MF1, 2026-12-14)", function(pc, o)
  hubWindow(pc, o, { after = function(NS)
    if type(NS.HubShelf) == "table" and type(NS.HubShelf.setShut) == "function" then NS.HubShelf.setShut(true) end
  end })
end)

Scenes.add("hub-seams-min", "the skeleton at the smallest window, 940 x 560: the shelf keeps its six rows, the map is what is left (468 x 312), centred in a column that keeps 528 (30 dark at each side: the one size with a band)", function(pc, o)
  hubWindow(pc, o, { w = 940, h = 560 })
end)

Scenes.add("hub-seams-full", "the skeleton full screen on the mock-up's 1360 x 880 screen", function(pc, o)
  hubWindow(pc, o, { full = true })
end)

Scenes.add("hub-seams-wide", "the skeleton at 3400 x 1300 (a very wide window): the map as tall as the shelf's six rows allow (1578 x 1052), its column cut to it, the spare width to the side column", function(pc, o)
  hubWindow(pc, o, { screen = { w = 3480, h = 1380, scale = 1 }, at = { x = 40, y = 40 }, w = 3400, h = 1300 })
end)

Scenes.add("hub-seams-quest", "the skeleton with a quest open: the quest's page fills the side column (460 wide at 1200 x 740), in place of the cards", function(pc, o)
  hubWindow(pc, o, { after = function(NS)
    local folded = NS.QuestSheet and NS.QuestSheet.folded       -- the graph block folded, as candle-quest shows it
    if type(folded) == "table" then folded.graph = true end
    NS.Window.openQuest(365)
  end })
end)
