-- tests/lua/hub_wikimenu_scenes.lua: the wiki menu (ticket M1-096, 2026-12-15; notes/wiki-menu.md). The whole window as
-- hub-a draws it (Scenes.hubWhole, hub_whole_scenes.lua), then: the menu over a monster tile (a right-click there), over
-- an item row, the copy box, the corner spot on an item row under the pointer, and a subject with no page (greyed).
-- No mock-up picture of the menu exists: it follows the window's other popups (the shelf's "More" list). WikiMenu.lua is
-- loaded beside the others until the merger adds its .toc line. Loaded by tests/lua/picture_scenes.lua
-- (Scenes.loadHub). Not seen in game.
return function(Scenes)
  local function isTable(x) return type(x) == "table" end
  local function shelfBody(NS)
    local b = NS.Window.built and NS.Window.built()
    local r = b and b.hub and b.hub.slots and b.hub.slots.shelf
    local v = r and r.frame and NS.HubShelf.view(r.frame)
    return v and v.bodyFrame, r and r.frame
  end
  local function loadMenu(NS, o)
    if not NS.WikiMenu then dofile((o.dir:gsub("[/\\]$", "")) .. "/WikiMenu.lua") end
    return NS.WikiMenu
  end
  local function tab(NS, key)
    NS.Hub.setTab(key)
    NS.HubShelfData.model(NS.Window.state, NS.env(), key)
    for _ = 1, 20000 do if not NS.HubShelfData.step() then break end end
    local _, shelf = shelfBody(NS)
    if shelf then NS.HubShelf.paint(shelf) end
  end
  local function say(NS)
    local WM = NS.WikiMenu
    local v = WM and WM.view()
    if not v then return "no menu" end
    local s = v.subject
    return ("at " .. tostring(WM.state.at) .. "; menu %s, copy %s; subject %s %s %q; open %s%s; copy text %q"):format(tostring(v.menu), tostring(v.copy),
      tostring(s and s.kind), tostring(s and s.id), tostring(v.head), tostring(v.rows and v.rows.open and v.rows.open.enabled),
      (v.rows and v.rows.open and v.rows.open.note) and (" (" .. v.rows.open.note .. ")") or "", tostring(v.copyText))
  end
  local function whole(pc, o, fn)
    Scenes.hubWhole(pc, o, { say = say, after = function(NS)
      local WM = loadMenu(NS, o)
      rawset(_G, "GetCursorPosition", nil)        -- no pointer off-game: the menu hangs from the pressed control instead
      fn(NS, WM)
    end })
  end
  local function firstTile(NS)
    tab(NS, "mob")
    local slots = NS.HubTabMonsters.slots(shelfBody(NS)) or {}
    return slots[2] or slots[1]
  end
  local function firstItemRow(NS)
    tab(NS, "item")
    local rec = NS.HubTabItems.record(shelfBody(NS))
    return rec and rec.rows and rec.rows[2]
  end

  Scenes.add("wikimenu-monster", "THE WIKI MENU over a monster tile (M1-096): a right-click on the Monsters tab's second tile; Open wiki page, Copy name", function(pc, o)
    whole(pc, o, function(NS, WM)
      local s = firstTile(NS)
      if s then s.b:GetScript("OnClick")(s.b, "RightButton") end
    end)
  end)

  Scenes.add("wikimenu-item", "the wiki menu over an item row of the Items tab (M1-096)", function(pc, o)
    whole(pc, o, function(NS, WM)
      local w = firstItemRow(NS)
      if w then w.b:GetScript("OnClick")(w.b, "RightButton") end
    end)
  end)

  Scenes.add("wikimenu-copy", "the copy box (M1-096): \"Copy name\" pressed on a monster tile, the name selected for Ctrl+C", function(pc, o)
    whole(pc, o, function(NS, WM)
      local s = firstTile(NS)
      if s then s.b:GetScript("OnClick")(s.b, "RightButton") WM.press("copy") end
    end)
  end)

  Scenes.add("wikimenu-spot", "the corner spot (M1-096): the pointer on an item row, the small \"i\" in its icon's corner", function(pc, o)
    whole(pc, o, function(NS, WM)
      local w = firstItemRow(NS)
      -- the pointer on the row as drawn: its hover fill and the spot (the row's own OnEnter would also open the GAME's item
      -- tooltip, which cannot be drawn off-game)
      if w then if w.hoverFill then w.hoverFill:Show() end if w.spot and w.spot.b then w.spot.b:Show() end end
    end)
  end)

  Scenes.add("wikimenu-nopage", "the wiki menu for a subject with no page of ours (M1-096): Open wiki page greyed, \"no page for this\"", function(pc, o)
    whole(pc, o, function(NS, WM)
      local s = firstTile(NS)
      WM.open(WM.subject("object", 1617, "Silverleaf"), s and s.b)
    end)
  end)
end
