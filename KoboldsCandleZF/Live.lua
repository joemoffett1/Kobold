-- The dungeon pointer's game side: asks the game where it draws one flight point's tracking arrow each frame,
-- hands the answer to Track.lua, and draws the character on Candle's dungeon map.
-- The companion keeps its original folder so existing installs can reload.
--
-- While Candle's dungeon map shows, the game's one tracking target is borrowed and its arrow hidden; both are
-- given back when the map closes (the quest, waypoint or pin the player had; a new one chosen meanwhile wins).
local _, Z = ...
local NS = KoboldsCandleNS
local W, D = NS.Window, NS.Dungeon
local ST, NV = C_SuperTrack, C_Navigation
local TAXI = Enum and Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.TaxiNode or 2

local enabled = true
local holder, notice, noticeText, player, dot
local project, page, map, instance, retryAt
local session, blockedUntil, status
local trackers = {}                 -- one per instance: the last place is kept while the map is closed
local moving                        -- from the game's started / stopped moving events, when the speed is hidden
local shown = {}                    -- where the dot is drawn now (shares of the picture), eased toward the answer

local function secret(v) return type(issecretvalue) == "function" and issecretvalue(v) end

-- for /candlepointer and the tests: the tracker of the instance the character is in, and the running session
function Z.tracking() return instance and trackers[instance] or nil, session end

local function saved()
  if type(KoboldsCandleZFDB) ~= "table" then KoboldsCandleZFDB = {} end
  local db = KoboldsCandleZFDB
  if type(db.K) ~= "table" then db.K = {} end
  return db
end

local function say(text)
  status = text
  if notice and text ~= noticeText then
    notice:SetText(text or "")
    noticeText = text
  end
end

-- Painted pages are keyed by art folder and file, not UI floor index.
-- The single-page Forever maps and the optional minimap view use yards.
function Z.bounds(art, id)
  if not art or not id then return end
  local entry = D.ART_BY_ID[id]
  local box
  if entry and art.art == entry.key then
    if art.fallback then
      box = KoboldDB.dungeonFallback(entry.id)
    else
      local pages = KoboldDB.dungeonFloors(entry.id)
      for _, f in ipairs(pages and pages.floors or {}) do
        if f.art == entry.folder and f.floor == entry.floors[art.floor] then
          box = f
          break
        end
      end
    end
  elseif art.pieces and art.art == "t" .. id then
    box = KoboldDB.dungeonTiles(id)
  end
  if box and box.north and box.west and box.w > 0 and box.h > 0 then return box end
end

function D.pointerCaption(art, id)
  if enabled and Z.bounds(art, id) then
    return "Estimated position. " .. ((art.floors or 1) > 1 and D.PICK_FLOOR or "The pointer fades when tracking is lost.")
  end
end

-- The screen in real pixels, and the lens: the picture's height spans 60% of the cameraFov setting.
local function screen()
  local w, h = GetPhysicalScreenSize()
  local fov = tonumber(C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("cameraFov")) or 90
  if secret(w) or secret(h) or type(w) ~= "number" or type(h) ~= "number" or h <= 0 or fov < 10 or fov > 170 then return end
  return w, h, (h / 2) / math.tan(math.rad(0.3 * fov)), fov
end

local function screenKey(w, h, fov) return ("%dx%d/%.1f"):format(w, h, fov) end

-- What the screen shows for the landmark asked about last frame: pixels from the bottom left, and whether the
-- arrow was parked on an edge. nil, why when there is nothing to read.
local function sample(h)
  local valid = NV.HasValidScreenPosition()
  if secret(valid) then return nil, "hidden" end
  if not valid then return nil, "none" end
  local clamped = NV.WasClampedToScreen()
  local frame = NV.GetFrame()
  if secret(clamped) or not frame then return nil, "hidden" end
  local x, y = frame:GetCenter()
  local scale = frame:GetEffectiveScale()
  if secret(x) or secret(y) or secret(scale) or not x or not y or not scale then return nil, "hidden" end
  scale = scale * h / 768
  return x * scale, y * scale, clamped and true or false
end

local function speedNow()
  if GetUnitSpeed then
    local ok, v = pcall(GetUnitSpeed, "player")
    if ok and type(v) == "number" and not secret(v) then return v end
  end
  if moving == false then return 0 end
end

-- The first seconds of each session, kept in the saved file so a pointer that does not appear can be read
-- off-game: what the game answered for each landmark and what each fit made of it. /candlepointer log off stops it.
local LOG_SECONDS, LOG_ROWS = 40, 6000
local function logLine(s, text)
  local log = s.log
  if log and #log < LOG_ROWS then log[#log + 1] = text end
end

local function restore(s)
  if s.marker then pcall(s.marker.SetAlpha, s.marker, s.alpha) end
  local k = s.kept
  if not s.pin then return end
  local kind, id = ST.GetSuperTrackedMapPin()
  if kind ~= TAXI or id ~= s.pin then return end         -- no longer ours: leave what is there
  ST.ClearSuperTrackedMapPin()
  if k.way then ST.SetSuperTrackedUserWaypoint(true)
  elseif k.pin then ST.SetSuperTrackedMapPin(k.kind, k.pin)
  elseif k.quest and k.quest > 0 then ST.SetSuperTrackedQuestID(k.quest) end
end

local function stop(reason, wait)
  local s = session
  session = nil
  if s then
    if not pcall(restore, s) then reason = "Dungeon pointer: check your tracking target" end
    local t, db = s.tracker, saved()
    local m = t:memory()
    if m.K and s.key then db.K[s.key] = m.K end
    logLine(s, ("end %.2f solves=%d fits=%d taken=%d K=%s kBad=%s pivot=%s why=%s"):format(GetTime() - s.t0,
      t.stats.solves, t.stats.fits, t.stats.taken, tostring(m.K), tostring(t.kBad), tostring(t.pivot), tostring(reason)))
  end
  if wait then blockedUntil = GetTime() + wait end
  if reason then say(reason) end
end

local function begin(now)
  if not (ST and NV and ST.GetSuperTrackedMapPin and ST.SetSuperTrackedMapPin
      and ST.ClearSuperTrackedMapPin and ST.GetSuperTrackedQuestID
      and ST.IsSuperTrackingUserWaypoint and ST.SetSuperTrackedUserWaypoint
      and ST.SetSuperTrackedQuestID and NV.GetFrame and NV.HasValidScreenPosition
      and NV.WasClampedToScreen and GetPhysicalScreenSize) then
    return stop("Dungeon pointer: this game version has no tracking arrow to read", 60)
  end
  local w, h, F, fov = screen()
  if not w then return stop("Dungeon pointer: screen size not readable", 5) end
  local db = saved()
  local key = screenKey(w, h, fov)
  local t = trackers[instance]
  if not t then
    t = Z.Track.new(Z.points, { K = db.K[key] })
    trackers[instance] = t
  end
  t:resume()
  local kind, id = ST.GetSuperTrackedMapPin()
  local s = { tracker = t, key = key, instance = instance, t0 = now, foreign = {},
    kept = { kind = kind, pin = id and id > 0 and id or nil, quest = ST.GetSuperTrackedQuestID(),
      way = ST.IsSuperTrackingUserWaypoint() } }
  local f = SuperTrackedFrame
  if f and f.GetAlpha and f.SetAlpha then
    s.alpha, s.marker = f:GetAlpha(), f
    f:SetAlpha(0)
  end
  if db.log ~= false then
    s.log = { ("start instance=%s screen=%s F=%.2f zoom=%s K=%s pivot=%s points=%d"):format(tostring(instance), key, F,
      tostring(GetCameraZoom and GetCameraZoom()), tostring(t.K), tostring(t.pivot), #Z.points) }
    db.log = s.log
  end
  session = s
end

-- The player (or another addon) chose a tracking target while we held it: that choice is what is given back.
local function foreign(s, now, kept)
  s.kept = kept
  s.target, s.pin, s.waiting = nil, nil, nil
  s.pauseUntil = now + 2
  local f = s.foreign
  f[#f + 1] = now
  while f[1] and now - f[1] > 20 do table.remove(f, 1) end
  logLine(s, ("foreign %.2f"):format(now - s.t0))
  if #f >= 4 then stop("Dungeon pointer: something else keeps changing the tracking arrow", 15) end
end

local function draw(st, now)
  if not (st and st.n and map and project) then
    dot:Hide()
    shown.x = nil
    say(("Finding you (%d seen, %d behind). Turn the camera until you see the horizon."):format(
      st and st.direct or 0, st and st.back or 0))
    return
  end
  local x, y, inside = KoboldDB.Maps.floorSpot(map, st.n, st.w)
  if not inside then
    dot:Hide()
    shown.x = nil
    say("")
    return
  end
  -- Ease in map shares, then place: panning and zooming stay immediate.
  local dt = now - (shown.at or now)
  shown.at = now
  local fresh = st.state == "live" or st.state == "held"
  local jump = not shown.x or (fresh and not shown.fresh)      -- found again: go there, do not slide there
    or math.abs(x - shown.x) * map.w > 15 or math.abs(y - shown.y) * map.h > 15
  shown.fresh = fresh
  if jump then
    shown.x, shown.y = x, y
  else
    local rest = math.exp(-dt / 0.1)
    shown.x, shown.y = x + (shown.x - x) * rest, y + (shown.y - y) * rest
  end
  local px, py = project(shown.x, shown.y)
  if not (px and py) then
    dot:Hide()
    say("")
    return
  end
  player:Face(W.playerFacing())
  dot:ClearAllPoints()
  dot:SetPoint("CENTER", holder, "TOPLEFT", px, -py)
  dot:SetAlpha(st.state == "old" and 0.45 or st.state == "coast" and 0.8 or 1)
  dot:Show()
  if st.state == "old" then
    say("Last known place. Turn the camera until you see the horizon.")
  else
    say("")
  end
end

-- A dungeon page can be ready before the instance ID. Keep the visible
-- layer listening until they match, without borrowing the tracking target.
local function ready(now)
  if retryAt and now < retryAt then return false end
  local id = IsInInstance() and select(8, GetInstanceInfo()) or nil
  if id ~= instance then
    if session then stop() end
    instance, map = id, nil
  end
  if map then return true end
  map = id and Z.bounds(page, id) or nil
  if not map then
    if session then stop() end
    retryAt = now + 0.25
    say(id and "No measured map for this floor." or "")
    return false
  end
  retryAt = nil
  return true
end

local function questBusy()
  local q = QuestMapFrame
  if not q then return false end
  if q.DetailsFrame and q.DetailsFrame:IsShown() then return true end
  return q:IsVisible() and q:IsMouseOver()
end

local function update()
  local now = GetTime()
  if not enabled or not project then return end
  if blockedUntil then
    if now < blockedUntil then return end
    blockedUntil = nil
  end
  if not ready(now) then return end
  if questBusy() then
    if session then stop() end
    say("Pointer paused while using the quest map")
    return
  end
  if not session then begin(now) end
  local s = session
  if not s then return end
  local t = s.tracker
  local w, h, F = screen()
  if not w then return stop("Dungeon pointer: screen size not readable", 5) end
  local scr = { w = w, h = h }
  local kind, pin = ST.GetSuperTrackedMapPin()
  if s.pauseUntil then
    if now < s.pauseUntil then return draw(t.status, now) end
    s.pauseUntil = nil
    -- what is tracked now is what the player wants back
    s.kept = { kind = kind, pin = pin and pin > 0 and pin or nil, quest = ST.GetSuperTrackedQuestID(),
      way = ST.IsSuperTrackingUserWaypoint() }
  elseif s.target then
    if pin and pin ~= 0 and kind == TAXI and pin == s.pin then
      s.waiting = nil
      local x, y, clamped = sample(h)
      s.hidden = (not x and y == "hidden") and (s.hidden or 0) + 1 or 0
      local got = t:read(s.target, x, y, clamped, now, scr)
      if s.log and now - s.t0 <= LOG_SECONDS then
        logLine(s, x and ("%.3f %d %.2f %.2f %s"):format(now - s.t0, s.pin, x, y, got == "direct" and "d" or got == "back" and "b" or "e")
          or ("%.3f %d - %s"):format(now - s.t0, s.pin, tostring(y)))
      end
    elseif not pin or pin == 0 then
      local quest = ST.GetSuperTrackedQuestID()
      if ST.IsSuperTrackingUserWaypoint() then return foreign(s, now, { way = true }) end
      if quest and quest > 0 then return foreign(s, now, { quest = quest }) end
      -- The getter can lag the setter. Wait a moment; a flight point the game will not track is skipped.
      s.waiting = s.waiting or now
      if now - s.waiting <= 0.3 then return draw(t.status, now) end
      s.waiting = nil
      t:read(s.target, nil, nil, nil, now, scr)
      logLine(s, ("%.3f %d - refused"):format(now - s.t0, s.pin))
    else
      return foreign(s, now, { kind = kind, pin = pin })
    end
  end
  local zoom = GetCameraZoom and GetCameraZoom() or 0
  if secret(zoom) or type(zoom) ~= "number" then zoom = 0 end
  local facing = W.playerFacing()
  if secret(facing) or type(facing) ~= "number" then facing = nil end
  local env = { now = now, w = w, h = h, F = F, zoom = zoom, speed = speedNow(), facing = facing,
    centre = { map.north - map.h / 2, map.west - map.w / 2 } }
  local st = t:step(env)
  if s.log and now - s.t0 <= LOG_SECONDS and (st.how or now - (s.logAt or 0) >= 1) then
    s.logAt = now
    local c = t.cam
    logLine(s, ("fit %.3f how=%s state=%s rms=%s seen=%d behind=%d edge=%d zoom=%.1f speed=%s at=%s cam=%s"):format(now - s.t0,
      tostring(st.how), tostring(st.state), st.rms and ("%.3f"):format(st.rms) or "-", st.direct, st.back, st.edge, zoom,
      tostring(env.speed), st.n and ("%.1f,%.1f,%.1f"):format(st.n, st.w, st.z) or "-",
      c and ("%.1f,%.1f,%.1f,%.4f,%.4f"):format(c[1], c[2], c[3], c[4], c[5]) or "-"))
  end
  draw(st, now)
  if (s.hidden or 0) >= 60 and not (st.state == "live" or st.state == "held") then
    say("The game is hiding the tracking arrow right now.")
  end
  s.target = t:next(env)
  s.pin = Z.points[s.target][1]
  ST.SetSuperTrackedMapPin(TAXI, s.pin)
end

local function tick()
  local ok, err = pcall(update)
  if not ok then
    if dot then dot:Hide() end
    stop("Dungeon pointer: stopped on an error. /candlepointer on to retry.", 30)
    print("Dungeon pointer: " .. tostring(err))
  end
end

local function hide()
  project, map, instance = nil, nil, nil
  page, retryAt = nil, nil
  shown.x = nil
  if holder then holder:SetScript("OnUpdate", nil) end
  if dot then dot:Hide() end
  stop()
  say("")
end

W.mapLayer{
  key = "candleZF", level = 240,
  build = function(h)
    holder = h
    notice = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    notice:SetPoint("BOTTOM", h, "BOTTOM", 0, 26)
    player = NS.Skin.player(h)
    player:Set(W.YOU_SIZE)
    dot = player.frame
    dot:Hide()
    h:SetScript("OnHide", function() retryAt = nil; stop() end)
  end,
  place = function(h, ctx)
    local art = ctx.art
    if not enabled or not art or not art.art or art.cave then
      hide()
      return
    end
    if not page or page.art ~= art.art or page.floor ~= art.floor or page.fallback ~= art.fallback then
      -- another floor or picture: the same tracking goes on, drawn on the new page
      page, map, retryAt = art, nil, nil
      shown.x = nil
    end
    project = ctx.toPixel
    h:SetScript("OnUpdate", tick)
    if session and map then draw(session.tracker.status, GetTime()) end
  end,
  hide = hide,
}

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGOUT", "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING" }) do
  pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_STARTED_MOVING" then
    moving = true
  elseif event == "PLAYER_STOPPED_MOVING" then
    moving = false
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    retryAt = nil
    if event == "PLAYER_ENTERING_WORLD" then trackers, moving = {}, nil end
    if enabled then W.layerDirty("candleZF") end
  else
    stop()
  end
end)

SLASH_KOBOLDSCANDLEZF1 = "/candlezf"
SLASH_KOBOLDSCANDLEZF2 = "/candlepointer"
SlashCmdList.KOBOLDSCANDLEZF = function(arg)
  arg = type(arg) == "string" and arg:lower():match("^%s*(.-)%s*$") or ""
  if arg == "on" or arg == "off" then
    enabled = arg == "on"
    blockedUntil = nil
    hide()
    W.layerDirty()
  elseif arg == "log on" or arg == "log off" then
    saved().log = arg == "log on" and {} or false
  end
  local t = instance and trackers[instance]
  local st = t and t.status
  print("Dungeon pointer " .. (enabled and "on" or "off") .. ". /candlepointer on | off | log on | log off.")
  if st then
    print(("  %s; landmarks seen %d, behind %d, on an edge %d; last fit %s px; bottom edge %s; fits kept %d of %d"):format(
      st.state or "no place yet", st.direct, st.back, st.edge, st.rms and ("%.2f"):format(st.rms) or "-",
      t.K and "measured" or t.kBad and "not usable on this screen" or "not measured yet", t.stats.taken, t.stats.fits))
  end
  if status and status ~= "" then print("  " .. status) end
end
