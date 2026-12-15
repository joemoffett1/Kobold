-- Opening, closing and Escape in the one window (slice S01b, ticket M1-084, 2026-12-13, fix round of review S01b;
-- notes/hub-open-close.md; the build plan's 3.3.7, the rows marked S01b): the whole addon in .toc order on the shared
-- stand-in client, the real window, the real Hub.lua and every hub part, hub on. NOT seen in game.
--   * every way to open (/candle, the map and quest log keys with the player's setting on, the "Compendium" button on
--     the game's map, a link) and every way to close (Close, Escape at each step of the order, the key again,
--     /candle), in each state (the map, the quest's page at the side, a popup open, typing in the search box, a wiki
--     page, full screen), with and without the game's map behind;
--   * the Escape order: a popup first, then the window; an edit box that has the keyboard answers Escape itself;
--     the old way (the stand-in frame) with the game's map closed; the key frame only while the game's map is shown
--     (the game's map then stays); no key but Escape is kept from the game;
--   * YOU CAN ALWAYS MOVE (review S01b MF1, SF1, SF4, SF5): the reviewer's probe (a fight starting the frame after
--     Escape closed a popup), with no timer, with Win.escape failing, a fight starting idle / typing / after a popup,
--     a fight ending, the pass-on call absent or failing, Alt+Z; Escape left to the game's "are you sure" box (SF3);
--     Win.TAKE_KEYS off;
--   * closing tidies every part, nothing of the hub runs while closed, the per-frame census with the window closed;
--   * the top bar on the real window (review S02 SF3), the strata in every order, a popup at each strata state, the
--     switch flipped open, a zone change, the old Compendium's Escape, /candle view.
-- The stand-in's key path (press below) follows the API documentation only, nothing of it is seen on Forever: an edit
-- box that has the keyboard takes the key first (Escape: its OnEscapePressed; Enter: OnEnterPressed; a letter: typed);
-- else every visible frame of ours with its keyboard on gets OnKeyDown, and a key not kept (SetPropagateKeyboardInput
-- true) reaches the game: Escape hides every shown frame named in UISpecialFrames and the game's map; a bound key
-- runs its binding (our override click for M and L). SetPropagateKeyboardInput raises in combat (as the review takes
-- it); EnableKeyboard is counted so a call in combat is seen.
--   luajit tests/lua/hubopen_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

-- ---- the stand-ins of this test --------------------------------------------------------------------------------
local combat = false
_G.InCombatLockdown = function() return combat end
_G.IsInInstance = function() return false, "none" end
_G.GetScreenWidth = function() return 1920 end
_G.GetScreenHeight = function() return 1080 end

-- key bindings (keys_mock.lua's stand-in, cut down): the game's M and L, our override clicks over them
local B = { binds = { M = "TOGGLEWORLDMAP", L = "TOGGLEQUESTLOG" }, over = {}, game = {} }
local function locked(n) if combat then error(n .. ": blocked during combat", 2) end end
_G.GetBindingKey = function(cmd)
  local ks = {}
  for k, c in pairs(B.binds) do if c == cmd then ks[#ks + 1] = k end end
  table.sort(ks)
  return unpack(ks)
end
_G.GetBindingAction = function(key, check)
  if check then for _, tb in pairs(B.over) do if tb[key] then return tb[key] end end end
  return B.binds[key] or ""
end
_G.SetOverrideBindingClick = function(owner, prio, key, name, mb)
  locked("SetOverrideBindingClick")
  B.over[owner] = B.over[owner] or {}
  B.over[owner][key] = "CLICK " .. name .. ":" .. (mb or "LeftButton")
  client.fire("UPDATE_BINDINGS")
end
_G.SetOverrideBinding = function(owner, prio, key, cmd)
  locked("SetOverrideBinding")
  B.over[owner] = B.over[owner] or {}
  B.over[owner][key] = cmd
  client.fire("UPDATE_BINDINGS")
end
_G.ClearOverrideBindings = function(owner)
  locked("ClearOverrideBindings")
  B.over[owner] = nil
  client.fire("UPDATE_BINDINGS")
end
local gameToggles = 0
_G.ToggleWorldMap = function() gameToggles = gameToggles + 1 end
_G.ToggleQuestLog = function() gameToggles = gameToggles + 1 end

-- every edit box as the game's where it matters (hubbar_mock.lua's stand-in), every frame's keyboard recorded
local boxes, focused = {}, nil
local propMode = "ok"             -- "absent" | "error": the pass-on call of frames made from now (or of the key frame, below)
local CF = _G.CreateFrame
_G.CreateFrame = function(kind, ...)
  local fr = CF(kind, ...)
  fr.EnableKeyboard = function(self, v)
    self.keyboard = v == true
    self.kbCalls = (rawget(self, "kbCalls") or 0) + 1
    if combat then self.kbInCombat = true end
  end
  if propMode == "absent" then
    fr.SetPropagateKeyboardInput = false                 -- a client with no such call (a field, not the stand-in's no-op)
  else
    fr.SetPropagateKeyboardInput = function(self, v)
      if combat then self.refused = (rawget(self, "refused") or 0) + 1 error("SetPropagateKeyboardInput: blocked during combat") end
      if propMode == "error" then error("SetPropagateKeyboardInput: refused by the stand-in") end
      self.propagate = v == true
      self.propCalls = (rawget(self, "propCalls") or 0) + 1
    end
  end
  if kind == "EditBox" then
    boxes[#boxes + 1] = fr
    fr.text = ""
    fr.SetText = function(self, s)
      s = tostring(s or "")
      if s == self.text then return end
      self.text = s
      local fn = self.scripts and self.scripts.OnTextChanged
      if type(fn) == "function" then fn(self, false) end
    end
    fr.GetText = function(self) return self.text end
    fr.SetFocus = function(self)
      if focused == self then return end
      local old = focused
      focused = self
      if old and old.scripts and old.scripts.OnEditFocusLost then old.scripts.OnEditFocusLost(old) end
      if self.scripts and self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
    end
    fr.ClearFocus = function(self)
      if focused ~= self then return end
      focused = nil
      if self.scripts and self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
    end
    fr.HasFocus = function(self) return focused == self end
    fr.SetTextInsets = function(self, l, r, tp, bt) self.insets = { l, r, tp, bt } end
    local hide = fr.Hide
    fr.Hide = function(self) if focused == self then self:ClearFocus() end return hide(self) end
  end
  return fr
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, H, Wiki, Comp, HB, HS, MT = NS.Window, NS.Hub, NS.Wiki, NS.Compendium, NS.HubBar, NS.HubShelf, NS.HubMapTools
local st = W.state
local QUEST = 840                -- Conscript of the Horde (wavec_mock's quest)
local WMF = _G.WorldMapFrame

local function shown(f) return f ~= nil and f.shown == true end
local function visible(f)        -- the game's rule for OnUpdate: the frame and every parent shown
  local n = 0
  while f and n < 60 do
    if f.shown == false then return false end
    f = rawget(f, "parent")
    n = n + 1
  end
  return true
end
local function under(f, top)
  local n = 0
  while f and n < 60 do
    if f == top then return true end
    f = rawget(f, "parent")
    n = n + 1
  end
  return false
end
local function settle() client.run(0.1) end
local function winShown() local f = W.frame() return f ~= nil and f.shown == true end
local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end

-- the game resolving one key press (see the head of the file) -> "box" | "kept" | "game" | "candle"
local gameKeys, gameEscapes = {}, 0
local function press(key)
  if focused then
    if key == "ESCAPE" then
      local fn = focused.scripts.OnEscapePressed
      if fn then fn(focused) end
    elseif key == "ENTER" then
      local fn = focused.scripts.OnEnterPressed
      if fn then fn(focused) end
    else
      local b = focused
      b.text = (b.text or "") .. key:lower()
      local fn = b.scripts.OnTextChanged
      if fn then fn(b, true) end
    end
    return "box"
  end
  local passed = true
  local list = {}
  for _, f in ipairs(client.frames) do if f.keyboard == true and visible(f) and f.scripts.OnKeyDown then list[#list + 1] = f end end
  for _, f in ipairs(list) do
    f.scripts.OnKeyDown(f, key)
    if f.propagate == false then passed = false end
  end
  if not passed then return "kept" end
  gameKeys[#gameKeys + 1] = key
  if key == "ESCAPE" then
    gameEscapes = gameEscapes + 1
    for _, n in ipairs(UISpecialFrames) do
      local fr = rawget(_G, n)
      if type(fr) == "table" and fr.shown then fr:Hide() end
    end
    if shown(WMF) then WMF:Hide() end
    return "game"
  end
  local a = ""
  for _, tb in pairs(B.over) do if tb[key] then a = tb[key] end end
  local name, mb = a:match("^CLICK ([^:]+):(.+)$")
  if name then
    local f = _G[name]
    f.scripts.OnClick(f, mb, true)
    f.scripts.OnClick(f, mb, false)
    return "candle"
  end
  B.game[key] = (B.game[key] or 0) + 1
  return "game"
end
local function hist() local h, pos = Wiki.history() return #h .. "@" .. tostring(pos) end
local function holderShown(k) return shown(W.hubHolder(k)) end
local function toolsTicking()
  local rec = W.built().hub and W.built().hub.slots.mapTools
  local p = rec and rec.frame and MT.parts(rec.frame)
  return p and p.ticking == true
end
local function hubBox() local o = HB.built() return o and o.box end
local function keyF() return W.built() and W.built().keyFrame end
-- the keyboard is ours: the key frame visible with its keyboard on
local function kb() local kf = keyF() return kf ~= nil and kf.keyboard == true and visible(kf) end
local function propOf() local kf = keyF() return kf and rawget(kf, "propagate") end

-- what every close must leave (the closing list): -> the list of what is wrong
local function untidy()
  local bad = {}
  local b = W.built()
  if winShown() then bad[#bad + 1] = "the window still shows" end
  if focused then bad[#bad + 1] = "an edit box still has the keyboard" end
  if kb() or (keyF() and keyF().shown) then bad[#bad + 1] = "the key frame is still shown" end
  for _, k in ipairs({ "bar", "shelf", "side", "sidePage", "mapTools" }) do
    if holderShown(k) then bad[#bad + 1] = "holder " .. k .. " shown" end
    local rec = b.hub and b.hub.slots[k]
    if rec and rec.shown then bad[#bad + 1] = "slot " .. k .. " not told it is hidden" end
  end
  if toolsTicking() then bad[#bad + 1] = "the map tools' ticker runs" end
  if W.popupShown() then bad[#bad + 1] = "a popup is open" end
  if shown(b.catcher) then bad[#bad + 1] = "the catcher shows" end
  if W.marksMenuShown() then bad[#bad + 1] = "the Marks menu shows" end
  if st.picker then bad[#bad + 1] = "the zone list is open" end
  if NS.WikiPage.tipSpell ~= nil then bad[#bad + 1] = "the page's spell tooltip is kept" end
  local box = hubBox()
  if box and box.text ~= (st.find or "") then bad[#bad + 1] = "the box reads \"" .. tostring(box.text) .. "\", the state \"" .. tostring(st.find) .. "\"" end
  local old = rawget(_G, "KoboldsCompendiumWindow")
  if shown(old) then bad[#bad + 1] = "the old Compendium frame shows" end
  return bad
end
-- the three keys of "you can always move", each must reach the game
local function moves(label)
  local got = {}
  for _, k in ipairs({ "W", "1" }) do
    local r = press(k)
    if r ~= "game" then got[#got + 1] = k .. "=" .. tostring(r) end
  end
  ok(#got == 0, label .. ": W and 1 reach the game (" .. table.concat(got, ", ") .. ")")
end
local function openOverMap()
  if not shown(WMF) then WMF:Show() end
  if not winShown() then press("M") settle() end
end

-- ============================================================ the hub off: today's keys, exactly
ok(H.on() == false, "the hub is off by default")
client.slash("keys both")
local ov = 0
for _, tb in pairs(B.over) do for _ in pairs(tb) do ov = ov + 1 end end
ok(ov >= 2 and (function() for _, tb in pairs(B.over) do if tb.M and tb.L then return true end end end)(),
  "the player's setting: the map key and the quest log key open Candle (" .. ov .. " overrides)")
eq(press("M"), "candle", "hub off: M opens Candle's window")
settle()
local b = W.built()
ok(winShown(), "hub off: the window is open")
ok(rawget(b.frame, "kbCalls") == nil and rawget(b.frame, "propCalls") == nil and b.frame.scripts.OnKeyDown == nil and b.keyFrame == nil,
  "hub off: no key frame, the window never touches the keyboard")
eq(press("W"), "game", "hub off: W goes to the game")
eq(press("ESCAPE"), "game", "hub off: Escape goes to the game")
ok(not winShown() and gameEscapes == 1, "hub off: the game's Escape closes the window through the stand-in frame, as today")
WMF:Show()
press("M")
settle()
ok(winShown() and shown(WMF) and b.keyFrame == nil, "hub off: opened with the game's map open, no key frame")
press("ESCAPE")
ok(not winShown() and not shown(WMF), "hub off: one Escape closes both, as today (the plan's R2)")

-- ============================================================ the hub on: every way to open
client.slash("hub on")
settle()
ok(H.on() == true, "/candle hub on")

-- 1. /candle (the game's map closed): no keyboard, Escape the old way
client.slash("")
settle()
ok(winShown() and W.hubShown(), "/candle opens the hub")
ok(not kb() and focused == nil, "/candle, the game's map closed: the keyboard is not taken (only over the game's map), no box focused")
ok(W.currentView().key == "zone" and H.where() == "hub", "/candle: the map")
ok(holderShown("bar") and holderShown("shelf") and holderShown("side") and holderShown("mapTools"), "/candle: every holder shows")
ok(toolsTicking(), "the map tools' ticker runs while the window shows")
eq(b.frame.strata, "HIGH", "the game's map closed: HIGH")
client.slash("")
settle()
ok(not winShown(), "/candle again closes it")
eq(#untidy(), 0, "closed by /candle: tidy (" .. table.concat(untidy(), "; ") .. ")")

-- 2. the map key, 3. the quest log key
for _, k in ipairs({ "M", "L" }) do
  eq(press(k), "candle", k .. ": our override's click")
  settle()
  ok(winShown() and not kb() and focused == nil and W.currentView().key == "zone" and H.where() == "hub",
    k .. ": the hub opens on the map, no box focused")
  local h0 = hist()
  eq(press(k), "candle", k .. " again: our override's click")
  settle()
  ok(not winShown(), k .. " again closes it")
  eq(hist(), h0, k .. " again: the history is unchanged")
  eq(#untidy(), 0, "closed by " .. k .. ": tidy (" .. table.concat(untidy(), "; ") .. ")")
end
ok(gameToggles == 0, "the game's own ToggleWorldMap / ToggleQuestLog never called")

-- 4. the "Compendium" button on the game's map (the game's map first, then ours): raised, the keyboard taken
WMF:Show()
NS.WorldMap.pressCompendium()
settle()
ok(winShown() and b.frame.strata == "DIALOG" and b.catcher.strata == "FULLSCREEN" and W.hubRaised(),
  "the Compendium button: our window over the game's map at once (DIALOG)")
ok(kb() and propOf() == true and focused == nil, "over the game's map: the key frame takes the keyboard, every key passed on, no box focused")
eq(rawget(keyF(), "kbCalls"), 1, "the key frame's keyboard switched on once, when it was made")
eq(press("ESCAPE"), "kept", "Escape is kept by the key frame")
ok(not winShown() and shown(WMF), "one Escape closes only ours; the game's map stays (the plan's R2)")
eq(#untidy(), 0, "closed by Escape over the game's map: tidy (" .. table.concat(untidy(), "; ") .. ")")
-- ours opened by M over it: taken at once; the game's map closes while ours stays: given back, down
press("M")
settle()
ok(winShown() and b.frame.strata == "DIALOG" and kb(), "opened by M over the game's map: DIALOG and the keyboard at once")
WMF:Hide()
ok(winShown() and b.frame.strata == "HIGH" and b.catcher.strata == "DIALOG" and not kb(),
  "the game's map closed while ours stays: back to HIGH, the keyboard given back")
eq(press("ESCAPE"), "game", "the game's map closed: Escape the old way")
ok(not winShown(), "and it closes ours")
-- ours first, then the game's map
press("M")
settle()
WMF:Show()
ok(b.frame.strata == "DIALOG" and b.catcher.strata == "FULLSCREEN" and kb(), "ours first, then the game's map: ours rises over it and takes the keyboard")
-- a popup at each strata state
do
  W.marksMenu(true)
  ok(b.marksMenu.frame.strata == "FULLSCREEN" and shown(b.catcher), "raised: the Marks menu above the window (FULLSCREEN)")
  W.marksMenu(false)
  WMF:Hide()
  W.marksMenu(true)
  ok(b.marksMenu.frame.strata == "DIALOG", "not raised: the Marks menu above the window (DIALOG)")
  W.marksMenu(false)
  st:togglePicker()
  W.paint()
  ok(st.picker and b.picker.strata == "DIALOG", "not raised: the zone list above the window")
  WMF:Show()
  ok(b.picker.strata == "FULLSCREEN", "raised with the zone list open: it goes up too")
  st:closePicker()
  W.paint()
  NS.Settings.open()
  local pf = W.popupShown()
  ok(pf and pf.strata == "FULLSCREEN", "raised: the settings panel above the window (" .. tostring(pf and pf.strata) .. ")")
  WMF:Hide()
  ok(pf and pf.strata == "DIALOG" and W.popupShown() == pf, "the game's map closed: the settings panel down a step, still open")
  W.popupClose(pf)
end
W.toggle(false)
settle()

-- 5. a link (a page): that page
H.go("home")
settle()
ok(winShown() and W.currentView().key == "wiki" and H.where() == "page", "a link with the window closed: the window opens on that page")
ok(not kb() and focused == nil, "a link: no box focused")
local hPage = hist()
eq(press("ESCAPE"), "game", "Escape on a page (the game's map closed): the old way")
ok(not winShown(), "Escape on a wiki page closes the window (the plan's order: a popup, then the window)")
eq(hist(), hPage, "closing on a page pushes nothing")
eq(#untidy(), 0, "closed on a page: tidy (" .. table.concat(untidy(), "; ") .. ")")
press("M")
settle()
ok(winShown() and W.currentView().key == "zone" and H.where() == "hub", "M after a page: the hub, fresh, on the map")
eq(hist(), hPage, "the fresh open pushes nothing either")
ok(H.canBack() == true, "and Back is lit: the page left is one press away")
H.back()
settle()
ok(W.currentView().key == "wiki" and H.where() == "page", "Back from the fresh map shows the page left")
press("M")
settle()
ok(not winShown(), "M on a page closes the window")

-- ============================================================ no key but Escape is kept from the game
openOverMap()
do
  ok(kb(), "over the game's map: the keyboard taken")
  local before = #gameKeys
  local kept = {}
  for _, k in ipairs({ "W", "A", "S", "D", "1", "2", "SPACE", "TAB", "ENTER", "F1" }) do
    if press(k) ~= "game" then kept[#kept + 1] = k end
  end
  ok(#kept == 0 and #gameKeys == before + 10 and propOf() == true, "every key but Escape reaches the game: " .. table.concat(kept, ", "))
  ok(winShown(), "and the window stays open")
end
W.toggle(false)
WMF:Hide()
settle()

-- ============================================================ every state x every way to close, without and with the game's map
local function setState(s)
  if s == "map" then return end
  if s == "side" then W.openQuest(QUEST) settle() return end
  if s == "popup" then W.marksMenu(true) return end
  if s == "typing" then
    local box = hubBox()
    box:SetFocus()
    press("W") press("O")
    return
  end
  if s == "page" then
    H.go("home")
    settle()
    NS.WikiPage.tipSpell = 133               -- a spell's tooltip of the game's shown from the page (WP.spellTip)
    return
  end
  if s == "full" then W.setFull(true) settle() return end
end
local function stateOk(s)
  if s == "side" then return W.sideHolds() == "panel" end
  if s == "popup" then return W.marksMenuShown() == true end
  if s == "typing" then return focused == hubBox() and hubBox().text == "wo" end
  if s == "page" then return W.currentView().key == "wiki" end
  if s == "full" then return W.isFull() end
  return W.currentView().key == "zone"
end
local presses = { map = 1, side = 1, page = 1, full = 1, popup = 2, typing = 2 }
for _, behind in ipairs({ false, true }) do
  for _, s in ipairs({ "map", "side", "popup", "typing", "page", "full" }) do
    for _, how in ipairs({ "close", "escape", "key", "slash" }) do
      local label = (behind and "over the game's map, " or "") .. s .. " / " .. how
      if behind and not shown(WMF) then WMF:Show() end
      if not winShown() then press("M") settle() end
      st.find = ""
      setState(s)
      ok(winShown() and stateOk(s) and kb() == behind, label .. ": the state is set up (keyboard " .. tostring(kb()) .. ")")
      local h0 = hist()
      local esc0 = gameEscapes
      if how == "close" then
        HB.built().close.b:Click()
      elseif how == "escape" then
        local n = 0
        while winShown() and n < 4 do
          n = n + 1
          local r = press("ESCAPE")
          if s == "typing" and n == 1 then
            eq(r, "box", label .. ": the first Escape is the box's")
          elseif behind then
            eq(r, "kept", label .. ": Escape " .. n .. " is kept by the key frame")
          else
            eq(r, "game", label .. ": Escape " .. n .. " is the game's (the stand-in frame)")
          end
          if n == 1 and presses[s] == 2 then
            ok(winShown(), label .. ": the first Escape closes the " .. (s == "popup" and "popup" or "box's keyboard") .. " only")
            if s == "popup" then
              ok(not W.marksMenuShown(), label .. ": the popup closed")
              if behind then
                ok(not kb(), label .. ": the key frame that kept it is hidden in the same press (nothing left kept)")
                eq(press("W"), "game", label .. ": W at once reaches the game")
              end
            end
            if s == "typing" then ok(focused == nil, label .. ": the box gave the keyboard back") end
            settle()
            if behind then ok(kb() and propOf() == true, label .. ": taken again a moment later, passing keys on") end
          end
        end
        eq(n, presses[s], label .. ": the window closed at Escape number " .. presses[s])
        if behind then eq(gameEscapes, esc0, label .. ": no Escape reached the game") end
      elseif how == "key" then
        local r = press("M")
        if s == "typing" then
          ok(winShown() and r == "box" and hubBox().text == "wom", label .. ": M is typed into the box, the window stays")
          HB.built().close.b:Click()
        end
      elseif how == "slash" then
        client.slash("")
      end
      settle()
      ok(not winShown(), label .. ": closed")
      eq(#untidy(), 0, label .. ": tidy (" .. table.concat(untidy(), "; ") .. ")")
      eq(hist(), h0, label .. ": the history is unchanged")
      if behind then ok(shown(WMF), label .. ": the game's map stays open") end
      if W.isFull() then W.setFull(false) end
    end
  end
end
WMF:Hide()

-- ============================================================ YOU CAN ALWAYS MOVE (review S01b MF1, SF1, SF4, SF5)
-- 1. the reviewer's probe: Escape closes a popup over the game's map, a fight starts before the next frame
openOverMap()
W.marksMenu(true)
eq(press("ESCAPE"), "kept", "probe: Escape closes the popup (kept)")
combat = true
client.fire("PLAYER_REGEN_DISABLED")
client.run(0.1)
moves("probe: a fight started the frame after")
eq(press("ESCAPE"), "game", "probe: Escape reaches the game in the fight")
ok(not winShown(), "probe: and the stand-in frame closes the window (the game's map with it)")
combat = false
client.fire("PLAYER_REGEN_ENABLED")
-- 2. the same with no PLAYER_REGEN_DISABLED heard (the fight seen only by InCombatLockdown)
openOverMap()
W.marksMenu(true)
press("ESCAPE")
combat = true
client.run(0.1)                                   -- the re-take runs in the fight: refused
moves("probe, no fight event: a fight started the frame after")
eq(press("ESCAPE"), "game", "probe, no fight event: Escape reaches the game")
combat = false
-- 2b. the key frame shown when a fight starts with no fight event heard: in the fight it decides nothing
openOverMap()
ok(kb(), "2b: the keyboard taken over the game's map")
combat = true
moves("2b: a fight with no fight event")
eq(press("ESCAPE"), "game", "2b: Escape in the fight passed on")
ok(not winShown() and tostring(W.keyLog.last):find("stand-in", 1, true) ~= nil,
  "2b: the window closed by the stand-in frame, not by the key frame (" .. tostring(W.keyLog.last) .. ")")
combat = false
client.fire("PLAYER_REGEN_ENABLED")
-- 3. no C_Timer: the popup's Escape leaves the keyboard with the game until the next open
openOverMap()
do
  local CT = _G.C_Timer
  _G.C_Timer = nil
  W.marksMenu(true)
  eq(press("ESCAPE"), "kept", "no timer: Escape closes the popup")
  client.run(0.2)
  ok(not kb(), "no timer: the keyboard stays with the game")
  moves("no timer")
  combat = true
  moves("no timer, then a fight")
  combat = false
  _G.C_Timer = CT
end
eq(press("ESCAPE"), "game", "no timer: the next Escape is the old one")
ok(not winShown() and not shown(WMF), "and closes ours with the game's map (the old way)")
-- 4. Win.escape failing: the key goes on to the game, nothing kept
openOverMap()
do
  local realEsc = W.escape
  W.escape = function() error("a stand-in fault") end
  local r = press("ESCAPE")
  W.escape = realEsc
  ok(r == "game" and propOf() == true, "Win.escape failing: Escape passed on, every key still passed on (" .. tostring(r) .. ")")
  moves("Win.escape failed")
  if winShown() then W.toggle(false) end
  if shown(WMF) then WMF:Hide() end
end
-- 5. Win.escape with nothing to close (Win.toggle refused): Escape passed on
openOverMap()
do
  local realT = W.toggle
  W.toggle = function() return false end
  local r = press("ESCAPE")
  W.toggle = realT
  ok(r == "game" and propOf() == true, "nothing closed: Escape passed on (" .. tostring(r) .. ")")
  if winShown() then W.toggle(false) end
  if shown(WMF) then WMF:Hide() end
end
-- 5b. the key frame shown with keys kept by any fault: the next key is passed on first, before anything is decided
openOverMap()
do
  local kf = keyF()
  kf.propagate = false
  eq(press("W"), "game", "keys left kept by a fault: W passed on first (review S01b SF5)")
  ok(propOf() == true, "and every key after it")
  W.toggle(false)
  WMF:Hide()
end
-- 6. a fight starting in each state: idle, typing, a popup open
for _, s in ipairs({ "idle", "typing", "popup" }) do
  openOverMap()
  if s == "typing" then hubBox():SetFocus() end
  if s == "popup" then W.marksMenu(true) end
  combat = true
  client.fire("PLAYER_REGEN_DISABLED")
  ok(not kb(), "a fight starts (" .. s .. "): the key frame hidden at once")
  if s == "typing" then
    eq(press("W"), "box", "a fight starts (typing): W goes to the box the player clicked")
    eq(press("ESCAPE"), "box", "a fight starts (typing): Escape gives the box's keyboard back")
  end
  moves("a fight starts (" .. s .. ")")
  local r = press("ESCAPE")
  eq(r, "game", "a fight starts (" .. s .. "): Escape reaches the game")
  if s == "popup" then
    ok(winShown() and not W.marksMenuShown(), "a fight starts (popup): the stand-in closes the popup first")
    settle()
    press("ESCAPE")
  end
  ok(not winShown(), "a fight starts (" .. s .. "): Escape closes ours the old way")
  combat = false
  client.fire("PLAYER_REGEN_ENABLED")
end
-- 7. opened in a fight; then the fight ends
combat = true
openOverMap()
ok(winShown() and not kb(), "opened in a fight over the game's map: the keyboard is not taken")
moves("opened in a fight")
combat = false
client.fire("PLAYER_REGEN_ENABLED")
ok(kb() and propOf() == true, "the fight ends with the window open: the keyboard taken again")
eq(rawget(keyF(), "refused"), nil, "no SetPropagateKeyboardInput was ever called in a fight")
eq(rawget(keyF(), "kbCalls"), 1, "EnableKeyboard was called once in all, when the key frame was made (never in a fight)")
-- 8. Alt+Z: the interface hidden and shown again
do
  UIParent.shown = false
  ok(not kb(), "Alt+Z: the key frame is not visible")
  moves("Alt+Z")
  UIParent.shown = true
  ok(winShown() and kb() and propOf() == true, "the interface back: the keyboard ours again, keys passed on")
  moves("the interface back")
end
W.toggle(false)
WMF:Hide()
-- 9. the pass-on call absent, or failing: the keyboard is not taken (the fail-safe on open)
for _, mode in ipairs({ "absent", "error" }) do
  local kf = keyF()
  local real = rawget(kf, "SetPropagateKeyboardInput")
  if mode == "absent" then kf.SetPropagateKeyboardInput = false else propMode = "error" end
  openOverMap()
  ok(winShown() and not kb(), "the pass-on call " .. mode .. ": the keyboard is not taken")
  moves("the pass-on call " .. mode)
  eq(press("ESCAPE"), "game", "the pass-on call " .. mode .. ": Escape the old way")
  ok(not winShown(), "and it closes ours")
  if shown(WMF) then WMF:Hide() end
  kf.SetPropagateKeyboardInput = real
  propMode = "ok"
end
do                                                -- a key frame made on a client with no pass-on call: never taken
  local old = b.keyFrame
  b.keyFrame, b.keyBroken = nil, nil
  propMode = "absent"
  openOverMap()
  ok(winShown() and not kb() and b.keyBroken ~= nil, "made with no pass-on call: never taken (" .. tostring(b.keyBroken) .. ")")
  moves("no pass-on call at all")
  propMode = "ok"
  W.toggle(false)
  if shown(WMF) then WMF:Hide() end
  if b.keyFrame then b.keyFrame:Hide() end
  b.keyFrame, b.keyBroken = old, nil
end
-- 10. the game's "are you sure" box shown: Escape is the game's (review S01b SF3)
openOverMap()
do
  local box = CreateFrame("Frame", "StaticPopup1", UIParent)
  box:Show()
  local n = W.keyLog.refusedEsc
  eq(press("ESCAPE"), "game", "the game's box shown: Escape passed on to the game")
  ok(W.keyLog.refusedEsc == n + 1, "the key frame kept nothing for the game's box")
  box:Hide()
  if winShown() then W.toggle(false) end
  if shown(WMF) then WMF:Hide() end
end
-- 11. Win.TAKE_KEYS off: never taken; Escape closes ours and the game's map together
W.TAKE_KEYS = false
openOverMap()
ok(winShown() and not kb(), "Win.TAKE_KEYS off: no keyboard over the game's map")
eq(press("ESCAPE"), "game", "Win.TAKE_KEYS off: Escape the old way")
ok(not winShown() and not shown(WMF), "and it closes ours and the game's map together")
W.TAKE_KEYS = true

-- ============================================================ the top bar on the real window (review S02 SF3)
press("M")
settle()
do
  local box = hubBox()
  box:SetFocus()
  press("W") press("O")
  local crumb
  for _, c in ipairs((HB.view and HB.view.crumbs) or {}) do if c.open and c.zone then crumb = c end end
  if crumb then
    HB.pressCrumb(crumb)
    settle()
    ok(focused == box and box.text == "wo", "a crumb pressed while typing: the box keeps the keyboard and its text")
  else
    ok(false, "a crumb that opens a map step is drawn")
  end
  W.openZone(st.zone)
  settle()
  ok(focused == box and box.text == "wo", "a map pick while typing: the box keeps the keyboard and its text")
  press("L") press("F")
  press("ENTER")
  settle()
  local sv = W.searchViewKey()
  ok(focused == nil and st.find == "wolf" and W.currentView().key == sv, "Enter: the keys back to the game, the Search view (" .. tostring(W.currentView().key) .. ")")
  HB.built().mapB.b:Click()
  settle()
  ok(W.currentView().key == "zone", "Map: the map again")
  box:SetFocus()
  press("ENTER")
  settle()
  ok(focused == nil and W.currentView().key == sv, "Enter after Map: the Search view again")
  HB.built().mapB.b:Click()
  settle()
  box:SetFocus()
  press("X")
  HB.built().close.b:Click()
  settle()
  ok(not winShown() and focused == nil, "Close while typing: the window closed, the keyboard back to the game")
  eq(box.text, st.find, "the box shows the state's search again (synced on hide)")
  eq(#untidy(), 0, "Close while typing: tidy (" .. table.concat(untidy(), "; ") .. ")")
end

-- ============================================================ the switch flipped with the window open
openOverMap()
ok(kb(), "open over the game's map, hub on: the keyboard taken")
client.slash("hub off")
settle()
ok(winShown() and not kb(), "/candle hub off with the window open: the keyboard given back")
eq(press("ESCAPE"), "game", "hub off: Escape the game's again")
ok(not winShown() and not shown(WMF), "and it closes the window and the game's map, the old way")
openOverMap()
client.slash("hub on")
settle()
ok(winShown() and kb(), "/candle hub on with the window open over the game's map: the keyboard taken")
W.toggle(false)
WMF:Hide()

-- ============================================================ a zone change with the hub on
press("M")
settle()
do
  local before = #caughtLines()
  client.fire("ZONE_CHANGED_NEW_AREA")
  settle()
  client.run(0.5)
  ok(winShown() and W.view.error == nil and #caughtLines() == before and holderShown("shelf"),
    "a zone change with the window open: painted, nothing caught")
end

-- ============================================================ the old Compendium's Escape never acts with the hub on
do
  local fake = CreateFrame("Frame", nil, UIParent)
  local r = Comp.onKey(fake, "ESCAPE")
  ok(r == false and rawget(fake, "propagate") == true and winShown(), "the old Compendium's key handler passes Escape on and closes nothing")
  ok(Comp.frame() == W.frame(), "the Compendium's frame is Candle's window")
  Comp.toggle(false)
  ok(winShown(), "Comp.toggle(false) on the map leaves the window open")
  H.go("home")
  settle()
  Comp.toggle(false)
  ok(not winShown(), "Comp.toggle(false) on a page closes it")
  ok(not shown(rawget(_G, "KoboldsCompendiumWindow")), "the old frame never showed")
  eq(#untidy(), 0, "closed by the Compendium: tidy (" .. table.concat(untidy(), "; ") .. ")")
end

-- ============================================================ nothing of the hub runs while the window is closed
do
  local slow = { left = 4 }
  Wiki.register("openSlow", { section = "creatures", build = function()
    Wiki.wait({ step = function() slow.left = slow.left - 1 return slow.left > 0 end,
                done = function() return slow.left <= 0 end })
    return { title = "Slow page", lead = "..." }
  end })
  H.go("openSlow")
  ok(winShown() and W.currentView().key == "wiki", "a slow page opens in the window")
  local pageF = NS.WikiView.page and NS.WikiView.page.frame
  ok(type(pageF) == "table" and type(pageF.scripts.OnUpdate) == "function" and under(pageF, W.frame()),
    "the page's pump is an OnUpdate on a frame inside the window")
  W.toggle(false)
  settle()
  local left = slow.left
  local ran = 0
  for _ = 1, 20 do
    client.tick(0.05)
    for _, f in ipairs(client.frames) do
      if f.scripts.OnUpdate and visible(f) and under(f, W.frame()) then f.scripts.OnUpdate(f, 0.05) ran = ran + 1 end
    end
  end
  ok(ran == 0 and slow.left == left, "the window closed: no OnUpdate of the window runs, the page's data waits (" .. ran .. ", " .. slow.left .. " left)")
  local steps = 0
  local HSD = NS.HubShelfData
  local realStep = HSD.step
  HSD.step = function(...) steps = steps + 1 return realStep(...) end
  local paints = {}
  for k, rec in pairs(b.hub.slots) do paints[k] = rec.paints or 0 end
  local wp = W.paints
  H.select({ kind = "npc", id = 3 })
  H.setTab("have")
  H.host().dirty("side")
  client.fire("QUEST_LOG_UPDATE")
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.run(2)
  HSD.step = realStep
  eq(steps, 0, "the window closed: the shelf reads nothing, even where the stand-in runs its OnUpdate")
  ok(not toolsTicking(), "the window closed: the map tools' ticker is off")
  local more = {}
  for k, rec in pairs(b.hub.slots) do if (rec.paints or 0) ~= paints[k] then more[#more + 1] = k end end
  ok(#more == 0 and W.paints == wp, "the window closed: no slot and no window paint (news only marked): " .. table.concat(more, ", "))
  H.select(nil)
  H.setTab("take")
  local set, live, hubLive, names = 0, 0, 0, {}
  for _, f in ipairs(client.frames) do
    if f.scripts.OnUpdate then
      set = set + 1
      if visible(f) then
        live = live + 1
        names[#names + 1] = tostring(rawget(f, "name") or f.kind)
        if under(f, W.frame()) then hubLive = hubLive + 1 end
      end
    end
  end
  eq(hubLive, 0, "the census, window closed: no OnUpdate of the window or the hub on a visible frame ("
    .. set .. " set, " .. live .. " visible: " .. table.concat(names, ", ") .. ")")
  press("M")
  settle()
  press("M")
  settle()
end

-- ============================================================ /candle view: the hub's lines
openOverMap()
client.chat = {}
client.slash("view")
local said = table.concat(client.chat, "\n")
-- (a window nobody resized: the hub's default, 1440 x 966, cut to 88% of this stand-in's screen height: 1440 x 950,
-- so the map gives 16 of height and the shelf keeps its nine rows; the bar is 38 high since 2026-12-14)
ok(said:find("hub boxes: bar 1,1 1438 x 38; map 1,39 954 x 636; strip 1,675 954 x 28; shelf 1,703 954 x 246; side 955,39 484 x 910", 1, true) ~= nil
  and said:find("hub side: holds side", 1, true) ~= nil
  and said:find("hub keys: keyboard taken yes", 1, true) ~= nil, "/candle view prints the hub's boxes, the side and the keys")
client.chat = {}
client.slash("view hub")
ok(client.said("hub boxes:") ~= nil, "/candle view hub prints them alone")
W.openQuest(QUEST)
settle()
client.chat = {}
client.slash("view hub")
ok(client.said("holds panel") ~= nil and client.said("quest " .. QUEST) ~= nil, "a quest open: the side holds its page")
W.toggle(false)
WMF:Hide()
settle()
client.slash("hub off")
client.chat = {}
client.slash("view")
ok(client.said("hub ") == nil and client.said("| clicks.") ~= nil, "hub off: /candle view as before, no hub line")

local bad = {}
for _, line in ipairs(caughtLines()) do
  local s = tostring(line)
  if not s:find("a stand-in fault", 1, true) then bad[#bad + 1] = s end   -- the one fault the test raised on purpose
end
for _, line in ipairs(client.chat) do
  local s = tostring(line)
  if s:find("could not", 1, true) or s:find("attempt to", 1, true) then bad[#bad + 1] = s end
end
ok(#bad == 0, "nothing caught and nothing said wrong in chat: " .. table.concat(bad, " | "))
t.done("hubopen_mock")
