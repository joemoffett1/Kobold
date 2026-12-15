-- The quest page's actions and its extra lines (the QUEST item, notes/actions.md) against the shared stand-in client,
-- every file of the .toc loaded: Track / Stop tracking (the game's own state, read back; Candle's own set only when
-- the calls are missing or raise, for the session), Share (the game's function, else the documented calls with the
-- selection read back and put back; greyed with its reason), Abandon (only ever the game's own confirmation, for
-- the quest the GAME has marked), the bar at the foot of the page, the quest's own description, timer and money,
-- (and /candle quest status until M1-055 removed it). Above all: nothing reaches the game without a click (every event the addon registered,
-- every slash command, every timer and every hover is run with nothing changed in the game), and the buttons are
-- pressed through their own OnClick scripts.
--   luajit tests/lua/actions_mock.lua KoboldsCandle
-- Every stand-in below is shaped like the wiki's / Blizzard's source's description of the call; NONE has been seen on
-- Forever. They live in this file; the shared client gained nothing.
local here = (arg[0]:match("^(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local dir = arg[1] or (here .. "../../KoboldsCandle")
local t = client.checker()
local KEY = "Testtroll-Stand In"

-- the .toc's files, in order
local files = {}
do
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end

-- ---- the stand-in's quest-page calls -------------------------------------------------------------------------------
local W            -- the world these answer from
local acted        -- every call that changes the game, in order: { name, args, sel (the selected quest then), ret }
local MINE = { "QuestMapQuestOptions_TrackQuest", "QuestMapQuestOptions_ShareQuest", "QuestMapQuestOptions_AbandonQuest",
  "QuestLogPushQuest", "StaticPopup_Show", "StaticPopup_Hide", "StaticPopup_Visible", "StaticPopupDialogs", "IsInGroup",
  "InCombatLockdown", "GetQuestLogQuestText", "GetQuestTimers", "GetQuestIndexForTimer", "GetNumGroupMembers",
  "GetAbandonQuestName", "IsQuestWatched", "AcceptQuest", "CompleteQuest", "GetQuestReward", "ConfirmAcceptQuest",
  "SelectAvailableQuest", "SelectActiveQuest", "SelectGossipAvailableQuest", "SelectGossipActiveQuest",
  "SelectQuestLogEntry", "AbandonQuest", "C_SuperTrack", "UiMapPoint",
  "ChatEdit_InsertLink", "ChatEdit_GetActiveWindow", "IsShiftKeyDown", "GetItemInfo", "ChatFrameUtil", "IsModifiedClick" }

local function world()
  return { watch = { [840] = true }, selected = 842, pushable = { [840] = true, [784] = true, [842] = false },
    group = true, combat = false, refuse = false, raise = false, popupFails = false,
    texts = { [2] = "Join the Horde's army at Razor Hill.", [3] = "Kill the Kul Tiras sailors.", [5] = "Report to the Crossroads." },
    ignoreIndex = false, allowed = { [842] = { 600, 100 } }, money = { [784] = 1500 },
    selectRefuses = false, async = false, pend = {}, items = nil, itemNames = { [2589] = "Linen Cloth" },
    markFollowsSelection = false }
end

local function rec(name, fn)
  return function(...)
    local a = { name = name, args = { ... }, sel = W.selected }
    acted[#acted + 1] = a
    a.ret = fn(...)
    return a.ret
  end
end
local function count(name)
  local n = 0
  for _, a in ipairs(acted) do if a.name == name then n = n + 1 end end
  return n
end
local function last(name)
  for i = #acted, 1, -1 do if acted[i].name == name then return acted[i] end end
end
local function names()
  local t2 = {}
  for _, a in ipairs(acted) do t2[#t2 + 1] = a.name end
  return table.concat(t2, ",")
end

local function stand(S)
  local Q = C_QuestLog
  local function idxOf(id) for i, e in ipairs(S.log) do if e.id == id then return i end end end
  local function idAt(i) local e = S.log[i] return e and e.id end
  local function fire() client.fire("QUEST_WATCH_LIST_CHANGED") end
  local function change(id, on)
    if W.raise then error(W.raise == true and "blocked" or W.raise) end
    if W.refuse then return end
    if W.async then W.pend[#W.pend + 1] = { id, on } return end
    W.watch[id] = on or nil
    fire()
  end
  W.flush = function()                       -- the game's state follows a moment later (W.async)
    for _, p in ipairs(W.pend) do W.watch[p[1]] = p[2] or nil end
    W.pend = {}
  end
  Q.GetQuestWatchType = function(id) return W.watch[id] and 0 or nil end
  Q.AddQuestWatch = rec("AddQuestWatch", function(id) change(id, true) end)
  Q.RemoveQuestWatch = rec("RemoveQuestWatch", function(id) change(id, false) end)
  _G.QuestMapQuestOptions_TrackQuest = rec("TrackQuest", function(id)
    if W.toggleRaises then error("toggle blocked") end
    change(id, not W.watch[id])
  end)
  Q.GetSelectedQuest = function() return W.selected end
  Q.SetSelectedQuest = rec("SetSelectedQuest", function(id)
    if W.selectRefuses then return end
    W.selected = id
    if W.markFollowsSelection then W.abandonMark = id end
  end)
  Q.IsPushableQuest = function(id) return W.pushable[id] == true end
  _G.IsInGroup = function() return W.group end
  _G.InCombatLockdown = function() return W.combat end
  _G.QuestMapQuestOptions_ShareQuest = rec("ShareQuest", function(id) end)
  _G.QuestLogPushQuest = rec("QuestLogPushQuest", function(idx) end)
  Q.SetAbandonQuest = rec("SetAbandonQuest", function() W.abandonMark = W.selected end)
  Q.GetAbandonQuest = function() return W.abandonMark or 0 end
  Q.GetAbandonQuestItems = function() return W.items end
  C_Item.GetItemNameByID = function(id) return W.itemNames[id] end
  Q.AbandonQuest = rec("AbandonQuest", function() error("Candle must never abandon") end)
  _G.QuestMapQuestOptions_AbandonQuest = rec("AbandonPage", function(id)
    -- (as Blizzard's source reads; not recorded for Forever) select, mark, show, put the selection back
    local old = W.selected
    W.selected = id
    W.abandonMark = W.abandonPageMarks or id
    if W.abandonPageRaises then error("QuestUtils_GetQuestName missing") end
    W.popup = "ABANDON_QUEST"
    W.selected = old
  end)
  -- the game's dialogs; their yes handler is recorded (Candle must never answer the popup)
  _G.StaticPopupDialogs = { ABANDON_QUEST = { text = "Abandon \"%s\"?", OnAccept = rec("PopupYes", function() end) },
    ABANDON_QUEST_WITH_ITEMS = { text = "%s %s", OnAccept = rec("PopupYes", function() end) } }
  _G.StaticPopup_Show = rec("StaticPopup_Show", function(which, title)
    if W.popupFails then return nil end
    W.popup = which
    W.popupTitle = title
    return { which = which, title = title }
  end)
  _G.StaticPopup_Hide = rec("StaticPopup_Hide", function(which) if W.popup == which then W.popup = nil end end)
  _G.StaticPopup_Visible = function(which) return W.popup == which and which or nil end
  -- reading: the quest's text by log index (W.ignoreIndex: the selected quest's whatever the index)
  _G.GetQuestLogQuestText = function(i)
    local at = i
    if W.ignoreIndex or at == nil then at = idxOf(W.selected) end
    local d = at and W.texts[at]
    if not d then return nil, nil end
    return d, "objectives " .. tostring(idAt(at))
  end
  Q.GetTimeAllowed = function(id) local a = W.allowed[id] if a then return a[1], a[2] end return nil end
  Q.GetRequiredMoney = function(id) return W.money[id] or 0 end
  Q.GetMaxNumQuestsCanAccept = function() return 40 end
  -- everything else that would change the game: recorded, so a sweep sees it (none may ever be called)
  for _, n in ipairs({ "AcceptQuest", "CompleteQuest", "GetQuestReward", "ConfirmAcceptQuest", "SelectAvailableQuest",
    "SelectActiveQuest", "SelectGossipAvailableQuest", "SelectGossipActiveQuest", "SelectQuestLogEntry", "AbandonQuest" }) do
    _G[n] = rec(n, function() end)
  end
  C_GossipInfo.SelectOption = rec("C_GossipInfo.SelectOption", function() end)
  C_GossipInfo.SelectAvailableQuest = rec("C_GossipInfo.SelectAvailableQuest", function() end)
  C_GossipInfo.SelectActiveQuest = rec("C_GossipInfo.SelectActiveQuest", function() end)
  -- the chat link (Game.chatLink, the tabs' review MF1): a chat box open and Shift held when W.armed, so only the
  -- absence of a click keeps the link out of the box
  _G.IsShiftKeyDown = function() return W.armed == true end
  _G.ChatEdit_GetActiveWindow = function() return W.armed and { GetText = function() return "" end } or nil end
  _G.ChatEdit_InsertLink = rec("ChatEdit_InsertLink", function(link) return true end)
  -- M1-086: the assumed current layout too (the helper asks it first), and the game's link modifier
  _G.IsModifiedClick = function(what) return what == "CHATLINK" and W.armed == true end
  _G.ChatFrameUtil = { GetActiveWindow = _G.ChatEdit_GetActiveWindow, GetLastActiveWindow = _G.ChatEdit_GetActiveWindow,
    InsertLink = rec("ChatFrameUtil.InsertLink", function(link) return true end) }
  -- and the game has the item, so a link could be made (only while armed: nothing else of the addon is changed)
  _G.GetItemInfo = function(id)
    if not W.armed then return nil end
    return "Linen Cloth", "|cffffffff|Hitem:" .. tostring(id) .. "::::::::|h[Linen Cloth]|h|r"
  end
  -- the game's own map pin and every super-track call, whatever its name (S27, review SF3: as pinsworld_mock's stand)
  C_Map.SetUserWaypoint = rec("C_Map.SetUserWaypoint", function() end)
  C_Map.ClearUserWaypoint = rec("C_Map.ClearUserWaypoint", function() end)
  _G.C_SuperTrack = setmetatable({}, { __index = function(_, k)
    return rec("C_SuperTrack." .. tostring(k), function() end)
  end })
  _G.UiMapPoint = { CreateFromCoordinates = rec("UiMapPoint.CreateFromCoordinates", function(m, x, y)
    return { uiMapID = m, position = { x = x, y = y } }
  end) }
end

local function boot(o)
  o = o or {}
  for _, n in ipairs(MINE) do _G[n] = nil end
  client.install(o.state)
  client.events.QUEST_WATCH_LIST_CHANGED = true
  client.events.QUEST_WATCH_UPDATE = true
  W = world()
  for k, v in pairs(o.world or {}) do W[k] = v end
  acted = {}
  stand(client.state)
  for _, path in ipairs(o.without or {}) do client.without(path) end
  KoboldsCandleDB = o.db
  client.load(dir, files)
  client.login()
  return KoboldsCandleNS
end

local function errorsSaid()
  for _, l in ipairs(client.chat) do
    if l:find("an error while", 1, true) or l:find("could not start", 1, true) or l:find("failed", 1, true) then return l end
  end
  return nil
end

-- a stand-in host frame for the bar (the real foot of the quest box is Panel.lua's, another item's)
local function newBar(NS)
  local host = { changed = 0 }
  local parent = CreateFrame("Frame", nil, UIParent)
  local bar = NS.QuestSheet.actions(parent, { changed = function() host.changed = host.changed + 1 end })
  return bar, host, parent
end
-- a press of one of the bar's buttons, through the button's own OnClick script (as the game would)
local function press(bar, key, button)
  local b = bar.btn[key]
  local fn = b.scripts and b.scripts.OnClick
  if type(fn) ~= "function" then error("the " .. key .. " button has no OnClick script") end
  fn(b, button or "LeftButton")
end

-- ===================================================================================================================
-- 1. Nothing happens without a click: every event the addon registered, every slash command, every timer, every
--    hover; the window and its quest box, a painted bar, the status probe
-- ===================================================================================================================
local NS = boot()
local env = NS.env()
t.ok(env.tracked and env.tracked[840] == true and env.tracked[784] == nil, "env.tracked: the game's tracked quest")
t.eq(env.trackSrc, "game", "trackSrc: game")
t.eq(env.logCap, 40, "env.logCap from GetMaxNumQuestsCanAccept")
if NS.Window and type(NS.Window.open) == "function" then pcall(NS.Window.open, 840) end
local bar, host = newBar(NS)
local h = bar:paint(840, NS.env(), 320)
W.armed = true                                    -- Shift held and the chat box open for the whole sweep
-- every event any frame registered, with no argument and with a held quest's id
local evs = {}
for _, f in ipairs(client.frames) do
  for e in pairs(f.events or {}) do evs[e] = true end
end
local evList = {}
for e in pairs(evs) do evList[#evList + 1] = e end
table.sort(evList)
t.ok(#evList >= 15, "the sweep found the registered events (" .. #evList .. ")")
for _, e in ipairs(evList) do
  pcall(client.fire, e)
  pcall(client.fire, e, 840)
  pcall(client.fire, e, 784, true, 1)
end
-- every slash command (the words /candle help lists), with nothing and with a few common words after it
client.chat = {}
client.slash("help")
local words = {}
for _, l in ipairs(client.chat) do
  local w = l:match("/candle (%S+)")
  if w then words[#words + 1] = w end
end
t.ok(#words >= 5, "the sweep found the slash commands (" .. #words .. ")")
local slashRuns = 0
for _, w in ipairs(words) do
  for _, rest in ipairs({ "", "status", "on", "off", "840", "track game", "all", "link", "suggest", "figures" }) do
    pcall(client.slash, w .. " " .. rest)
    slashRuns = slashRuns + 1
  end
end
pcall(client.slash, "")
pcall(client.slash, "hub link")                -- M1-086: the read-out word, named (a sub-word)
-- every timer and every frame's OnUpdate for a while, then every hover (OnEnter / OnLeave of every frame)
client.run(45, 0.5)
local hovers = 0
local snapshot = {}
for _, f in ipairs(client.frames) do snapshot[#snapshot + 1] = f end
for _, f in ipairs(snapshot) do
  local en, le = f.scripts and f.scripts.OnEnter, f.scripts and f.scripts.OnLeave
  if type(en) == "function" then pcall(en, f) hovers = hovers + 1 end
  if type(le) == "function" then pcall(le, f) end
end
t.ok(hovers > 3, "the sweep hovered frames (" .. hovers .. ")")
bar:paint(840, NS.env(), 320)
for _, key in ipairs({ "abandon", "share", "track" }) do
  pcall(bar.btn[key].scripts.OnEnter, bar.btn[key])
  pcall(bar.btn[key].scripts.OnLeave, bar.btn[key])
  press(bar, key, "RightButton")                 -- the button answers the left button only
end
-- (M1-096) every key binding's function (Bindings.xml: the toggle, the wiki key) and the wiki menu's two rows, the copy
-- box: they open our window, a page of ours, a box of ours, and nothing in the game (Shift is held: no link either)
local bindings = 0
for k, fn in pairs(_G) do
  if type(k) == "string" and k:match("^KoboldsCandle_") and type(fn) == "function" then
    pcall(fn) pcall(fn) bindings = bindings + 1
  end
end
t.ok(bindings >= 2, "the sweep pressed every key binding's function (" .. bindings .. ")")
do
  local WM = NS.WikiMenu
  if t.ok(type(WM) == "table", "the wiki menu is loaded") then
    local Win = NS.Window
    if not Win.frame():IsShown() then pcall(Win.toggle, true) end
    for _, s in ipairs({ WM.subject("creature", 3143, "x"), WM.subject("item", 2589), WM.subject("quest", 788), WM.subject("object", 1617, "y") }) do
      pcall(WM.open, s) pcall(WM.press, "copy") pcall(WM.closeCopy, "test")
      pcall(WM.open, s) pcall(WM.press, "open")
      pcall(WM.underMouse)
    end
  end
end
client.slash("quest status")
t.eq(#acted, 0, "nothing changed in the game without a click: " .. #evList .. " events, " .. slashRuns
  .. " slash commands, timers, " .. hovers .. " hovers, right clicks (" .. names() .. ")")
t.ok(W.popup == nil and W.abandonMark == nil and W.selected == 842 and W.watch[840] == true and W.watch[784] == nil,
  "the game's state untouched: no popup, no mark, the selection and the tracked quests as they were")
local function links() return count("ChatEdit_InsertLink") + count("ChatFrameUtil.InsertLink") end
t.eq(links(), 0, "the chat link: nothing put in the open chat box by the sweep, Shift held throughout")
-- and the stand-in does see a link going in (the helper itself, as a row's shift-click calls it)
t.ok(NS.Game.chatLink(2589) == true and links() == 1, "the chat link: the stand-in records the helper's insert")
W.armed = false
t.ok(NS.Game.chatLink(2589) == false and links() == 1, "the chat link: Shift up, no box: nothing put in")
acted = {}

-- the bar for a held quest
NS = boot()
bar, host = newBar(NS)
h = bar:paint(840, NS.env(), 320)
t.ok(h > 0 and bar.frame:IsShown(), "a held quest: the bar shows, height " .. tostring(h))
local v = bar.view
t.ok(v.order[1] == "abandon" and v.order[2] == "share" and v.order[3] == "track", "the game's order: Abandon, Share, Track")
t.eq(v.buttons.track.label, "Stop tracking", "a tracked quest: Stop tracking")
t.ok(v.buttons.abandon.enabled and v.buttons.share.enabled and v.buttons.track.enabled, "all three usable in a party, out of combat")
local K = NS.Skin
local function anchor(b) local s = K.state[b] return s and s.fs and s.fs.point end
t.ok(anchor(bar.btn.abandon)[1] == "TOPLEFT" and anchor(bar.btn.share)[1] == "TOP" and anchor(bar.btn.track)[1] == "TOPRIGHT",
  "the buttons placed by anchors (left, middle, right)")
t.eq(bar:paint(784, NS.env(), 320) > 0 and bar.view.buttons.track.label, "Track", "an untracked quest: Track")
t.eq(bar:paint(788, NS.env(), 320), 0, "a quest not held: height 0")
t.ok(not bar.frame:IsShown() and bar.view.shown == false, "a quest not held: hidden")
t.eq(bar:paint(nil, NS.env(), 320), 0, "no quest: 0")
KoboldsCandleDB.chars["Alt-Stand In"] = { side = "H", level = 5, done = "1" }
t.eq(bar:paint(840, NS.env("Alt-Stand In"), 320), 0, "another character's view: no bar")
press(bar, "track")
t.eq(#acted, 0, "a press with no held quest shown does nothing")

-- (the status lines, /candle quest status and Game.questStatus, were removed by M1-055)
client.slash("quest status")
t.eq(#acted, 0, "/candle quest status (now a name search) changed nothing")
t.ok(NS.Game.questStatus == nil, "Game.questStatus is gone (M1-055)")

-- ===================================================================================================================
-- 2. Track: the game's own function, then the C_QuestLog calls; read back; Candle's own set only when the calls are
--    missing or raise (this session); a refusal or a late state stays on the game's state
-- ===================================================================================================================
NS = boot()
bar, host = newBar(NS)
bar:paint(784, NS.env(), 320)
press(bar, "track")
t.eq(names(), "TrackQuest", "Track pressed with the game's own function present: it is called")
t.ok(NS.env().tracked[784] == true and NS.env().trackSrc == "game", "the game's state followed: tracked, src game")
t.eq(bar.view.buttons.track.label, "Stop tracking", "the button follows at once")
t.eq(host.changed, 1, "host.changed after the action")
press(bar, "track")
t.ok(count("TrackQuest") == 2 and NS.env().tracked[784] == nil, "Stop tracking: the same function again, untracked")

NS = boot({ without = { "QuestMapQuestOptions_TrackQuest" } })
local ok, why = NS.Game.track(784, true)
t.ok(ok and why == nil and names() == "AddQuestWatch" and NS.env().tracked[784], "without the game's function: C_QuestLog.AddQuestWatch")
ok = NS.Game.track(840, false)
t.ok(ok and last("RemoveQuestWatch") and NS.env().tracked[840] == nil, "stop: C_QuestLog.RemoveQuestWatch")
ok, why = NS.Game.track(788, true)
t.ok(not ok and #acted == 2, "a quest not held cannot be tracked, nothing called")

-- QA14: the game's own function raises: the documented call is tried, the game's state follows
NS = boot({ world = { toggleRaises = true } })
ok, why = NS.Game.track(784, true)
t.ok(ok and names() == "TrackQuest,AddQuestWatch" and NS.env().tracked[784] and NS.env().trackSrc == "game",
  "QA14: Blizzard's toggle raised: AddQuestWatch was tried and the game's state followed (" .. names() .. ")")

-- QA3: the call answers but nothing changes (a full tracker): NOT a switch; the game is asked again next time
NS = boot({ world = { refuse = true }, without = { "QuestMapQuestOptions_TrackQuest" } })
ok, why = NS.Game.track(784, true)
local e = NS.env()
t.ok(not ok and type(why) == "string" and tostring(why):find("did not take it", 1, true) and not tostring(why):find("own", 1, true),
  "QA3: refused by the game: not ok, says the game did not take it (" .. tostring(why) .. ")")
t.ok(e.trackSrc == "game" and e.tracked[784] == nil and e.tracked[840] == true, "QA3: still the game's state, src game")
local c = KoboldsCandleDB.chars[KEY]
t.ok(c.trackOwn == nil and (c.track == nil or next(c.track) == nil), "QA3: nothing saved as a switch, no own set")
W.refuse = false
local n0 = #acted
ok = NS.Game.track(842, true)
t.ok(ok and #acted > n0 and W.watch[842] == true and NS.env().tracked[842] == true, "QA3: the next press asks the game again, which takes it")
ok = NS.Game.track(840, false)
t.ok(ok and W.watch[840] == nil and NS.env().tracked[840] == nil, "QA3: Stop tracking still reaches the game's tracker")

-- QA3: the state follows a moment late: Candle ends up right without switching
NS = boot({ world = { async = true }, without = { "QuestMapQuestOptions_TrackQuest" } })
ok, why = NS.Game.track(784, true)
t.ok(not ok and NS.env().trackSrc == "game" and NS.env().tracked[784] == nil, "QA3 late: first answer: not shown yet, src game")
W.flush()
client.tick(1.5)
t.ok(NS.env().tracked[784] == true and NS.env().trackSrc == "game", "QA3 late: a second later Candle reads the game's state again: tracked")
t.ok(KoboldsCandleDB.chars[KEY].trackOwn == nil, "QA3 late: nothing switched")
W.async = false
ok = NS.Game.track(784, false)
t.ok(ok and W.watch[784] == nil and NS.env().tracked[784] == nil, "QA3 late: Stop tracking reaches the game")
-- the game's own toggle, late: a second press before the state shows is not sent (two flips would undo the first)
NS = boot({ world = { async = true } })
NS.Game.track(784, true)
ok, why = NS.Game.track(784, true)
t.ok(not ok and count("TrackQuest") == 1 and tostring(why):find("waiting", 1, true), "late toggle: the same press again is not sent twice")
W.flush()
client.tick(3.5)
t.ok(NS.env().tracked[784] == true, "late toggle: the game's state shows tracked in the end")
-- ...and through the watch event alone
NS = boot({ world = { async = true }, without = { "QuestMapQuestOptions_TrackQuest" } })
NS.Game.track(784, true)
W.flush()
client.fire("QUEST_WATCH_LIST_CHANGED")
t.ok(NS.env().tracked[784] == true, "QA3 late: the watch event alone brings the game's state")

-- the calls raise: Candle's own set for the SESSION (not saved as a switch); the own sentence said once (QA16)
NS = boot({ world = { raise = true } })
ok, why = NS.Game.track(784, true)
e = NS.env()
t.ok(ok and type(why) == "string" and tostring(why):find("own", 1, true), "raised: tracked in Candle's own list, why says so")
t.ok(e.trackSrc == "own" and e.tracked[784] == true and e.tracked[840] == true, "raised: src own, the game's tracked quest kept, the new one added")
c = KoboldsCandleDB.chars[KEY]
t.ok(c.trackOwn == nil and c.track[784] == true and c.track[840] == true, "raised: the own set saved per character, the switch not saved")
local n1 = #acted
ok, why = NS.Game.track(840, false)
t.ok(ok and #acted == n1 and NS.env().tracked[840] == nil, "raised: from then on the own set, no game call")
t.ok(why == nil, "QA16: the own-list sentence is said once a session, not on every press (" .. tostring(why) .. ")")
client.reload()
stand(client.state)
client.events.QUEST_WATCH_LIST_CHANGED = true
client.load(dir, files)
client.login()
NS = KoboldsCandleNS
W.raise = false
t.ok(NS.env().trackSrc == "game", "QA3: after /reload the game's state again (the switch was not saved)")
ok = NS.Game.track(842, true)
t.ok(ok and W.watch[842] == true, "QA3: after /reload the game is asked again")
-- QA11: a reason longer than 300 characters does not lose the switch
NS = boot({ world = { raise = string.rep("x", 320) }, without = { "QuestMapQuestOptions_TrackQuest" } })
ok, why = NS.Game.track(784, true)
t.ok(ok and NS.env().trackSrc == "own" and NS.env().tracked[784] == true, "QA11: a 320-character reason: own set, the quest tracked")
ok = NS.Game.track(842, true)
t.ok(ok and NS.env().tracked[842] == true and NS.env().trackSrc == "own", "QA11: the next press is still the own set")
-- the calls missing
NS = boot({ without = { "QuestMapQuestOptions_TrackQuest", "C_QuestLog.AddQuestWatch", "C_QuestLog.RemoveQuestWatch" } })
ok, why = NS.Game.track(784, true)
t.ok(ok and NS.env().trackSrc == "own" and NS.env().tracked[784] and tostring(why):find("neither", 1, true), "calls missing: own set, why names them")
-- no call that reads tracking: own from the start, the game never called; /candle quest track game refused (QA12)
NS = boot({ without = { "C_QuestLog.GetQuestWatchType" } })
t.ok(NS.env().trackSrc == "own" and next(NS.env().tracked) == nil, "no read call: own (empty) set from the start")
ok, why = NS.Game.track(784)
t.ok(ok and #acted == 0 and NS.env().tracked[784] and tostring(why):find("no call that reads", 1, true), "no read call: own set, nothing called")
client.chat = {}
client.slash("quest track game")
t.ok(client.said("no call that reads") and not client.said("follows the game's tracked quests again"),
  "QA12: /candle quest track game refused with the reason")
t.ok(NS.env().trackSrc == "own" and NS.env().tracked[784] == true, "QA12: Candle's own list is kept")
-- QA13: a quest that leaves the log with no QUEST_REMOVED leaves the own set (and is not tracked when taken again)
NS.Game.track(842, true)
local kept
for i, en in ipairs(client.state.log) do if en.id == 842 then kept = table.remove(client.state.log, i) break end end
client.fire("QUEST_LOG_UPDATE")
NS.env()
t.ok(KoboldsCandleDB.chars[KEY].track[842] == nil, "QA13: gone from the log without its event: gone from the saved own set")
client.state.log[#client.state.log + 1] = kept
client.fire("QUEST_LOG_UPDATE")
t.ok(NS.env().tracked[842] == nil, "QA13: taken again later: not tracked from the start")
-- in combat a raise does not switch
NS = boot({ world = { raise = true, combat = true } })
ok, why = NS.Game.track(784, true)
t.ok(not ok and NS.env().trackSrc == "game" and KoboldsCandleDB.chars[KEY].trackOwn == nil, "combat: refused, not switched")
-- the own set is cleaned when a quest leaves the log; trackReset goes back to the game's
NS = boot({ world = { raise = true } })
NS.Game.track(784, true)
NS.Game.track(842, true)
for i, en in ipairs(client.state.log) do if en.id == 842 then table.remove(client.state.log, i) break end end
client.fire("QUEST_REMOVED", 842)
client.fire("QUEST_LOG_UPDATE")
t.ok(KoboldsCandleDB.chars[KEY].track[842] == nil and NS.env().tracked[842] == nil, "abandoned: it leaves the own set")
for i, en in ipairs(client.state.log) do if en.id == 784 then table.remove(client.state.log, i) break end end
client.fire("QUEST_TURNED_IN", 784, 0, 0)
t.ok(KoboldsCandleDB.chars[KEY].track[784] == nil, "handed in: it leaves the own set")
t.ok(NS.Game.trackReset() == true and NS.env().trackSrc == "game", "trackReset: the game's state again")
client.chat = {}
client.slash("quest track game")
t.ok(client.said("follows the game's tracked quests again"), "/candle quest track game")
-- the game tracking by itself (another addon, the tracker) reaches env through its event
NS = boot()
local v0 = NS.envVersion()
W.watch[842] = true
client.fire("QUEST_WATCH_LIST_CHANGED")
t.ok(NS.envVersion() > v0 and NS.env().tracked[842] == true and #acted == 0, "a change in the game's tracker reaches env (no call of ours)")
-- QA17: with only IsQuestWatched and no GetLogIndexForQuestID, a read walks the log once, not once a quest
NS = boot({ without = { "C_QuestLog.GetQuestWatchType", "C_QuestLog.GetLogIndexForQuestID" } })
_G.IsQuestWatched = function(i) return client.state.log[i] and client.state.log[i].id == 840 or false end
for i = 1, 12 do client.state.log[#client.state.log + 1] = { id = 9000 + i, title = "Filler " .. i, level = 5 } end
local calls = 0
local gi = C_QuestLog.GetInfo
C_QuestLog.GetInfo = function(...) calls = calls + 1 return gi(...) end
NS.Game.invalidate()
NS.env()
calls = 0
client.fire("QUEST_LOG_UPDATE")
local eW = NS.env()
local entries = #client.state.log
t.ok(eW.tracked[840] == true and eW.trackSrc == "game", "QA17: IsQuestWatched read by log index")
t.ok(calls <= 2 * entries, "QA17: GetInfo calls for one log update: " .. calls .. " (at most " .. 2 * entries .. " for " .. entries .. " entries)")

-- ===================================================================================================================
-- 3. Share
-- ===================================================================================================================
NS = boot()
bar = newBar(NS)
local function shareCase(label, w, want)
  for k, val in pairs(w) do W[k] = val end
  local id = w.id or 840
  bar:paint(id, NS.env(), 320)
  local b = bar.view.buttons.share
  t.ok(b.enabled == false and b.why == want, "share greyed, " .. label .. ": \"" .. tostring(b.why) .. "\"")
  local n = #acted
  press(bar, "share")
  t.eq(#acted, n, "a press on the greyed Share does nothing (" .. label .. ")")
  local keep = W.flush
  W = world()
  W.flush = keep
end
shareCase("not shareable", { id = 842 }, "This quest cannot be shared.")
shareCase("not in a party", { group = false }, "You are not in a party.")
shareCase("in combat", { combat = true }, "Not during a fight: share it when combat ends.")
-- the tooltip reads combat again, and the button is drawn again when that changes it (QA15)
bar:paint(840, NS.env(), 320)
t.ok(bar.view.buttons.share.enabled, "share usable")
local ks = NS.Skin.state[bar.btn.share]
local paints = 0
local realPaint = ks.paint
ks.paint = function(...) paints = paints + 1 return realPaint(...) end
W.combat = true
bar:tip("share", bar.btn.share)
t.ok(bar.st.share.enabled == false and bar.view.buttons.share.enabled == false, "the tooltip reads combat again and greys")
t.ok(paints > 0, "QA15: the button is drawn again when its state changed (" .. paints .. ")")
press(bar, "share")
t.eq(#acted, 0, "combat began after the paint: the press does nothing")
W.combat = false
paints = 0
bar:tip("share", bar.btn.share)
t.ok(bar.st.share.enabled and paints > 0, "QA15: combat over: usable again and drawn again")
ks.paint = realPaint
bar:paint(840, NS.env(), 320)
press(bar, "share")
t.ok(names() == "ShareQuest" and acted[1].args[1] == 840 and W.selected == 842, "share: the game's own function, selection untouched")
-- without it: select (read back), push, put the selection back
NS = boot({ without = { "QuestMapQuestOptions_ShareQuest" } })
ok, why = NS.Game.share(840)
local push = last("QuestLogPushQuest")
t.ok(ok and push and push.sel == 840 and push.args[1] == 2, "fall back: QuestLogPushQuest with the quest selected and its log index")
t.ok(W.selected == 842 and last("SetSelectedQuest").args[1] == 842, "the previous selection put back")
-- QA2: the game does not select the quest asked for: nothing is pushed
NS = boot({ world = { selectRefuses = true }, without = { "QuestMapQuestOptions_ShareQuest" } })
ok, why = NS.Game.share(840)
t.ok(not ok and count("QuestLogPushQuest") == 0 and W.selected == 842, "QA2: the selection did not follow: not shared, nothing pushed")
t.ok(tostring(why):find("game's own quest log", 1, true), "QA2: the player is sent to the game's quest log (" .. tostring(why) .. ")")
-- the selection cannot be read: refused, nothing changed
NS = boot({ without = { "QuestMapQuestOptions_ShareQuest", "C_QuestLog.GetSelectedQuest" } })
ok, why = NS.Game.share(840)
t.ok(not ok and #acted == 0 and tostring(why):find("cannot be read", 1, true), "selection not readable: not shared, nothing changed")
NS = boot({ without = { "QuestMapQuestOptions_ShareQuest", "QuestLogPushQuest" } })
ok, why = NS.Game.share(840)
t.ok(not ok and #acted == 0, "no share call at all: not shared, nothing changed")
-- the game's own share function raises after moving the selection: it is put back
NS = boot()
_G.QuestMapQuestOptions_ShareQuest = rec("ShareQuest", function(id) W.selected = id error("half way") end)
ok, why = NS.Game.share(840)
t.ok(not ok and W.selected == 842, "the game's share function raised: the selection put back")

-- ===================================================================================================================
-- 4. Abandon: only ever the game's own "are you sure", for the quest the GAME has marked
-- ===================================================================================================================
local function popupFirst()
  -- every mark is followed by a popup the game really showed; the abandon itself is never called
  for i, a in ipairs(acted) do
    if a.name == "SetAbandonQuest" then
      local shown = false
      for j = i + 1, #acted do if acted[j].name == "StaticPopup_Show" and acted[j].ret ~= nil then shown = true end end
      if not shown then return false end
    end
  end
  return count("AbandonQuest") == 0
end
local function hiddenBefore(markName)
  -- a hide of both abandon popups comes before the mark
  local hid = 0
  for _, a in ipairs(acted) do
    if a.name == "StaticPopup_Hide" then hid = hid + 1 end
    if a.name == markName then return hid >= 2 end
  end
  return false
end
NS = boot()
bar, host = newBar(NS)
bar:paint(784, NS.env(), 320)
press(bar, "abandon")
t.ok(names() == "AbandonPage" and acted[1].args[1] == 784 and W.popup == "ABANDON_QUEST", "abandon pressed: the game's own function (it shows its popup)")
t.ok(count("AbandonQuest") == 0 and NS.env().log[784] ~= nil and W.abandonMark == 784, "nothing abandoned by Candle: the quest is still held, marked")
t.eq(host.changed, 1, "host.changed after abandon")
-- QA5: the game's own function raises half way: the selection put back, the popups hidden
NS = boot({ world = { abandonPageRaises = true } })
ok, why = NS.Game.abandon(784)
t.ok(not ok and W.selected == 842 and W.popup == nil and count("StaticPopup_Hide") >= 2,
  "QA5: the game's abandon function raised: not ok, selection put back, popups hidden (" .. names() .. ")")
-- the game's own function marks another quest: the popup is taken away
NS = boot({ world = { abandonPageMarks = 842 } })
ok, why = NS.Game.abandon(784)
t.ok(not ok and W.popup == nil and tostring(why):find("842", 1, true), "the game marked another quest: not ok, its popup taken away (" .. tostring(why) .. ")")
-- without it: hide, select (read back), mark (read back), the game's popup for the marked quest, selection back
NS = boot({ without = { "QuestMapQuestOptions_AbandonQuest" } })
ok, why = NS.Game.abandon(784)
local show = last("StaticPopup_Show")
t.ok(ok and show and show.args[1] == "ABANDON_QUEST" and show.args[2] == "Vanquish the Betrayers", "fall back: the game's ABANDON_QUEST popup with the title")
t.ok(last("SetAbandonQuest").sel == 784 and W.abandonMark == 784, "the quest was selected when it was marked")
t.ok(W.selected == 842 and popupFirst(), "selection put back; the abandon itself never called")
t.ok(hiddenBefore("SetAbandonQuest"), "QA4: both abandon popups hidden before the mark")
-- QA1: the game does not select the quest asked for: nothing marked, no popup, the player sent to the game's log
NS = boot({ world = { selectRefuses = true }, without = { "QuestMapQuestOptions_AbandonQuest" } })
ok, why = NS.Game.abandon(784)
t.ok(not ok and count("SetAbandonQuest") == 0 and count("StaticPopup_Show") == 0 and W.selected == 842,
  "QA1: the selection did not follow: nothing marked, no popup (" .. names() .. ")")
t.ok(tostring(why):find("game's own quest log", 1, true), "QA1: the player is told to use the game's quest log (" .. tostring(why) .. ")")
-- QA1: the mark lands on another quest (the client marks something else): no popup naming the wrong quest
NS = boot({ without = { "QuestMapQuestOptions_AbandonQuest" } })
C_QuestLog.SetAbandonQuest = rec("SetAbandonQuest", function() W.abandonMark = 842 end)
ok, why = NS.Game.abandon(784)
t.ok(not ok and count("StaticPopup_Show") == 0 and W.popup == nil and W.selected == 842,
  "QA1: the game marked another quest: no popup, selection back (" .. tostring(why) .. ")")
-- the mark moves when the selection is put back: the popup is taken away
NS = boot({ world = { markFollowsSelection = true }, without = { "QuestMapQuestOptions_AbandonQuest" } })
ok, why = NS.Game.abandon(784)
t.ok(not ok and W.popup == nil, "the mark followed the selection back to another quest: the popup taken away (" .. tostring(why) .. ")")
-- no call reads the mark: refused before anything is changed
NS = boot({ without = { "QuestMapQuestOptions_AbandonQuest", "C_QuestLog.GetAbandonQuest" } })
ok, why = NS.Game.abandon(784)
t.ok(not ok and #acted == 0 and tostring(why):find("game's own quest log", 1, true), "QA1: no call reads the mark: nothing changed, sent to the game's log")
-- the classic reader by name; refused when two held quests share the name
NS = boot({ without = { "QuestMapQuestOptions_AbandonQuest", "C_QuestLog.GetAbandonQuest" } })
_G.GetAbandonQuestName = function() return W.abandonMark and C_QuestLog.GetTitleForQuestID(W.abandonMark) or nil end
ok, why = NS.Game.abandon(784)
t.ok(ok and W.popup == "ABANDON_QUEST" and W.popupTitle == "Vanquish the Betrayers", "the mark read back by name: the popup shows")
client.state.quests[840].title = "Vanquish the Betrayers"
W.popup, W.abandonMark = nil, nil
ok, why = NS.Game.abandon(784)
t.ok(not ok and W.popup == nil and tostring(why):find("two quests", 1, true), "two held quests of that name: refused (" .. tostring(why) .. ")")
-- QA6: the game says items are destroyed: its "with items" popup, with their names
NS = boot({ world = { items = { 2589 } }, without = { "QuestMapQuestOptions_AbandonQuest" } })
ok, why = NS.Game.abandon(784)
show = last("StaticPopup_Show")
t.ok(ok and show.args[1] == "ABANDON_QUEST_WITH_ITEMS" and show.args[3] == "Linen Cloth", "QA6: a list of item ids: the items popup with their names")
NS = boot({ world = { items = "Linen Cloth" }, without = { "QuestMapQuestOptions_AbandonQuest" } })
ok = NS.Game.abandon(784)
t.ok(ok and last("StaticPopup_Show").args[1] == "ABANDON_QUEST_WITH_ITEMS", "QA6: a text: the items popup")
NS = boot({ world = { items = { 99999 } }, without = { "QuestMapQuestOptions_AbandonQuest" } })
ok, why = NS.Game.abandon(784)
t.ok(not ok and W.popup == nil and count("StaticPopup_Show") == 0, "QA6: an item without a name yet: no popup without the warning")
NS = boot({ world = { items = { 2589 } }, without = { "QuestMapQuestOptions_AbandonQuest" } })
StaticPopupDialogs.ABANDON_QUEST_WITH_ITEMS = nil
ok, why = NS.Game.abandon(784)
t.ok(not ok and count("StaticPopup_Show") == 0, "QA6: items but no items popup: refused, never the plain popup")
NS = boot({ without = { "QuestMapQuestOptions_AbandonQuest", "C_QuestLog.GetAbandonQuestItems" } })
ok = NS.Game.abandon(784)
t.ok(ok and last("StaticPopup_Show").args[1] == "ABANDON_QUEST" and NS.Game.probes.abandonPopup:find("not known", 1, true),
  "QA6: the client does not say: the plain popup, recorded as not known")
-- the popup cannot be shown: nothing marked
NS = boot({ without = { "QuestMapQuestOptions_AbandonQuest", "StaticPopup_Show" } })
ok, why = NS.Game.abandon(784)
t.ok(not ok and #acted == 0 and tostring(why):find("confirmation", 1, true), "no popup call: nothing marked, nothing selected")
NS = boot({ without = { "QuestMapQuestOptions_AbandonQuest" } })
StaticPopupDialogs.ABANDON_QUEST = nil
ok = NS.Game.abandon(784)
t.ok(not ok and #acted == 0, "the game's dialog missing: nothing marked")
-- E7 / QA4: the popup does not show while the game's popup for another quest was up: both hidden, not ok
NS = boot({ world = { popupFails = true }, without = { "QuestMapQuestOptions_AbandonQuest" } })
W.popup, W.abandonMark = "ABANDON_QUEST_WITH_ITEMS", 842
ok, why = NS.Game.abandon(784)
t.ok(not ok and tostring(why):find("did not show", 1, true) and W.selected == 842 and W.popup == nil and count("AbandonQuest") == 0,
  "the popup did not show: not ok, selection back, the other popup hidden, never abandoned")
t.ok(not popupFirst(), "popupFirst counts only a popup the game showed (a nil answer is not one)")
-- QA4: another quest's popup is up, Abandon on 784: one popup, for 784
NS = boot({ without = { "QuestMapQuestOptions_AbandonQuest" } })
W.popup, W.abandonMark = "ABANDON_QUEST_WITH_ITEMS", 842
ok = NS.Game.abandon(784)
t.ok(ok and W.popup == "ABANDON_QUEST" and W.abandonMark == 784 and W.popupTitle == "Vanquish the Betrayers",
  "QA4: the other popup hidden first, one popup naming the marked quest")
ok = NS.Game.abandon(788)
t.ok(not ok, "a quest not held cannot be abandoned")
-- no field written on the game's dialog table
local keys = 0
for _ in pairs(StaticPopupDialogs) do keys = keys + 1 end
local fields = 0
for _ in pairs(StaticPopupDialogs.ABANDON_QUEST) do fields = fields + 1 end
t.ok(keys == 2 and fields == 2 and count("PopupYes") == 0, "StaticPopupDialogs untouched, its yes never answered")

-- ===================================================================================================================
-- 5. The page's extra lines: description, timer, money (reading; the selection never changed)
-- ===================================================================================================================
NS = boot()
env = NS.env()
t.eq(env.questText(840), "Join the Horde's army at Razor Hill.", "description by log index")
t.eq(NS.Game.probes.questText, "GetQuestLogQuestText(log index)", "the call that answered is recorded")
t.ok(env.questText(788) == nil, "a quest not held: no description")
t.eq(env.questTimer(842), 500, "timer: C_QuestLog.GetTimeAllowed, total - elapsed")
t.ok(env.questTimer(840) == nil, "no timer")
t.eq(env.questMoney(784), 1500, "money needed")
t.ok(env.questMoney(840) == nil, "no money needed: nil")
t.eq(#acted, 0, "reading changed nothing (no selection)")
-- a client that ignores the index: the text is not used, except for the selected quest
NS = boot({ world = { ignoreIndex = true } })
env = NS.env()
t.ok(env.questText(840) == nil and NS.Game.probes.questText:find("ignores the index", 1, true), "an index-ignoring call is not believed")
t.eq(env.questText(842), "Report to the Crossroads.", "the selected quest itself can be read")
t.eq(#acted, 0, "still nothing selected")
-- QA10: one quest in the log, not the selected one: nothing to compare with, the text is not used
do
  local st = client.defaultState()
  st.log = { { header = true, title = "Durotar" }, { id = 840, title = "Conscript of the Horde", level = 10 } }
  NS = boot({ state = st, world = { selected = 0 } })
  _G.GetQuestLogQuestText = function() return "Report to the Crossroads. (ANOTHER quest's text)", "x" end
  t.ok(NS.env().questText(840) == nil and NS.Game.probes.questText:find("could not be checked", 1, true),
    "QA10: nothing to compare with: the text is not used (" .. tostring(NS.Game.probes.questText) .. ")")
end
-- no call: nothing
NS = boot({ without = { "GetQuestLogQuestText", "C_QuestLog.GetTimeAllowed" } })
env = NS.env()
t.ok(env.questText(840) == nil and env.questTimer(842) == nil, "calls missing: nothing")
-- the classic timers, matched by log index
NS = boot({ without = { "C_QuestLog.GetTimeAllowed" } })
GetQuestTimers = function() return 120, 300 end
GetQuestIndexForTimer = function(i) return i == 2 and 5 or 3 end
t.eq(NS.env().questTimer(842), 300, "GetQuestTimers + GetQuestIndexForTimer")
t.eq(NS.env().questTimer(784), 120, "the other timer to its own quest")
-- in the box: the blocks, read through env
local B = NS.Box
local blocks = B.pageBlocks(842, NS.env(), nil)
local kinds = {}
for _, b in ipairs(blocks) do kinds[#kinds + 1] = b.kind .. ":" .. tostring(b.text) end
local joined = table.concat(kinds, "|")
t.ok(joined:find("line:This quest has failed.", 1, true) and joined:find("line:Time left: 5 min|", 1, true)
  and joined:find("head:Description|para:Report to the Crossroads.", 1, true), "the box: failed, timer, description (" .. joined .. ")")
local mb = B.pageBlocks(784, NS.env(), nil)
local money
for _, b in ipairs(mb) do if b.kind == "money" then money = b end end
t.ok(money and money.copper == 1500 and money.text == "Requires", "the box: Requires <money>")
t.eq(#acted, 0, "the box read nothing that changes the game")
local full = B.boxBlocks(840, NS.env(), false)
local seen = {}
for _, b in ipairs(full) do seen[#seen + 1] = b.kind .. ":" .. tostring(b.text) end
local fj = table.concat(seen, "|")
t.ok(fj:find("head:Description|para:Join the Horde", 1, true), "Box.boxBlocks puts the description under the objective")

t.ok(not errorsSaid(), "no error reported at the end: " .. tostring(errorsSaid()))
t.done("actions_mock")
