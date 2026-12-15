-- The shell's review fixes S1 to S10 (notes/review-wave-c.md, 2026-11-21): the whole addon loaded in .toc order on the
-- shared stand-in client, with no stand-in of any contract (as wavec_mock.lua). What a closed window opens on (S1 to
-- S3, one rule: Win.openOn), the zone list's filter box and the keyboard (S4), the popup contract (S5, S6), the search
-- view's way back (S7), a failing view's tries and its error (S8), the character's ticker only under the map (S9),
-- nothing painted while the interface is hidden (S10).
--   luajit tests/lua/shellfix_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
_G.C_Texture = { GetAtlasInfo = function(a) if a == "QuestBG-Parchment" or a == "questnormal" or a == "questturnin" then return { width = 32, height = 32 } end end }
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W = NS.Window
local st = W.state

local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
local function shown() return W.frame() ~= nil and W.frame():IsShown() == true end
local function close() W.toggle(false) client.run(0.1) end
local QUEST = 840                -- Conscript of the Horde (wavec_mock's quest)

W.toggle(true)
ok(shown(), "the window opens")
local b = W.built()
local here0 = st.zone
ok(type(here0) == "string", "a plain open shows the character's zone (" .. tostring(here0) .. ")")
local other
for _, z in ipairs({ "m1413", "m1411", "m1412" }) do if z ~= here0 and NS.Panel.zoneRec(z, W.env()) then other = other or z end end
ok(other ~= nil, "another zone to pick (" .. tostring(other) .. ")")

-- ============================================================ S1: a view asked for opens on it, whatever was left
W.showView("all")
close()
ok(not shown() and st.view == "all", "S1: closed in All quests (the state still says all)")
client.slash("table")
ok(shown() and st.view == "all" and W.currentView().key == "all", "S1: /candle table after closing in All quests: All quests (" .. tostring(st.view) .. ")")
close()
client.slash("level")
ok(shown() and st.view == "level", "S1: /candle level: At my level (" .. tostring(st.view) .. ")")
close()
W.showView("level")
ok(shown() and st.view == "level", "S1: showView with the window closed opens on that view")
close()
client.slash("find scarlet")
ok(shown() and st.view == "search" and st.find == "scarlet" and b.search.text == "scarlet",
  "S1: /candle find <text>: the Search view with the text (" .. tostring(st.view) .. ", \"" .. tostring(st.find) .. "\")")
close()
client.slash("find scarlet")
ok(shown() and st.view == "search" and st.find == "scarlet", "S1: /candle find after closing in Search: Search again")
close()
-- what a plain open shows: fresh, whatever was asked or left
W.showView("all"); W.openQuest(QUEST)
ok(st.view == "all" and st.open == true, "fresh: All quests with a quest beside it")
W.zoomTo(2)
close()
st:setView("all")                -- an ask while closed ...
W.toggle()                       -- ... forgotten by a plain open (/candle, the minimap button, the key binding)
ok(st.view == "zone" and st.open == false and st.find == "" and st.filter == false and st.zone == here0 and st.picked == false,
  "fresh: a plain open is the character's zone, the Zone view, nothing open, no search, no filter")
local mv = W.mapView()
ok(mv and mv.zoom == 1, "fresh: the whole map at 1x (" .. tostring(mv and mv.zoom) .. ")")
close()
W.toggle(true)
ok(st.view == "zone", "fresh: the asks were forgotten by that open (a later toggle(true) is fresh too)")
close()
st:setView("all")
close()                          -- a close with nothing shown forgets the asks too? (the window is closed: no OnHide)
W.toggle(true)
ok(st.view == "all", "an ask while closed is kept until the next open")
close()
W.openOn({ view = "all", quest = QUEST })
ok(shown() and st.view == "all" and st.open == true and st.sel == QUEST and W.view.host.column == true,
  "openOn{ view, quest }: the view with the quest box beside it")
close()
W.openHere(true)
ok(st.view == "zone" and st.open == false, "the map / quest log key's open: fresh")
close()

-- ============================================================ S2: a quest or a zone asked for, never the view left
W.showView("all")
close()
client.slash("look quest " .. QUEST)
ok(shown() and st.view == "zone" and st.open == true and st.sel == QUEST,
  "S2: /candle look quest after closing in All quests: the Zone view with the quest's box (" .. tostring(st.view) .. ")")
close()
W.showView("all")
close()
ok(W.openQuest(QUEST) == true and st.view == "zone" and st.sel == QUEST, "S2: openQuest with the window closed: the Zone view, the box")
close()
W.showView("all")
close()
ok(W.openZone(other) == true and st.view == "zone" and st.zone == other, "S2: openZone with the window closed: that zone in the Zone view")
close()
W.showView("all")
close()
ok(W.openZone(other, { x = 50, y = 40 }) == true, "openZone with a place, closed")
mv = W.mapView()
ok(mv and math.abs(mv.zoom - 2) < 1e-6, "S2: the place asked for is zoomed to after the fresh 1x (" .. tostring(mv and mv.zoom) .. ")")
close()
-- a quest place on the minimap / a giver on the game's map, the way those files call
W.showView("all")
close()
st:openQuest(QUEST, other)
W.toggle(true, true)
ok(st.view == "zone" and st.open == true and st.sel == QUEST, "S2: state:openQuest then toggle(true, true) (the minimap's way): the quest in the Zone view")
close()
W.showView("all")
W.openQuest(QUEST)
close()
W.toggle(true, true)
ok(st.view == "zone" and st.open == false, "S2: toggle(true, true) with nothing asked: fresh, not the view and the quest left at the close")
close()
W.toggle(true)
local mk = (W.view.markers or {})[1]
ok(mk ~= nil, "a mark on the map to open")
W.showView("all")
close()
ok(NS.WorldMap.openMarker(mk, nil) == "window", "a giver mark opened with no zone (the game's map's way)")
ok(st.view == "zone" and st.filter ~= false, "S2: its filter in the Zone view (" .. tostring(st.view) .. ")")
W.showView("all")
NS.WorldMap.openMarker(mk, nil)
ok(st.view == "zone" and st.filter ~= false, "S2: the same with the window shown in All quests: the Zone view")
close()

-- ============================================================ S3: the search box's late timer
W.toggle(true)
local box = b.search
box.text = "boar"
box.scripts.OnTextChanged(box, true)
ok(st.find == "", "S3: typed, not committed yet (0.15 s)")
close()
client.tick(1)
ok(st.find == "", "S3: the window closed before the timer: nothing committed while closed")
W.toggle()
ok(st.view == "zone" and st.find == "", "S3: the next plain open is fresh")
close()
st:setFind("wolf")               -- a search committed while closed by anyone but an ask with a view
W.toggle(true)
ok(st.view == "zone" and st.find == "", "S3: a search text alone while closed is not an ask")
close()

-- ============================================================ S4: the zone list's filter box and the keyboard
W.toggle(true)
local fb = b.pickFind.box
local focused = 0
rawset(fb, "SetFocus", function() focused = focused + 1 end)
b.zoneB.scripts.OnClick(b.zoneB)
ok(st.picker == true and focused == 0, "S4: the zone list opens without taking the keyboard")
ok(type(fb.scripts.OnMouseDown) == "function", "S4: the box has a click handler")
fb.scripts.OnMouseDown(fb, "LeftButton")
ok(focused == 1, "S4: a click in the box gives it the keyboard")
local z0 = st.zone
fb.text = ""
fb.scripts.OnEnterPressed(fb)
ok(st.zone == z0 and st.picker == true, "S4: Enter with nothing typed picks nothing, the list stays")
fb.text = "   "
fb.scripts.OnEnterPressed(fb)
ok(st.zone == z0 and st.picker == true, "S4: Enter with only spaces: nothing either")
fb.text = ""
fb.scripts.OnEscapePressed(fb)
ok(st.picker == false, "S4: Escape (empty box) still closes the list")
close()

-- ============================================================ S5: no popup while the window is closed
local pop = CreateFrame("Frame", nil, UIParent)
local okP, why = W.popup(pop, function() end)
ok(okP == false and type(why) == "string" and b.catcher:IsShown() ~= true and W.popupShown() == nil,
  "S5: popup with the window closed: refused (" .. tostring(why) .. "), no catcher over the game")

-- ============================================================ S6: onClose exactly once, every case
W.toggle(true)
local calls = {}
local function rec(name) return function(why2) calls[#calls + 1] = name .. ":" .. tostring(why2) end end
local A = CreateFrame("Frame", nil, UIParent)
local B = CreateFrame("Frame", nil, UIParent)
local C = CreateFrame("Frame", nil, UIParent)
local function count(name) local n = 0 for _, c in ipairs(calls) do if c:match("^" .. name .. ":") then n = n + 1 end end return n end
-- the same frame again: the old onClose once ("replaced"), the new one at the close
ok(W.popup(A, rec("a1")) == true, "S6: A shown")
ok(W.popup(A, rec("a2")) == true and count("a1") == 1 and calls[1] == "a1:replaced", "S6: A again with a new onClose: the old one called once (replaced)")
W.popupClose()
ok(count("a1") == 1 and count("a2") == 1 and A.shown == false, "S6: closed: the new onClose once, the old not again")
-- an onClose that opens another popup: queued until the closing is done, then closed by the popup asked first
calls = {}
W.popup(A, function(why2) calls[#calls + 1] = "a:" .. why2; W.popup(C, rec("c")) end)
W.popup(B, rec("b"))
ok(W.popupShown() == B and B.shown == true, "S6: B asked while A's onClose opened C: B is the popup")
ok(count("a") == 1 and count("c") == 1 and C.shown == false, "S6: A's onClose once, C (queued, then closed by B) once (" .. table.concat(calls, " ") .. ")")
W.popupClose()
ok(count("b") == 1 and W.popupShown() == nil and b.catcher:IsShown() ~= true, "S6: B closed once, no popup, no catcher")
-- an onClose that opens a popup while the window closes: refused, never shown, the next open has none
calls = {}
local cRes
W.popup(A, function(why2) calls[#calls + 1] = "a:" .. why2; cRes = W.popup(C, rec("c")) end)
close()
ok(count("a") == 1 and calls[1] == "a:window hidden" and cRes == false and count("c") == 0, "S6: closing the window: A once, C refused ("
  .. table.concat(calls, " ") .. ")")
W.toggle(true)
ok(W.popupShown() == nil and C.shown == false and b.catcher:IsShown() ~= true, "S6: the next open has no popup")
-- an onClose opening a popup from a plain popupClose: the queued one shows once the closing is done
calls = {}
W.popup(A, function(why2) calls[#calls + 1] = "a:" .. why2; W.popup(C, rec("c")) end)
W.popupClose()
ok(W.popupShown() == C and C.shown == true and b.catcher:IsShown() == true, "S6: a popup opened from an onClose shows after it")
W.popupClose()
ok(count("a") == 1 and count("c") == 1, "S6: each onClose once")
-- a frame hidden by its owner: closed as a popup, the catcher goes
calls = {}
W.popup(A, rec("a"))
A:Hide()
ok(count("a") == 1 and calls[1] == "a:hidden by its owner" and W.popupShown() == nil and b.catcher:IsShown() ~= true,
  "S6: hidden by its owner: onClose once, the catcher hidden (" .. tostring(calls[1]) .. ")")
-- hidden only with its parent (the interface hidden: still IsShown): not closed
W.popup(A, rec("a"))
A.scripts.OnHide(A)
ok(W.popupShown() == A and count("a") == 1, "S6: an OnHide while still shown (its parent hidden): the popup stays")
-- popupClose(frame): only that frame
ok(W.popupClose(B) == false and W.popupShown() == A, "S6: popupClose(another frame): nothing closed")
ok(W.popupClose(A, "mine") == true and calls[2] == "a:mine" and W.popupShown() == nil, "S6: popupClose(its frame, why): closed, onClose(why)")
ok(W.popupClose(A) == false and count("a") == 2, "S6: and not again")
-- an onClose that calls popupClose itself: no second call
calls = {}
W.popup(A, function(why2) calls[#calls + 1] = "a:" .. why2; W.popupClose() end)
b.catcher.scripts.OnClick(b.catcher)
ok(count("a") == 1 and calls[1] == "a:outside", "S6: an onClose calling popupClose: once")
-- the zone list and the Marks menu still go through it
b.zoneB.scripts.OnClick(b.zoneB)
ok(st.picker == true and W.popupShown() == b.picker, "the zone list is the popup")
st:closePicker()
ok(W.popupShown() == nil and b.catcher:IsShown() ~= true, "closed by the state: no popup, no catcher")
W.marksMenu(true)
ok(select(2, W.popupShown()) == "marks", "the Marks menu is the popup")
W.marksMenu(false)
ok(W.popupShown() == nil and b.catcher:IsShown() ~= true, "the Marks menu closed: no popup, no catcher")
close()

-- ============================================================ S7: the Search chip remembers the view it left
W.toggle(true)
W.showView("all")
W.setFind("scarlet")
ok(st.view == "search", "S7: a search from All quests shows Search")
W.showView("all")
W.showView("search")
W.setFind("")
ok(st.view == "all", "S7: All quests, Search by its chip, the text cleared: All quests again (" .. tostring(st.view) .. ")")
close()

-- ============================================================ S8: a failing view: one try per showing, its error goes
W.toggle(true)
local builds = 0
W.registerView({ key = "s8", title = "S8", order = 200, build = function() builds = builds + 1; error("no frame for you") end })
W.showView("s8")
W.paint(); W.paint(); W.paint()
ok(builds == 1, "S8: one try for one showing, however many paints (" .. builds .. ")")
local info
for _, v in ipairs(W.views()) do if v.key == "s8" then info = v end end
ok(info and info.err and info.err:find("no frame for you", 1, true), "S8: its error kept")
W.showView("zone"); W.showView("s8")
ok(builds == 2, "S8: shown again: tried again (" .. builds .. ")")
W.showView("zone"); W.showView("s8"); W.showView("zone"); W.showView("s8")
ok(builds == 3, "S8: no more than " .. W.VIEW_TRIES .. " tries in all (" .. builds .. ")")
local bad = true
W.registerView({ key = "s8b", title = "S8b", order = 201, build = function(p) return CreateFrame("Frame", nil, p) end,
  paint = function() if bad then error("paint once") end end })
W.showView("s8b")
for _, v in ipairs(W.views()) do if v.key == "s8b" then info = v end end
ok(info and info.err and info.err:find("paint once", 1, true), "S8: a paint that fails: its error")
bad = false
W.paint()
for _, v in ipairs(W.views()) do if v.key == "s8b" then info = v end end
ok(info and info.err == nil, "S8: a later paint that goes through: the error is cleared (" .. tostring(info and info.err) .. ")")
W.showView("zone")
close()

-- ============================================================ S9: the character's ticker only under the map
W.toggle(true)
client.run(0.5)
local t0 = W.youTicks
client.run(0.5)
ok(W.youTicks > t0 and W.view.ticking == true, "S9: the Zone view: the ticker runs (" .. (W.youTicks - t0) .. ")")
W.showView("all")
t0 = W.youTicks
client.run(1)
ok(W.youTicks == t0 and W.view.ticking == false, "S9: another view covers the map: no tick (" .. (W.youTicks - t0) .. ")")
W.showView("zone")
t0 = W.youTicks
client.run(0.5)
ok(W.youTicks > t0 and W.view.ticking == true, "S9: back to the Zone view: it ticks again")
W.showView("all")
close()
W.toggle()
t0 = W.youTicks
client.run(0.5)
ok(W.youTicks > t0, "S9: a fresh open (the Zone view) ticks")
close()

-- ============================================================ S10: the interface hidden: nothing shown again
local H = { show = 0, hide = 0 }
W.registerView({ key = "s10", title = "S10", order = 210, build = function(p) return CreateFrame("Frame", nil, p) end,
  onShow = function() H.show = H.show + 1 end, onHide = function() H.hide = H.hide + 1 end })
W.toggle(true)
W.showView("s10")
ok(H.show == 1, "S10: the view shown")
local f = W.frame()
rawset(f, "IsVisible", function() return false end)
f.scripts.OnHide(f)              -- Alt+Z: the window still IsShown, not visible
ok(H.hide == 1 and shown(), "S10: the interface hidden: the view told it is hidden, the window still 'shown'")
client.fire("QUEST_LOG_UPDATE")
client.run(1)
W.paint()
ok(H.show == 1, "S10: a game event and a paint while hidden: the view is not shown again (" .. H.show .. ")")
rawset(f, "IsVisible", function() return true end)
f.scripts.OnShow(f)
client.run(0.2)
ok(H.show == 2 and W.currentView().key == "s10", "S10: the interface shown again: the view shown again, told once (" .. H.show .. ")")
W.showView("zone")
close()

-- ============================================================ the window's status lines name what it saw (read by the
-- tests; /candle view no longer prints them, M1-055)
local all = table.concat(W.statusLines(), "\n")
ok(all:find("popup: none open", 1, true) and all:find("refused ", 1, true) and all:find("hidden by its owner ", 1, true),
  "status lines: the popup line with refused / queued / hidden by its owner")
ok(all:find("opens: ", 1, true) and all:find(" fresh, ", 1, true), "status lines: an opens line (fresh / asked)")
local said = {}
local P = NS.print
NS.print = function(x) said[#said + 1] = x end
W.statusCommand("")
NS.print = P
local alone = table.concat(said, "\n")
ok(alone:find("view: /candle view full", 1, true) and not alone:find("popup: none open", 1, true), "/candle view alone: the usage, no status (M1-055)")

local errs = caughtLines()
ok(#errs == 0, "NS.caught recorded nothing (" .. #errs .. ": " .. tostring(errs[1]) .. ")")

t.done("shellfix_mock")
