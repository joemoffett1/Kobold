-- The quest giver's picture on the quest page (ticket P2-037, notes/faces.md) against the shared stand-in client,
-- every file of the .toc loaded. What it holds: the box shows only when the game reports a model one second after
-- it was asked for; it stays away when none comes back, when the giver is an object or an item, when the head of the
-- page has no free room beside it, and when the switch is off; another giver takes the old picture away at once; one
-- model frame is made and used again; the page's text is laid out the same with and without the picture; the calls
-- are the probe's, in the probe's order; nothing is left running (no pending timer acts, no OnUpdate, no event).
--   luajit tests/lua/giver_picture_mock.lua KoboldsCandle
-- needs: kobold-db
local here = (arg[0]:match("^(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local dir = arg[1] or (here .. "../../KoboldsCandle")
local t = client.checker()

local files = {}
do
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end

-- What the stand-in game answers: FILES[npc] = the model file GetModelFileID reports for that person (nil: no model
-- was loaded, as for a person in another zone). ORDER: every call made on a model frame, in order.
local FILES, ORDER, OPT, IDLE
local CHAR = 6          -- a letter's width in the stand-in's font strings

local function boot(without)
  FILES, ORDER, OPT = { [100] = 917116, [300] = 959310 }, {}, {}
  client.install()
  for _, w in ipairs(without or {}) do client.without(w) end
  _G.UISpecialFrames = {}
  local real = CreateFrame
  CreateFrame = function(kind, ...)
    local f = real(kind, ...)
    -- font strings that measure themselves, as the game's do
    rawset(f, "CreateFontString", function(self)
      local fs = real("Frame", nil, self)
      rawset(fs, "GetStringWidth", function(me)
        if OPT.noWidth then return nil end
        return #tostring(me.text or "") * CHAR
      end)
      return fs
    end)
    if kind == "PlayerModel" then
      local function rec(name, fn)
        local old = f[name]
        rawset(f, name, function(self, ...)
          ORDER[#ORDER + 1] = name
          if OPT.raise == name then error(name .. ": the game said no") end
          if fn then return fn(self, ...) end
          return old(self, ...)
        end)
      end
      rec("ClearAllPoints") rec("SetPoint") rec("ClearModel") rec("Show") rec("Hide") rec("SetCreature")
      rec("SetUnit") rec("SetDisplayInfo")
      rec("GetModelFileID", function(self) return OPT.anyFile or FILES[self.creature] end)
      for _, m in ipairs(OPT.lacks or {}) do rawset(f, m, false) end
    end
    return f
  end
  KoboldsCandleDB = nil
  client.load(dir, files)
  client.login()
  client.tick(30)
  IDLE = #client.timers           -- the timers the rest of the addon keeps (none is the picture's)
  client.chat = {}
  return KoboldsCandleNS
end

local function models()
  local out = {}
  for _, f in ipairs(client.frames) do if f.kind == "PlayerModel" then out[#out + 1] = f end end
  return out
end
local function count(name)
  local n = 0
  for _, c in ipairs(ORDER) do if c == name then n = n + 1 end end
  return n
end
local function orderText() return table.concat(ORDER, ",") end

-- A page of the quest box as Box.boxBlocks gives it: a giver who is a person (npc), or an object (no npc).
local function page(npc, o)
  o = o or {}
  local b = {
    { kind = "title", text = o.title or "The Crown of Will", id = 1 },
    { kind = "sub", text = "Level 39 - Available from level 34", state = o.state or "Can take", icon = "take" },
    { kind = "head", text = "Objective" },
    { kind = "para", text = "Report to Melisara at Tarren Mill in the Hillsbrad Foothills, a long way from here." },
    { kind = "head", text = "Starts at" },
    { kind = "where", role = "start", name = o.name or "Sharlindra", place = "Undercity (57.6, 93.8)", npc = npc },
    { kind = "head", text = "Turn in" },
    { kind = "where", role = "end", name = "Melisara", place = "Hillsbrad Foothills (62.6, 20.6)", npc = 900 },
  }
  return b
end

local W = 320
local function sheetOf(NS)
  local content = CreateFrame("Frame", nil, UIParent)
  content:Show()
  local view = {}
  local sheet = NS.QuestSheet.create(content, { view = view, sel = function() return 1 end })
  return sheet, view, content
end

-- ---- 1. a giver the game has loaded: asked for at once, shown one second later -------------------------------------
do
  local NS = boot()
  local Sh = NS.QuestSheet
  t.ok(type(Sh.PIC) == "table" and Sh.PIC.w == 64 and Sh.PIC.h == 72 and Sh.PIC.wait == 1, "the picture is 64 x 72, checked after 1 second")
  t.eq(Sh.pictureOn(), true, "the switch is on by default")
  local sheet, view = sheetOf(NS)
  t.eq(#models(), 0, "no model frame before a page is painted")
  local h = sheet:paint(page(100), W, {})
  local p = view.picture
  t.ok(type(p) == "table" and p.state == "asked" and p.npc == 100, "asked for the giver's model (" .. tostring(p and p.state) .. ", " .. tostring(p and p.why) .. ")")
  t.eq(#models(), 1, "one model frame made")
  local f = models()[1]
  t.ok(f.parent == sheet.content, "the model frame is a child of the page's own content frame")
  t.eq(orderText(), "ClearAllPoints,SetPoint,ClearModel,Show,SetCreature", "the probe's calls in the probe's order")
  t.eq(f.creature, 100, "SetCreature got the giver's number")
  t.eq(p.box, false, "no box drawn before the game has answered")
  t.ok(p.w == 64 and p.h == 72 and p.x == W - 64, "at the right edge of the page (" .. tostring(p.x) .. ")")
  t.ok(type(p.y) == "number" and p.y > 0 and p.y < 60, "its top is under the title (" .. tostring(p.y) .. ")")
  client.tick(0.9)
  t.eq(count("GetModelFileID"), 0, "the model file is not asked for before a second has passed")
  t.eq(view.picture.state, "asked", "still waiting at 0.9 s")
  client.tick(0.2)
  t.eq(count("GetModelFileID"), 1, "the model file is asked for once, a second later")
  t.eq(view.picture.state, "shown", "a model came back: shown")
  t.eq(view.picture.box, true, "the box is drawn")
  t.eq(view.picture.file, 917116, "the model file the game reported")
  t.eq(f.shown, true, "the model frame is on the page")

  -- the same giver painted again (the page repaints on many events): nothing is asked for again
  local before = #ORDER
  local h2 = sheet:paint(page(100), W, {})
  t.eq(count("SetCreature"), 1, "a repaint of the same giver does not ask again")
  t.eq(view.picture.state, "shown", "and the picture stays")
  t.eq(h2, h, "the page is as tall as before")
  t.eq(count("Hide"), 0, "never hidden in between")
  t.ok(#ORDER >= before, "placed again only")

  -- another giver: the old picture goes at once, the same frame asks for the new one
  ORDER = {}
  sheet:paint(page(300), W, {})
  t.eq(view.picture.state, "asked", "another giver: asked for")
  t.eq(view.picture.box, false, "the old box goes at once")
  t.eq(#models(), 1, "the one model frame is used again")
  t.eq(f.creature, 300, "the frame holds the new giver")
  t.ok(orderText():find("ClearModel,Show,SetCreature", 1, true), "cleared before the new giver is asked for (" .. orderText() .. ")")
  client.tick(1.1)
  t.eq(view.picture.state, "shown", "the new giver is shown a second later")

  -- a giver the game has not loaded (another zone): the page as it was, no box, the frame hidden
  sheet:paint(page(200), W, {})
  t.eq(view.picture.state, "asked", "a giver elsewhere: asked for")
  t.eq(view.picture.box, false, "no box while waiting")
  client.tick(1.1)
  t.eq(view.picture.state, "absent", "no model came back: no picture")
  t.eq(view.picture.box, false, "no empty box")
  t.eq(f.shown, false, "the model frame is hidden")
  local asked = count("SetCreature")
  sheet:paint(page(200), W, {})
  t.eq(count("SetCreature"), asked, "a repaint does not ask again for a giver who gave no model")
  t.eq(view.picture.state, "absent", "still no picture")

  -- nothing left running
  client.tick(30)
  t.eq(#client.timers, IDLE, "no timer of the picture's is left")
  t.ok(f.scripts.OnUpdate == nil, "the model frame has no OnUpdate")
  t.ok(next(f.events) == nil, "the model frame listens to no event")
end

-- ---- 2. a timer of an older giver never shows the newer one ---------------------------------------------------------
do
  local NS = boot()
  local sheet, view = sheetOf(NS)
  OPT.anyFile = 555                         -- whatever is asked, the game reports a model
  sheet:paint(page(100), W, {})
  client.tick(0.5)
  sheet:paint(page(200), W, {})             -- another quest opened half a second later
  client.tick(0.6)                          -- the first giver's second is over, the second giver's is not
  t.eq(view.picture.state, "asked", "the first giver's timer does not show the second giver")
  t.eq(count("GetModelFileID"), 0, "and asks the game nothing")
  client.tick(0.5)
  t.eq(view.picture.state, "shown", "the second giver's own second: shown")
  t.eq(count("GetModelFileID"), 1, "asked once")
end

-- ---- 3. the page's text does not move ------------------------------------------------------------------------------
do
  local NS = boot()
  local Sh = NS.QuestSheet
  local sheet, view = sheetOf(NS)
  local function ys()
    local out = {}
    for _, l in ipairs(view.layout or {}) do out[#out + 1] = tostring(l.kind) .. ":" .. tostring(l.text) .. "@" .. tostring(l.y) end
    return table.concat(out, " ")
  end
  local hOn = sheet:paint(page(100), W, {})
  local layOn = ys()
  client.tick(1.1)
  t.eq(view.picture.state, "shown", "shown")
  local hShown = sheet:paint(page(100), W, {})
  local layShown = ys()
  t.ok(Sh.setPicture(false), "the switch can be turned off")
  t.eq(Sh.pictureOn(), false, "off")
  t.eq(NS.settings().giverPicture, false, "saved as settings.giverPicture")
  local hOff = sheet:paint(page(100), W, {})
  t.eq(view.picture.state, "none", "off: no picture")
  t.eq(models()[1].shown, false, "off: the model frame is hidden")
  t.ok(hOn == hOff and hShown == hOff, "the page is as tall with the picture as without (" .. hOn .. ", " .. hShown .. ", " .. hOff .. ")")
  t.ok(layOn == ys() and layShown == ys(), "every head of the page sits where it sat")
  local asked = count("SetCreature")
  client.tick(5)
  t.eq(count("SetCreature"), asked, "off: nothing is asked for")
  t.ok(Sh.setPicture(true), "on again")
  t.eq(view.picture.state, "asked", "turning it on repaints the page and asks again")
  -- a bad saved value is the default
  NS.settings().giverPicture = "yes"
  t.eq(Sh.pictureOn(), true, "a saved value that is not true or false is dropped: on")
end

-- ---- 4. no picture: an object or an item gives the quest, no room, no measure --------------------------------------
do
  local NS = boot()
  local sheet, view = sheetOf(NS)
  sheet:paint(page(nil), W, {})
  t.eq(view.picture.state, "none", "a giver that is not a person: no picture")
  t.eq(#models(), 0, "and no model frame is made for it")
  -- the first giver named is an object, a person follows: still none (the page's giver is the first)
  local b = page(nil)
  table.insert(b, 7, { kind = "where", role = "start", name = "A second giver", place = "Elsewhere", npc = 100 })
  sheet:paint(b, W, {})
  t.eq(view.picture.state, "none", "the first giver named decides")
  -- a state line that runs under the picture's place: no room, so no picture and no moved text
  sheet:paint(page(100, { state = "Not yet: Needs The Crown of Will (part 4 of 5) and reputation with someone far away" }), W, {})
  t.eq(view.picture.state, "none", "no room beside the head: no picture")
  t.ok(tostring(view.picture.why):find("room", 1, true), "and it says why (" .. tostring(view.picture.why) .. ")")
  t.eq(count("SetCreature"), 0, "nothing was asked for")
  -- a long title does not matter: the picture sits under it
  sheet:paint(page(100, { title = "A Very Long Title That Wraps Over The Whole Width Of The Page And More" }), W, {})
  t.eq(view.picture.state, "asked", "a long title leaves the picture (it sits under the title)")
  -- the game gives no text width: nothing is placed beside a text by a guess
  OPT.noWidth = true
  sheet:paint(page(300), W, {})
  t.eq(view.picture.state, "none", "no text width from the game: no picture")
  OPT.noWidth = nil
  -- a list page (no title) has none
  sheet:paint({ { kind = "note", text = "Pick a quest in the list." } }, W, {})
  t.eq(view.picture.state, "none", "a page that is not a quest: none")
  t.eq(models()[1].shown, false, "the frame is hidden")
end

-- ---- 5. the page closed or scrolled: the picture goes, its timer does nothing ---------------------------------------
do
  local NS = boot()
  local sheet, view, content = sheetOf(NS)
  sheet:paint(page(100), W, {})
  content:Hide()                             -- the window closed, or Back to the list
  t.eq(view.picture.state, "none", "the page hidden: the picture is off")
  t.eq(models()[1].shown, false, "the model frame is hidden")
  client.tick(3)
  t.eq(count("GetModelFileID"), 0, "the pending check does nothing")
  t.eq(view.picture.state, "none", "and shows nothing")
  content:Show()
  sheet:paint(page(100), W, {})
  t.eq(view.picture.state, "asked", "opened again: asked for again")
  client.tick(1.1)
  t.eq(view.picture.state, "shown", "and shown")
  -- scrolled past the picture's top: off; back at the top: asked for again
  sheet:scrolled(400)
  t.eq(view.picture.state, "none", "scrolled past it: off")
  t.eq(models()[1].shown, false, "hidden")
  sheet:paint(page(100), W, {})
  t.eq(view.picture.state, "none", "a repaint while scrolled past does not bring it back")
  sheet:scrolled(0)
  t.eq(view.picture.state, "asked", "back at the top: asked for again")
  client.tick(1.1)
  t.eq(view.picture.state, "shown", "and shown again")
  client.tick(30)
  t.eq(#client.timers, IDLE, "no timer of the picture's is left")
end

-- ---- 6. a client that lacks or refuses a call: the page as it was, no error ----------------------------------------
do
  for _, case in ipairs({
    { name = "no PlayerModel frame type", without = { "frame:PlayerModel" } },
    { name = "no timer", without = { "C_Timer" } },
    { name = "no SetCreature", lacks = { "SetCreature" } },
    { name = "no GetModelFileID", lacks = { "GetModelFileID" }, wait = true },
    { name = "SetCreature raises", raise = "SetCreature" },
    { name = "GetModelFileID raises", raise = "GetModelFileID", wait = true },
  }) do
    local NS = boot(case.without)
    OPT.lacks, OPT.raise = case.lacks, case.raise
    local sheet, view = sheetOf(NS)
    local ok, h = pcall(sheet.paint, sheet, page(100), W, {})
    t.ok(ok and type(h) == "number" and h > 0, case.name .. ": the page still paints (" .. tostring(h) .. ")")
    if case.wait then
      t.eq(view.picture.state, "asked", case.name .. ": asked for")
      local okT = pcall(client.tick, 1.1)
      t.ok(okT, case.name .. ": the check raises nothing")
      t.eq(view.picture.state, "absent", case.name .. ": no picture")
    else
      t.ok(view.picture.state == "none" or view.picture.state == "absent", case.name .. ": no picture (" .. tostring(view.picture.state) .. ")")
    end
    t.eq(view.picture.box, false, case.name .. ": no box")
    local m = models()[1]
    t.ok(m == nil or m.shown == false, case.name .. ": no model frame left on the page")
  end
end

-- ---- 7. the real data and the real window --------------------------------------------------------------------------
do
  local NS = boot()
  local env = NS.Box.env()
  local withNpc, withObject
  for _, id in ipairs(NS.DB.questIds()) do
    local q = NS.DB.quest(id, env.side)
    local s = q and q.starts
    if type(s) == "table" then
      if not withNpc and type(s.npc) == "table" and s.npc[1] and not (s.object and s.object[1]) and not (s.item and s.item[1]) then withNpc = id end
      if not withObject and type(s.object) == "table" and s.object[1] and not (s.npc and s.npc[1]) then withObject = id end
    end
    if withNpc and withObject then break end
  end
  t.ok(withNpc and withObject, "the data has a quest a person gives and one an object gives")
  local function startOf(id)
    for _, b in ipairs(NS.Box.boxBlocks(id, env)) do
      if b.kind == "where" and b.role == "start" then return b end
    end
  end
  local a = startOf(withNpc)
  t.ok(a and a.npc == NS.DB.quest(withNpc, env.side).starts.npc[1], "the page's giver carries the person's number")
  local o = startOf(withObject)
  t.ok(o and o.npc == nil, "an object that gives a quest carries none")
  local e
  for _, b in ipairs(NS.Box.boxBlocks(withNpc, env)) do if b.kind == "where" and b.role == "end" then e = b break end end
  t.ok(e == nil or e.npc == nil or type(e.npc) == "number", "the hand-in block is as it was otherwise")

  -- the window: opening a quest paints its page with the picture's record and no error
  client.slash("look")
  local okO, err = pcall(NS.Window.open, withNpc)
  t.ok(okO, "the window opens the quest (" .. tostring(err) .. ")")
  client.tick(2)
  t.eq(#client.errors, 0, "no error reached the game's handler")

  -- the settings panel has the switch, on by default, and it writes through QuestSheet.setPicture
  NS.Settings.open()
  local row
  for _, s in ipairs(NS.Settings.model()) do
    for _, r in ipairs(s.rows or {}) do if r.key == "look.giver" then row = r end end
  end
  t.ok(row and row.shown and row.value == true, "the settings panel has the switch, on")
  t.ok(NS.Settings.change("look.giver", false) and NS.QuestSheet.pictureOn() == false, "the switch turns the picture off")
  t.ok(NS.Settings.change("look.giver", true) and NS.QuestSheet.pictureOn() == true, "and on again")
end

-- ---- 8. the probe is gone ------------------------------------------------------------------------------------------
do
  local NS = boot()
  t.ok(NS.Survey == nil, "the faces probe is removed, and the survey with it (M1-055)")
  client.chat = {}
  local before = #models()
  client.slash("survey faces")
  client.tick(20)
  t.eq(#models(), before, "/candle survey faces makes no test boxes any more")
end

t.done("giver_picture_mock")
