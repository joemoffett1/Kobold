-- The search box that waits for Enter (the one window, slice S00's fix round, 2026-12-13; the build plan's 3.3.3):
-- NS.Panel.searchBox(parent, state, { commit = "enter" }) is the hub's box. Typing in it commits nothing, so the
-- window's view does not change under the player's hands (the hub's suggestions drop down instead); Enter commits
-- what the box holds. Without the option the box is exactly as it was: it searches after Panel.FIND_WAIT.
-- The whole addon in .toc order on the shared stand-in client; two boxes of our own, each on a State of its own
-- whose search view is "search" (as the window's is). Nothing here has been seen in game.
--   luajit tests/lua/hubsearch_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local S = client.defaultState()
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}

-- an edit box as the game's where it matters here (typing_mock.lua's): SetText by the addon runs
-- OnTextChanged(box, false); every SetText is written down; SetFocus / ClearFocus keep who has the keyboard
local focused = nil
local CF = _G.CreateFrame
_G.CreateFrame = function(kind, ...)
  local fr = CF(kind, ...)
  if kind == "EditBox" then
    fr.text = ""
    fr.sets = {}
    fr.SetText = function(self, s)
      s = tostring(s or "")
      self.sets[#self.sets + 1] = s
      if s == self.text then return end
      self.text = s
      local fn = self.scripts and self.scripts.OnTextChanged
      if type(fn) == "function" then fn(self, false) end
    end
    fr.GetText = function(self) return self.text end
    fr.SetFocus = function(self) focused = self end
    fr.ClearFocus = function(self) if focused == self then focused = nil end end
    fr.HasFocus = function(self) return focused == self end
  end
  return fr
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local Panel, State = NS.Panel, NS.State
local WAIT = Panel.FIND_WAIT
ok(type(WAIT) == "number" and WAIT > 0, "Panel.FIND_WAIT is a wait (" .. tostring(WAIT) .. ")")

-- a box on a state of its own; the state's search view is "search", as the window's
local function make(opts)
  local st = State.new({ searchView = function() return "search" end })
  local finds = 0
  st:listen(function(sc) if sc.find then finds = finds + 1 end end)
  local parent = CreateFrame("Frame", nil, UIParent)
  local o = Panel.searchBox(parent, st, opts)
  return { st = st, o = o, box = o.box, finds = function() return finds end }
end
local function key(box, ch)
  box.text = box.text .. ch
  box.scripts.OnTextChanged(box, true)
end
local function typeIn(box, text, gap)
  box:SetFocus()
  for i = 1, #text do
    key(box, text:sub(i, i))
    if gap and gap > 0 then client.run(gap, 0.02) end
  end
end
local function enter(box) box.scripts.OnEnterPressed(box) end

---------------------------------------------------------------------------------------------------------------
-- The box as it always was (no option): the search runs after the wait, and the view becomes the search view
---------------------------------------------------------------------------------------------------------------
do
  local b = make({ name = "KoboldsCandleTestSearchOld" })
  eq(b.st.view, "zone", "(the state starts on the zone view)")
  typeIn(b.box, "wolf", 0)
  ok(b.st.find == "" and b.st.view == "zone", "the old box: nothing is searched inside the key presses")
  client.run(WAIT + 0.2, 0.02)
  ok(b.st.find == "wolf" and b.st.view == "search", "the old box: after the wait the search runs and the view is the search view (" .. tostring(b.st.find) .. ", " .. tostring(b.st.view) .. ")")
  eq(b.finds(), 1, "the old box: one search for the pause")
  eq(#b.box.sets, 0, "the old box: the addon never writes the text the player typed")
  typeIn(b.box, "s", 0)
  enter(b.box)
  ok(b.st.find == "wolfs" and b.finds() == 2, "the old box: Enter searches at once")
end

---------------------------------------------------------------------------------------------------------------
-- commit = "enter": typing commits nothing, however long the player waits; Enter commits what the box holds
---------------------------------------------------------------------------------------------------------------
do
  local b = make({ name = "KoboldsCandleTestSearchHub", commit = "enter" })
  typeIn(b.box, "wolf", 0.05)
  client.run(WAIT * 4 + 1, 0.02)
  ok(b.st.find == "" and b.st.view == "zone", "commit = \"enter\": typing and waiting does not search and does not switch the view (" .. tostring(b.st.find) .. ", " .. tostring(b.st.view) .. ")")
  eq(b.finds(), 0, "commit = \"enter\": the state is told of no search")
  eq(b.o.pending, "wolf", "the typed text waits in o.pending")
  eq(b.box.text, "wolf", "the box holds what was typed")
  typeIn(b.box, "  pelt ", 0)
  client.run(WAIT + 0.2, 0.02)
  ok(b.st.find == "" and b.st.view == "zone" and b.o.pending == "wolf  pelt", "more typing: still nothing searched (pending " .. tostring(b.o.pending) .. ")")
  enter(b.box)
  ok(b.st.find == "wolf  pelt" and b.st.view == "search", "Enter commits what the box holds, trimmed, and the view is the search view (" .. tostring(b.st.find) .. ", " .. tostring(b.st.view) .. ")")
  eq(b.finds(), 1, "one search, on Enter")
  eq(b.o.pending, false, "nothing waits after Enter")
  ok(focused ~= b.box, "Enter gives the keyboard back")
  eq(#b.box.sets, 0, "the addon never wrote the text the player typed")
  eq(b.o.kept, 1, "the box's own search does not write the box (the typing rule)")
  -- typed back to what is searched already: nothing waits; Enter then searches nothing again
  b.box.text = "wolf  pel"
  b.box.scripts.OnTextChanged(b.box, true)
  eq(b.o.pending, "wolf  pel", "a changed text waits")
  key(b.box, "t")
  eq(b.o.pending, false, "typed back to the searched text: nothing waits")
  enter(b.box)
  eq(b.finds(), 1, "Enter with nothing waiting searches nothing")
  -- cleared and Enter: the search is cleared and the view goes back
  b.box.text = ""
  b.box.scripts.OnTextChanged(b.box, true)
  client.run(WAIT + 0.2, 0.02)
  ok(b.st.find == "wolf  pelt" and b.st.view == "search", "the box emptied: the search stays until Enter")
  enter(b.box)
  ok(b.st.find == "" and b.st.view == "zone", "Enter on the empty box clears the search and the view goes back (" .. tostring(b.st.view) .. ")")
  -- a command still writes the box (a zone picked, the window opened fresh): the state's own setFind
  b.st:setFind("boar")
  ok(b.box.text == "boar" and b.o.wrote == 1 and b.o.pending == false, "a command's search is written into the box, and nothing waits")
  -- the text the addon writes itself (user == false) never waits for Enter
  b.box:SetText("stag")
  eq(b.o.pending, false, "a text set by the addon is not the player's typing: nothing waits")
end

t.done("hubsearch_mock")
