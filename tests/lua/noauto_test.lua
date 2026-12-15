-- No automation (PLAN.md 3.8, CLAUDE.md's hard rule as reworded 2026-11-19). Candle acts on a quest only when the
-- player presses a control of Candle's that names the action (share, abandon through the game's own "are you
-- sure", track, stop tracking). This test reads every file the addon has (every .lua and .xml of the folder and every
-- file the .toc lists, sub-folders included) and fails on:
--
--  1. FORBIDDEN names anywhere, as a WHOLE identifier, comments and strings included: accepting, completing or
--     abandoning a quest, taking a reward, picking a quest or an option at a giver, selecting a log entry the old
--     way, super-tracking, the abandon popup's accept handler; and a :Click() / "Click" on any button.
--  2. STRICT names (the calls behind the three buttons, the selection, the abandon popup): only in Game.lua, each
--     inside ONE top-level `local function` (its holder).
--  3. A holder named anywhere but directly before "(": inside its own body, another holder, an entry
--     (Game.track / share / abandon), or Game.questStatus as `holder(nil)` (the status lines ask for the names).
--  4. An ENTRY (Game.track / Game.share / Game.abandon, through NS.Game, KoboldsCandleNS.Game or a local alias of
--     it) named anywhere except: its own definition in Game.lua; a presence test `type(x)` / `isFn(x)`; and a CALL
--     (`x(` or `pcall(x, ...`) inside the allow-listed functions: QuestSheet.lua A:click (all three), Panel.lua
--     Panel.rowClick (track). Indexing NS.Game with [ ] outside Game.lua, and Game.call / Game.fnAt outside it, fail.
--  5. A holder, an entry or an allow-listed function whose body registers an event, a timer, a slash command or a
--     script (NS.on, onEvent, NS.after, C_Timer, NS.command, SetScript, HookScript, hooksecurefunc, RegisterEvent).
--  6. A click function (`:click(` / `.click(`, `rowClick(`) called anywhere but inside a closure written on a line that
--     sets an OnClick script or makes a button.
--  7. StaticPopupDialogs anywhere but Game.lua, and there only read for its existence: `rawget(_G,
--     "StaticPopupDialogs")` and `type(<it>.ABANDON_QUEST...)` (nothing called on it, nothing written).
--  8. A name built at run time: `..` next to a name-like string holding Quest / Watch / Abandon / Accept / Complete
--     / Gossip / Push / Reward / Popup / Select / Waypoint / SuperTrack / UiMapPoint; `_G[...]` or `rawget(_G, ...)`
--     with a key that is not a plain string, outside a short allow list of read-only lookups; `C_Map[...]` or
--     `rawget(C_Map, ...)` with any key but a getter's plain string (Get / Is / Has / Can; S27 review SF1);
--     loadstring / getglobal / setglobal / setfenv. (Rule 1 names, since S27, the game's waypoint calls,
--     C_SuperTrack and UiMapPoint too: Candle never sets, clears or super-tracks the game's own map pin, M1-085.)
-- 10. The chat link (MF1 of the tabs' review, 2026-12-14; the owner asked for it: "A shift click with chat open linking
--     the item would be great if possible"): ChatEdit_InsertLink is a STRICT name (rule 2: one holder in Game.lua,
--     insertLink), Game.chatLink an ENTRY (rule 4) allowed only in HubTabItems.pressRow and HubTabProfs' P.chatLink;
--     P.chatLink is named only as a call inside P.pressRow (VIA); and each of those press functions is named only in
--     its definition or on a line that sets an OnClick script or makes a chip / button (PRESS_FROM_CLICK).
--     M1-086: the current client's insert (ChatFrameUtil.InsertLink: "InsertLink" as a whole name) is STRICT too, in the
--     same holder; the game's calls that OPEN the chat box (OpenChat, ChatFrame_OpenChat, LinkItem, TryInsertChatLink)
--     are FORBIDDEN (rule 1): Candle fills only a box the player has open.
--  9. The game's map (as rewritten for slice S23 of the one-window plan, 2026-12-13: "Map" and "Show on map" open
--     Candle's own window, so the owner's yes to turning the game's map, M1-036-D1, is unused):
--     a. the calls that turn the game's map (SetMapID, NavigateToParentMap, NavigateToCursor, NavigateToMap) are named
--        in NO file, comments and strings included;
--     b. the game's own ways to open its map (ToggleWorldMap, ShowUIPanel, HideUIPanel, OpenWorldMap, ToggleFrame) are
--        named, in code, only in WorldMap.lua, and there only in WM.openGame and WM.openWays or a plain table of their
--        names (review of S10, Should 2); and outside WorldMap.lua nothing shows the game's map frame itself: no Show or
--        SetShown on WorldMapFrame or on a name the file assigns it to (`local wm = rawget(_G, "WorldMapFrame")`),
--        written as a method (wm:Show()), as a field (wm.Show) or by name (call(wm, "Show")). (Review of S23, SF7. A
--        name the file gives the game's map frame must not be used for a frame of ours in the same file.)
--     c. Candle's opener of the game's map (`openGame`, the "Game's map" exception) is named only in its definition
--        in WorldMap.lua, in a presence test, or in Window.lua inside a closure written on a line that sets an
--        OnClick script or makes a chip / button; and in the whole addon at most ONE such click names it (the
--        "Game's map" chip).
--     `WikiMap.show` is no longer a map opener in this rule's sense: it opens a window of ours.
-- Rules 3 to 8 read the code with comments taken out (strings stay). That a click is the only way in is also checked
-- at run time by tests/lua/actions_mock.lua (every event, slash command, timer and hover).
-- Known limits (static reading): a function that RETURNS NS.Game, or a name built without `..` (string.format,
-- table.concat), is not seen; actions_mock covers what runs.
--   luajit tests/lua/noauto_test.lua KoboldsCandle
local here = (arg[0]:match("^(.*[/\\])") or "./")
local dir = (arg[1] or (here .. "../../KoboldsCandle")):gsub("[/\\]$", "")

local FORBIDDEN = { "AcceptQuest", "CompleteQuest", "GetQuestReward", "AbandonQuest", "SelectAvailableQuest",
  "SelectActiveQuest", "SetSuperTrackedQuestID", "ConfirmAcceptQuest", "SelectGossipAvailableQuest",
  "SelectGossipActiveQuest", "SelectOption", "SelectQuestLogEntry", "OnAccept", "AcknowledgeAutoAcceptQuest",
  "QuestDetailAcceptButton_OnClick", "QuestRewardCompleteButton_OnClick", "SelectGossipOption",
  "SetUserWaypoint", "ClearUserWaypoint", "SetSuperTrackedUserWaypoint",
  -- S27 review SF1: the whole super-track table and the waypoint's point maker, named anywhere
  "C_SuperTrack", "UiMapPoint",
  -- rule 10 (M1-086): the game's calls that OPEN the chat box (with a link or without); Candle only fills a box the
  -- player has open. Opening one with the link waits for the owner's word.
  "OpenChat", "ChatFrame_OpenChat", "LinkItem", "TryInsertChatLink" }
local STRICT = { "AddQuestWatch", "RemoveQuestWatch", "QuestMapQuestOptions_TrackQuest", "QuestLogPushQuest",
  "QuestMapQuestOptions_ShareQuest", "QuestMapQuestOptions_AbandonQuest", "SetAbandonQuest", "SetSelectedQuest",
  "StaticPopup_Show", "StaticPopup_Hide", "ABANDON_QUEST", "ABANDON_QUEST_WITH_ITEMS",
  "ChatEdit_InsertLink", "InsertLink" }                       -- rule 10: the chat link (old global; ChatFrameUtil's, M1-086)
local STRICT_FILE = "Game.lua"
local ENTRY_NAMES = { "track", "share", "abandon", "chatLink" }
local ENTRY_FNS = { ["Game.track"] = true, ["Game.share"] = true, ["Game.abandon"] = true, ["Game.chatLink"] = true }
local STATUS_FN = "Game.questStatus"
-- file -> function -> entries it may call
local ALLOW = {
  ["QuestSheet.lua"] = { ["A:click"] = { track = true, share = true, abandon = true } },
  ["Panel.lua"] = { ["Panel.rowClick"] = { track = true } },
  ["HubTabItems.lua"] = { ["HubTabItems.pressRow"] = { chatLink = true } },   -- rule 10
  ["HubTabProfs.lua"] = { ["P.chatLink"] = { chatLink = true } },
}
-- rule 10: an allow-listed function that is not itself the click: file -> function -> the one function that may call it
local VIA = { ["HubTabProfs.lua"] = { ["P.chatLink"] = "P.pressRow" } }
-- rule 10: the press functions that reach the chat link, named only where a click is made: file -> names
local PRESS_FROM_CLICK = { ["HubTabItems.lua"] = { "HubTabItems.pressRow" }, ["HubTabProfs.lua"] = { "P.pressRow" } }
-- read-only lookups by a computed key: file -> function names
local DYN_OK = {
  ["Keys.lua"] = { g = true },
  ["QuestSheet.lua"] = { ["Sheet.coinText"] = true },
  ["CandleMap.lua"] = { api = true },
  ["Skin.lua"] = { ["Skin.clientFont"] = true, gfn = true },
  ["Window.lua"] = { freeName = true },   -- is a frame name of ours taken already (read only)
}
local REGISTERS = { "NS%.on%s*%(", "onEvent%s*%(", "NS%.after", "C_Timer", "NS%.command", "SetScript", "HookScript",
  "hooksecurefunc", "RegisterEvent" }
local FRAGMENTS = { "Quest", "Watch", "Abandon", "Accept", "Complete", "Gossip", "Push", "Reward", "Popup", "Select",
  "Waypoint", "SuperTrack", "UiMapPoint" }                    -- the last three: S27 review SF1
-- tables looked up by a computed key (rule 8): _G anywhere outside DYN_OK; C_Map nowhere (S27 review SF1). A literal key
-- is allowed: any for _G (rule 1 still reads it), only a getter's for C_Map (Get / Is / Has / Can ...).
local GETTER = { "Get", "Is", "Has", "Can" }
local function isGetter(key)
  for _, p in ipairs(GETTER) do if key:sub(1, #p) == p and key:sub(#p + 1, #p + 1):match("%u") then return true end end
  return false
end
local DYN_TABLES = { { name = "_G", literalOk = function() return true end, dynOk = true },
                     { name = "C_Map", literalOk = isGetter, dynOk = false } }

local fails, checks = 0, 0
local function check(cond, name)
  checks = checks + 1
  if not cond then fails = fails + 1 io.write("FAIL: " .. name .. "\n") end
  return cond
end

-- whole identifier: not preceded or followed by a letter, digit or underscore
local function hits(text, name)
  local out = {}
  local pattern = "%f[%w_]" .. name .. "%f[^%w_]"
  local line = 1
  for l in (text .. "\n"):gmatch("(.-)\n") do
    if l:find(pattern) then out[#out + 1] = line end
    line = line + 1
  end
  return out
end

local function linesOf(text)
  local t = {}
  for l in (text .. "\n"):gmatch("(.-)\n") do t[#t + 1] = l end
  return t
end

-- The code without its comments (strings kept; the lines stay where they were).
local function code(text)
  local out, i, n = {}, 1, #text
  local function longEnd(at, eqs) local _, e = text:find("]" .. eqs .. "]", at, true) return e or n end
  while i <= n do
    local c = text:sub(i, i)
    if c == "-" and text:sub(i, i + 1) == "--" then
      local eqs = text:match("^%[(=*)%[", i + 2)
      local stop
      if eqs then stop = longEnd(i + 2, eqs) else stop = (text:find("\n", i, true) or (n + 1)) - 1 end
      local chunk = text:sub(i, stop)
      out[#out + 1] = chunk:gsub("[^\n]", " ")
      i = stop + 1
    elseif c == "\"" or c == "'" then
      local j = i + 1
      while j <= n do
        local d = text:sub(j, j)
        if d == "\\" then j = j + 2
        elseif d == c or d == "\n" then break
        else j = j + 1 end
      end
      out[#out + 1] = text:sub(i, j)
      i = j + 1
    elseif c == "[" and text:match("^%[=*%[", i) then
      local eqs = text:match("^%[(=*)%[", i)
      local stop = longEnd(i + 2, eqs)
      out[#out + 1] = text:sub(i, stop)
      i = stop + 1
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
  return table.concat(out)
end

-- The top-level functions of a file: { { name, from, to, isLocal } } (a header at column 0, its `end` at column 0).
local function functions(text)
  local out, cur = {}, nil
  local line = 1
  for l in (text .. "\n"):gmatch("(.-)\n") do
    local name = l:match("^local function ([%w_]+)%s*%(")
    local isLocal = name ~= nil
    if not name then name = l:match("^function ([%w_%.:]+)%s*%(") end
    if not name then name = l:match("^local ([%w_]+)%s*=%s*function%s*%(") isLocal = name ~= nil end
    if name and not cur then
      cur = { name = name, from = line, isLocal = isLocal }
      if l:gsub("%s*%-%-.*$", ""):match("%f[%w]end%s*$") then
        cur.to = line out[#out + 1] = cur cur = nil                     -- a one-line function
      end
    elseif cur and l:match("^end") then
      cur.to = line out[#out + 1] = cur cur = nil
    end
    line = line + 1
  end
  return out
end
local function enclosing(fns, line)
  for _, f in ipairs(fns) do if line >= f.from and line <= f.to then return f end end
  return nil
end
local function bodyOf(lines, f) return table.concat(lines, "\n", f.from, f.to) end

-- Every match of a Lua pattern in a set of lines: { line, s, e, text } (s, e: columns in that line).
local function finds(lines, pattern)
  local out = {}
  for ln, l in ipairs(lines) do
    local from = 1
    while true do
      local s, e = l:find(pattern, from)
      if not s then break end
      out[#out + 1] = { line = ln, s = s, e = e, text = l }
      from = e + 1
    end
  end
  return out
end

-- The strict check (rules 2, 3). -> problems, holders
local function strictProblems(fileName, text)
  local bad = {}
  local fns = functions(text)
  local holders = {}
  for _, name in ipairs(STRICT) do
    local lines = hits(text, name)
    if #lines > 0 then
      if fileName ~= STRICT_FILE then
        bad[#bad + 1] = fileName .. " names " .. name .. " on line(s) " .. table.concat(lines, ", ") .. " (only " .. STRICT_FILE .. " may)"
      else
        local holder = nil
        for _, ln in ipairs(lines) do
          local f = enclosing(fns, ln)
          if not f then
            bad[#bad + 1] = name .. " on line " .. ln .. " is outside every function"
          elseif not f.isLocal then
            bad[#bad + 1] = name .. " on line " .. ln .. " is in " .. f.name .. ", which is not a local function"
          elseif holder and holder ~= f then
            bad[#bad + 1] = name .. " is in two functions: " .. holder.name .. " and " .. f.name .. " (line " .. ln .. ")"
          else
            holder = f
          end
        end
        if holder then holders[holder.name] = holder end
      end
    end
  end
  -- rule 3: a holder is named only as a call, from itself, another holder, an entry, or questStatus with nil
  local lines = linesOf(code(text))
  for hname, h in pairs(holders) do
    for _, m in ipairs(finds(lines, "%f[%w_]" .. hname .. "%f[^%w_]")) do
      if m.line ~= h.from then
        local f = enclosing(fns, m.line)
        local after = m.text:sub(m.e + 1)
        local before = m.text:sub(1, m.s - 1)
        local where = f and f.name or "no function"
        local okWhere
        if before:match("[%.:]$") then
          okWhere = false                                         -- a field of something: not this local
        elseif not after:match("^%s*%(") then
          okWhere = false                                         -- handed out as a value
        elseif f and f.name == STATUS_FN then
          okWhere = after:match("^%s*%(%s*nil%s*%)") ~= nil
        else
          okWhere = f ~= nil and (f == h or ENTRY_FNS[f.name] or holders[f.name] ~= nil)
        end
        if not okWhere then
          bad[#bad + 1] = hname .. " (it holds a game-changing call) is named on line " .. m.line .. " in " .. where
            .. ": only as a call from Game.track / share / abandon or another holder, or as " .. hname .. "(nil) in questStatus"
        end
      end
    end
  end
  return bad, holders
end

-- The aliases of NS.Game in a file: local names assigned from a chain that ends in Game.
local function aliasesOf(lines)
  local out = { Game = true }
  for _, l in ipairs(lines) do
    -- the chain must END in Game (NS.Game, KoboldsCandleNS.Game, "NS.Game or {}"), not go on (Game.savedChar(...))
    for name, rest in l:gmatch("local%s+([%w_]+)%s*=%s*[%w_%.]*%f[%w_]Game%f[^%w_]%s*(.?)") do
      if not rest:match("[%.:%[%(]") then out[name] = true end
    end
    for name, rest in l:gmatch("^%s*([%w_]+)%s*=%s*[%w_%.]*%f[%w_]Game%f[^%w_]%s*(.?)") do
      if not rest:match("[%.:%[%(]") then out[name] = true end
    end
  end
  return out
end

-- Rules 4 to 8 for one file's code. -> problems
local function entryProblems(fileName, text, holders)
  local bad = {}
  local fns = functions(text)
  local lines = linesOf(code(text))
  local aliases = aliasesOf(lines)
  local allow = ALLOW[fileName] or {}
  -- rule 4
  for alias in pairs(aliases) do
    for _, en in ipairs(ENTRY_NAMES) do
      for _, m in ipairs(finds(lines, "%f[%w_]" .. alias .. "%." .. en .. "%f[^%w_]")) do
        local before, after = m.text:sub(1, m.s - 1), m.text:sub(m.e + 1)
        local chainStart = before:match("()[%w_%.]*$")
        local pre = before:sub(1, chainStart - 1)
        local f = enclosing(fns, m.line)
        local fname = f and f.name or "no function"
        local isDef = fileName == STRICT_FILE and m.text:match("^function [%w_%.]*Game%." .. en .. "%s*%(") ~= nil
          and f and f.from == m.line
        local presence = (pre:match("type%s*%(%s*$") or pre:match("isFn%s*%(%s*$")) and after:match("^%s*%)")
        local isCall = after:match("^%s*%(") or (pre:match("pcall%s*%(%s*$") and (after:match("^%s*,") or after:match("^%s*%)")))
        local ok = isDef or presence or (isCall and allow[fname] and allow[fname][en])
        if not ok then
          bad[#bad + 1] = fileName .. " line " .. m.line .. " (" .. fname .. ") names Game." .. en
            .. ": only a presence test type()/isFn(), or a call inside an allow-listed click function"
        end
      end
      for _, m in ipairs(finds(lines, "%f[%w_]" .. alias .. "%s*%[")) do
        if fileName ~= STRICT_FILE then
          bad[#bad + 1] = fileName .. " line " .. m.line .. " indexes NS.Game with [ ]"
        end
      end
    end
  end
  if fileName ~= STRICT_FILE then
    for _, m in ipairs(finds(lines, "%f[%w_]Game%.(call)%f[^%w_]")) do
      bad[#bad + 1] = fileName .. " line " .. m.line .. " names Game.call (any call by its name): only Game.lua may"
    end
    for _, m in ipairs(finds(lines, "%f[%w_]Game%.fnAt%f[^%w_]")) do
      bad[#bad + 1] = fileName .. " line " .. m.line .. " names Game.fnAt: only Game.lua may"
    end
  end
  -- rule 10: a VIA function named only as its definition or a call inside its one caller
  for fname, caller in pairs(VIA[fileName] or {}) do
    local short = fname:match("[%w_]+$")
    local whole = "%f[%w_]" .. fname:gsub("[%.%-%+%*%?%^%$%(%)%[%]%%]", "%%%0") .. "%f[^%w_]"
    for _, m in ipairs(finds(lines, whole)) do
      local f = enclosing(fns, m.line)
      local isDef = f and f.from == m.line and f.name == fname
      local isCall = m.text:sub(m.e + 1):match("^%s*%(") and f and f.name == caller
      if not (isDef or isCall) then
        bad[#bad + 1] = fileName .. " line " .. m.line .. " names " .. short .. " (it reaches the chat link): only as a call inside " .. caller
      end
    end
  end
  -- rule 10: the press functions named only in their definition or on a line that makes a click
  for _, fname in ipairs(PRESS_FROM_CLICK[fileName] or {}) do
    local short = fname:match("[%w_]+$")
    for _, m in ipairs(finds(lines, "%f[%w_]" .. short .. "%f[^%w_]")) do
      local f = enclosing(fns, m.line)
      local isDef = f and f.from == m.line and f.name == fname
      local onClick = m.text:find("\"OnClick\"", 1, true) or m.text:find("chip%s*%(") or m.text:find("button%s*%(")
      if not (isDef or onClick) then
        bad[#bad + 1] = fileName .. " line " .. m.line .. " names " .. short .. " (it reaches the chat link) outside a line that makes a click"
      end
    end
  end
  -- rule 5
  local guarded = {}
  for _, f in ipairs(fns) do
    if holders[f.name] or (fileName == STRICT_FILE and ENTRY_FNS[f.name]) or allow[f.name] then guarded[#guarded + 1] = f end
  end
  for _, f in ipairs(guarded) do
    local body = bodyOf(lines, f)
    for _, pat in ipairs(REGISTERS) do
      if body:find(pat) then
        bad[#bad + 1] = fileName .. ": " .. f.name .. " reaches the game's actions and registers something (" .. pat .. ")"
      end
    end
  end
  -- rule 6: a click function called only inside a closure made for an OnClick script or a button
  for _, pat in ipairs({ "[:%.]click%s*%(", "rowClick%s*%(" }) do
    for _, m in ipairs(finds(lines, pat)) do
      if not m.text:match("^function ") then
        local okHere = false
        for ln = m.line, 1, -1 do
          local l = lines[ln]
          local upto = ln == m.line and l:sub(1, m.s - 1) or l
          if upto:find("function%s*%(") or upto:match("^function ") or upto:match("^local function ") then
            okHere = (upto:find("\"OnClick\"", 1, true) or upto:find("button%s*%(")) ~= nil
            break
          end
        end
        if not okHere then
          bad[#bad + 1] = fileName .. " line " .. m.line .. " calls a click function outside an OnClick closure"
        end
      end
    end
  end
  -- rule 7
  for _, m in ipairs(finds(lines, "%f[%w_]StaticPopupDialogs%f[^%w_]")) do
    local before, after = m.text:sub(1, m.s - 1), m.text:sub(m.e + 1)
    local ok = fileName == STRICT_FILE and (
      (before:match("rawget%s*%(%s*_G%s*,%s*\"$") and after:match("^\"%s*%)"))
      or (before:match("type%s*%(%s*$") and (after:match("^%s*%)") or after:match("^%.ABANDON_QUEST[%w_]*%s*%)"))))
    if not ok then bad[#bad + 1] = fileName .. " line " .. m.line .. ": StaticPopupDialogs used beyond reading that a dialog exists" end
  end
  if fileName == STRICT_FILE then
    local dlg = {}
    for _, l in ipairs(lines) do
      local a = l:match("local%s+([%w_]+)%s*=%s*rawget%s*%(%s*_G%s*,%s*\"StaticPopupDialogs\"%s*%)")
      if a then dlg[a] = true end
    end
    for a in pairs(dlg) do
      for _, m in ipairs(finds(lines, "%f[%w_]" .. a .. "%f[^%w_]")) do
        local before, after = m.text:sub(1, m.s - 1), m.text:sub(m.e + 1)
        local ok = before:match("local%s+$") or (before:match("type%s*%(%s*$")
          and (after:match("^%s*%)") or after:match("^%.ABANDON_QUEST[%w_]*%s*%)")))
        if not ok then bad[#bad + 1] = fileName .. " line " .. m.line .. ": the dialog table (" .. a .. ") used beyond reading that a dialog exists" end
      end
    end
  end
  -- rule 8
  for _, m in ipairs(finds(lines, "%.%.")) do
    local sL = m.text:sub(1, m.s - 1):match("[\"']([%w_%.:]+)[\"']%s*$")
    local sR = m.text:sub(m.e + 1):match("^%s*[\"']([%w_%.:]+)[\"']")
    for _, s in ipairs({ sL or "", sR or "" }) do
      for _, frag in ipairs(FRAGMENTS) do
        if s:find(frag, 1, true) then
          bad[#bad + 1] = fileName .. " line " .. m.line .. " builds a name with .. from \"" .. s .. "\""
        end
      end
    end
  end
  for _, tb in ipairs(DYN_TABLES) do
    for _, pat in ipairs({ "%f[%w_]" .. tb.name .. "%s*%[", "rawget%s*%(%s*" .. tb.name .. "%s*," }) do
      for _, m in ipairs(finds(lines, pat)) do
        local after = m.text:sub(m.e + 1)
        local lit = after:match("^%s*\"([^\"]*)\"%s*[%]%)]")
        if lit then
          if not tb.literalOk(lit) then
            bad[#bad + 1] = fileName .. " line " .. m.line .. " looks up " .. tb.name .. "'s \"" .. lit
              .. "\" by name: only a getter's may be (Get / Is / Has / Can)"
          end
        else
          local f = enclosing(fns, m.line)
          local okDyn = tb.dynOk and f and DYN_OK[fileName] and DYN_OK[fileName][f.name]
          if not okDyn then
            bad[#bad + 1] = fileName .. " line " .. m.line .. " (" .. (f and f.name or "no function")
              .. ") looks up " .. (tb.name == "_G" and "a global" or tb.name .. "'s call") .. " by a computed key"
          end
        end
      end
    end
  end
  for _, name in ipairs({ "loadstring", "getglobal", "setglobal", "setfenv" }) do
    for _, m in ipairs(finds(lines, "%f[%w_]" .. name .. "%f[^%w_]")) do
      bad[#bad + 1] = fileName .. " line " .. m.line .. " uses " .. name
    end
  end
  return bad
end

-- Rule 1 for one file's raw text. -> problems
local function forbiddenProblems(fileName, text)
  local bad = {}
  for _, name in ipairs(FORBIDDEN) do
    local lines = hits(text, name)
    if #lines > 0 then bad[#bad + 1] = fileName .. " names " .. name .. " on line(s) " .. table.concat(lines, ", ") end
  end
  for _, pat in ipairs({ ":%s*Click%s*%(", "%.Click%f[^%w_]", "[\"']Click[\"']" }) do
    local ln = 0
    for l in (text .. "\n"):gmatch("(.-)\n") do
      ln = ln + 1
      if l:find(pat) then bad[#bad + 1] = fileName .. " clicks a button by code on line " .. ln end
    end
  end
  return bad
end

-- Rule 9. The names that turn the game's map: in no file, raw text (comments and strings included). -> problems
local MAP_TURNS = { "SetMapID", "NavigateToParentMap", "NavigateToCursor", "NavigateToMap" }
local function turnProblems(fileName, text)
  local bad = {}
  for _, name in ipairs(MAP_TURNS) do
    local lines = hits(text, name)
    if #lines > 0 then bad[#bad + 1] = fileName .. " names " .. name .. " (a call that turns the game's map) on line(s) " .. table.concat(lines, ", ") end
  end
  return bad
end

-- Rule 9 for one Lua file's code. -> problems; every click that names the opener is added to OPENER_CLICKS
local GAME_MAP_FILE = "WorldMap.lua"
local OPENER_FILE = "Window.lua"           -- the "Game's map" chip lives there
local MAP_OPENER = "openGame"
local GAME_OPENS = { "ToggleWorldMap", "ShowUIPanel", "HideUIPanel", "OpenWorldMap", "ToggleFrame" }
-- inside GAME_MAP_FILE they may be named only in these top-level functions (the "Game's map" chip's way and the
-- debug's look at the ways), or on a line that is a plain table of their names (WM.OPEN_WAYS, WM.OPEN_LOOKED);
-- review of S10, Should 2: the Compendium button's click must not reach them
local GAME_OPENS_IN = { "WM.openGame", "WM.openWays" }
local MAP_FRAME = "WorldMapFrame"
local FRAME_SHOWS = { "Show", "SetShown" }
local OPENER_CLICKS = {}
local function magic(name) return (name:gsub("[%.%-%+%*%?%^%$%(%)%[%]%%]", "%%%0")) end
local function mapProblems(fileName, text)
  local bad = {}
  local lines = linesOf(code(text))
  -- the names the game's map frame goes by in this file: its own, and whatever the file assigns it to
  local holders = { MAP_FRAME }
  if fileName ~= GAME_MAP_FILE then
    local seenHolder = { [MAP_FRAME] = true }
    for _, l in ipairs(lines) do
      local nm = l:match("([%a_][%w_%.]*)%s*=[^=].*%f[%w_]" .. MAP_FRAME .. "%f[^%w_]")
      if nm and not seenHolder[nm] then seenHolder[nm] = true holders[#holders + 1] = nm end
    end
  end
  local function enclosing(ln, upto)
    for back = ln, 1, -1 do
      local l = back == ln and upto or lines[back]
      if l:find("function%s*%(") or l:match("^function ") or l:match("^local function ") then return l, back end
    end
    return nil
  end
  for ln, l in ipairs(lines) do
    local s0 = l:find("%f[%w_]" .. MAP_OPENER .. "%f[^%w_]")
    if s0 then
      local ok = (fileName == GAME_MAP_FILE and l:match("^function WM%.openGame%s*%("))
        or l:match("isFn%s*%([%w_%.]*" .. MAP_OPENER .. "%s*%)") or l:match("type%s*%([%w_%.]*" .. MAP_OPENER .. "%s*%)")
      if not ok then
        local head = enclosing(ln, l:sub(1, s0 - 1))
        local click = head ~= nil and (head:find("\"OnClick\"", 1, true) or head:find("chip%s*%(") or head:find("button%s*%(")) ~= nil
        if click and fileName == OPENER_FILE then
          OPENER_CLICKS[#OPENER_CLICKS + 1] = fileName .. " line " .. ln
        elseif click then
          bad[#bad + 1] = fileName .. " line " .. ln .. " reaches " .. MAP_OPENER .. " from a click outside " .. OPENER_FILE
        else
          bad[#bad + 1] = fileName .. " line " .. ln .. " reaches " .. MAP_OPENER .. " outside a click"
        end
      end
    end
    if fileName == GAME_MAP_FILE then
      for _, name in ipairs(GAME_OPENS) do
        if l:find("%f[%w_]" .. name .. "%f[^%w_]") then
          local list = l:match("^WM%.OPEN_%u+%s*=%s*{[%s\"%w_:,]*}%s*$") ~= nil
          local top
          for back = ln, 1, -1 do
            local h = lines[back]
            if h:match("^function ") or h:match("^local function ") then top = h break end
            if back < ln and h:match("^end") then break end
          end
          local allowed = list
          for _, fn in ipairs(GAME_OPENS_IN) do
            if top and top:match("^function " .. magic(fn) .. "%s*%(") then allowed = true end
          end
          if not allowed then
            bad[#bad + 1] = fileName .. " line " .. ln .. " names " .. name .. " outside " .. table.concat(GAME_OPENS_IN, " and ")
              .. " (only the \"Game's map\" chip opens the game's map)"
          end
        end
      end
    end
    if fileName ~= GAME_MAP_FILE then
      for _, name in ipairs(GAME_OPENS) do
        if l:find("%f[%w_]" .. name .. "%f[^%w_]") then
          bad[#bad + 1] = fileName .. " line " .. ln .. " names " .. name .. " (the game's map is opened only in " .. GAME_MAP_FILE .. ")"
        end
      end
      for _, holder in ipairs(holders) do
        local h = "%f[%w_]" .. magic(holder)
        for _, show in ipairs(FRAME_SHOWS) do
          if l:find(h .. "%s*[:%.]%s*" .. show .. "%f[^%w_]") or l:find(h .. "%s*,%s*[\"']" .. show .. "[\"']") then
            bad[#bad + 1] = fileName .. " line " .. ln .. " shows the game's map frame (" .. holder .. ", " .. show
              .. "); only " .. GAME_MAP_FILE .. " may"
          end
        end
      end
    end
  end
  return bad
end

local function allProblems(fileName, text)
  local out = forbiddenProblems(fileName, text)
  for _, p in ipairs(turnProblems(fileName, text)) do out[#out + 1] = p end
  local isLua = fileName:match("%.lua$") ~= nil
  local probs, holders = strictProblems(fileName, text)
  for _, p in ipairs(probs) do out[#out + 1] = p end
  if isLua then
    for _, p in ipairs(entryProblems(fileName, text, holders)) do out[#out + 1] = p end
    for _, p in ipairs(mapProblems(fileName, text)) do out[#out + 1] = p end
  end
  return out, holders
end

-- ---- the matcher and the checks themselves ------------------------------------------------------------------------
check(#hits("C_QuestLog.AcceptQuest()", "AcceptQuest") == 1, "matcher: a call is found")
check(#hits("x = 'AbandonQuest'", "AbandonQuest") == 1, "matcher: a string is found")
check(#hits("C_QuestInfoSystem.GetQuestRewardSpells(id)", "GetQuestReward") == 0, "matcher: a longer name is not a match")
check(#hits("AutoAcceptQuests = 1", "AcceptQuest") == 0, "matcher: a name inside a longer one is not a match")
check(#hits("GetQuestReward(1)", "GetQuestReward") == 1, "matcher: exact name found")
check(hits("a\nb\nSelectActiveQuest", "SelectActiveQuest")[1] == 3, "matcher: line numbers")
check(#hits("QuestMapQuestOptions_AbandonQuest(id)", "AbandonQuest") == 0, "matcher: Blizzard's abandon page function is not the abandon call")
check(#hits("C_QuestLog.SetAbandonQuest()", "AbandonQuest") == 0, "matcher: marking is not the abandon call")
check(#hits("C_QuestLog.GetAbandonQuest()", "AbandonQuest") == 0, "matcher: reading the mark is not the abandon call")
check(#hits("ABANDON_QUEST_WITH_ITEMS", "ABANDON_QUEST") == 0, "matcher: the items popup is its own name")
check(code("a = 1 -- Game.track(1)\nb = '--x' -- c\n--[[ long\n comment ]] d"):find("Game.track", 1, true) == nil,
  "code(): a comment is taken out")
check(code("b = '--x' -- c"):find("'--x'", 1, true) ~= nil, "code(): a string holding -- stays")
check(select(2, code("a\n--[[x\ny]]\nb"):gsub("\n", "")) == 3, "code(): the lines stay where they were")

local GOOD = table.concat({
  "local function setWatch(q)", "  local x = \"C_QuestLog.AddQuestWatch\"", "  return x", "end",
  "local function pick(q)", "  return \"C_QuestLog.SetSelectedQuest\"", "end",
  "function Game.track(id)", "  return setWatch(id)", "end",
  "function Game.share(id)", "  return pick(id)", "end",
  "function Game.questStatus()", "  return setWatch(nil)", "end" }, "\n")
local function clean(name, text) local p = allProblems(name, text) return #p == 0, p[1] end
check(clean("Game.lua", GOOD), "strict: one holder per name, reached from an entry point: clean")
check(not clean("Window.lua", GOOD), "strict: the same names in another file fail")
check(not clean("Game.lua", GOOD .. "\nlocal function other()\n  return \"C_QuestLog.AddQuestWatch\"\nend"), "strict: a name in a second function fails")
check(not clean("Game.lua", GOOD .. "\n-- C_QuestLog.SetSelectedQuest named in a comment"), "strict: a name outside every function fails")
check(not clean("Game.lua", GOOD .. "\nfunction Game.refresh()\n  setWatch(1)\nend"), "strict: a holder reached from another function fails")
check(not clean("Game.lua", "function Game.setWatch(q)\n  return \"C_QuestLog.AddQuestWatch\"\nend"), "strict: a holder that is not local fails")
check(not clean("Game.lua", (GOOD:gsub("  return setWatch%(id%)", "  Game.w = setWatch\n  return setWatch(id)"))),
  "rule 3: a holder handed out as a value fails (M4)")
check(not clean("Game.lua", (GOOD:gsub("  return setWatch%(nil%)", "  setWatch(1, true)\n  return setWatch(nil)"))),
  "rule 3: questStatus calling a holder with a quest fails (M5)")
check(not clean("Game.lua", (GOOD:gsub("  return setWatch%(id%)", "  NS.after(1, function() end)\n  return setWatch(id)"))),
  "rule 5: an entry that schedules a timer fails")
check(not clean("Game.lua", (GOOD:gsub("  local x = ", "  if q == 0 then onEvent(\"X\", function() end) end\n  local x = "))),
  "rule 5: a holder that registers an event fails (M11)")
check(not clean("Chat.lua", "NS.command(\"drop\", function(a) NS.Game.abandon(tonumber(a)) end)"), "rule 4: an entry called from a slash command fails (M6)")
check(not clean("Chat.lua", "NS.on(\"QUEST_ACCEPTED\", function(_, id) NS.Game.track(id, true) end)"), "rule 4: an entry in an event handler fails (M6)")
check(not clean("Chat.lua", "local G = NS.Game\nlocal function f() G.share(1) end"), "rule 4: an entry through a local alias fails")
check(not clean("Chat.lua", "local f = NS.Game.track"), "rule 4: an entry handed out as a value fails")
check(not clean("Chat.lua", "local f = NS.Game[\"tr\" .. \"ack\"]"), "rule 4: NS.Game indexed with [ ] fails")
check(clean("Panel.lua", "function Panel.canTrack(r)\n  local G = NS.Game\n  return isFn(G.track)\nend\n"
  .. "function Panel.rowClick(st, r)\n  pcall(NS.Game.track, r.id, true)\nend"), "rule 4: a presence test and the allow-listed call: clean")
check(not clean("Panel.lua", "function Panel.rowClick(st, r)\n  pcall(NS.Game.abandon, r.id)\nend"), "rule 4: an entry the function is not allowed fails")
check(clean("QuestSheet.lua", "function A:click(k)\n  if isFn(NS.Game.share) then pcall(NS.Game.share, 1) end\nend"), "rule 4: A:click may call share")
check(not clean("QuestSheet.lua", "function A:click(k)\n  NS.after(1, function() pcall(NS.Game.share, 1) end)\nend"), "rule 5: a timer in A:click fails")
check(not clean("Chat.lua", "NS.on(\"X\", function() bar:click(\"abandon\") end)"), "rule 6: a click function from an event handler fails")
check(clean("QuestSheet.lua", "function Sheet.actions(p)\n  local b = K.button(p, \"x\", function(_, button)\n    bar:click(key)\n  end)\nend"),
  "rule 6: the button's own click closure: clean")
check(not clean("Chat.lua", "NS.command(\"zap\", function() local d = StaticPopupDialogs and StaticPopupDialogs.ABANDON_QUEST end)"),
  "rule 7: the dialog table outside Game.lua fails (M3)")
check(not clean("Game.lua", "local function f()\n  local d = rawget(_G, \"StaticPopupDialogs\")\n  local x = d.ABANDON_QUEST.text\nend"),
  "rule 7: reaching into a dialog fails")
check(not clean("Chat.lua", "local f = q[\"Add\" .. \"QuestWatch\"]"), "rule 8: a name built with .. fails (M9)")
check(not clean("Chat.lua", "local f = _G[\"Accept\" .. \"Quest\"]"), "rule 8: _G with a built key fails (M2)")
check(not clean("Chat.lua", "local function f(n) return _G[n] end"), "rule 8: _G with a computed key fails")
check(clean("Chat.lua", "local t = \"Quest \" .. id"), "rule 8: a sentence with a space is not a name")
-- S27 review SF1: the game's map pin and super-track, by name, built or looked up
check(not clean("Pins.lua", "local function f() C_SuperTrack.SetSuperTrackedMapPin(1) end"), "rule 1: any C_SuperTrack call fails (S27)")
check(not clean("Pins.lua", "local function f() C_SuperTrack.ClearAllSuperTracked() end"), "rule 1: clearing super-track fails (S27)")
check(not clean("Pins.lua", "local p = UiMapPoint.CreateFromCoordinates(1, 0.5, 0.5)"), "rule 1: UiMapPoint fails (S27)")
check(not clean("Chat.lua", "local k = \"Set\" .. \"UserWaypoint\""), "rule 8: a waypoint name built with .. fails (S27)")
check(not clean("Chat.lua", "local k = x .. \"SuperTrack\""), "rule 8: a super-track name built with .. fails (S27)")
check(not clean("Pins.lua", "local function f(n) return C_Map[n] end"), "rule 8: C_Map with a computed key fails (S27)")
check(not clean("Pins.lua", "local function f(n) return rawget(C_Map, n) end"), "rule 8: rawget(C_Map, computed) fails (S27)")
check(not clean("Pins.lua", "local f = C_Map[\"SetMapPin\"]"), "rule 8: C_Map by a literal key that is not a getter's fails (S27)")
check(clean("CandleMap.lua", "local function f() return rawget(C_Map, \"GetMapInfo\"), C_Map[\"IsMapValidForNavBarDropDown\"] end"),
  "rule 8: C_Map by a getter's literal key: clean")
check(clean("CandleMap.lua", "local function api(ns, name)\n  local t = rawget(_G, ns)\n  return t[name]\nend"),
  "rule 8: CandleMap's api, on the read-only list: clean")
check(not clean("Alerts.lua", "x = function() StaticPopup1Button1:Click() end"), "rule 1: :Click() fails (M7)")
check(not clean("Alerts.lua", "ConfirmAcceptQuest()"), "rule 1: ConfirmAcceptQuest fails (M7)")
check(not clean("Bindings.xml", "<Binding>C_QuestLog.AbandonQuest()</Binding>"), "rule 1: an .xml file is read (M8)")
check(clean("Window.lua", "local function mk(K, crumb)\n  o.gameB = K.chip(crumb, \"Game's map\", function(me)\n    NS.WorldMap.openGame()\n  end)\nend"),
  "rule 9: the opener inside a chip's click in Window.lua: clean")
check(#OPENER_CLICKS == 1, "rule 9: and that click is counted (" .. #OPENER_CLICKS .. ")")
check(clean("Window.lua", "function Win.hasGameMap() return type(NS.WorldMap.openGame) == \"function\" end"), "rule 9: a presence test of the opener: clean")
check(clean("WorldMap.lua", "function WM.openGame()\n  local toggle = rawget(_G, \"ToggleWorldMap\")\n  local show = rawget(_G, \"ShowUIPanel\")\nend"),
  "rule 9: the opener's definition and the game's own ways inside WorldMap.lua: clean")
check(not clean("Compendium.lua", "local function mk(Sk, bar)\n  b.mapB = Sk.chip(bar, \"Map\", function() Comp.map(NS.WorldMap.openGame) end)\nend"),
  "rule 9: the opener in a click of another file fails (the Compendium's Map button, as it was before S23)")
check(not clean("WikiMap.lua", "local function mk(b)\n  b:SetScript(\"OnClick\", function()\n    WikiMap.show(t.spec, NS.WorldMap.openGame)\n  end)\nend"),
  "rule 9: the opener in the small map's click fails (Show on map, as it was before S23)")
check(not clean("Chat.lua", "NS.command(\"go\", function() NS.WorldMap.openGame() end)"), "rule 9: the opener from a slash command fails")
check(not clean("Window.lua", "NS.on(\"ZONE_CHANGED\", function() NS.WorldMap.openGame() end)"), "rule 9: the opener from an event handler fails, in Window.lua too")
check(clean("Chat.lua", "NS.command(\"show\", function() NS.WikiMap.show({ map = 1 }) end)"),
  "rule 9: Show on map is not a map opener any more (it opens Candle's own window)")
check(not clean("WikiMap.lua", "function WikiMap.show(spec)\n  local set = field(wm, \"SetMapID\")\nend"),
  "rule 9: SetMapID fails everywhere, inside WikiMap.show too")
check(not clean("WikiMap.lua", "function WikiMap.turn()\n  WorldMapFrame:SetMapID(1)\nend"), "rule 9: SetMapID as a call fails")
check(not clean("WikiMap.lua", "-- the game's map was once turned with SetMapID"), "rule 9: SetMapID in a comment fails")
check(clean("WikiMap.lua", "local x = m.GetMapID and m:GetMapID()"), "rule 9: reading a map's id is not turning it")
check(not clean("Compendium.lua", "function C.x()\n  WorldMapFrame:NavigateToParentMap()\nend"), "rule 9: a Navigate call fails")
check(not clean("Bindings.xml", "<Binding>WorldMapFrame:NavigateToCursor()</Binding>"), "rule 9: a Navigate call in an .xml file fails")
check(not clean("Compendium.lua", "local function f() local t = rawget(_G, \"ToggleWorldMap\") end"), "rule 9: the game's map toggle outside WorldMap.lua fails")
check(not clean("WikiMap.lua", "local function f(wm) ShowUIPanel(wm) end"), "rule 9: the game's panel opener outside WorldMap.lua fails")
check(not clean("Hub.lua", "local function f(id) C_Map.OpenWorldMap(id) end"), "rule 9: the game's map opener by id outside WorldMap.lua fails")
check(clean("Hub.lua", "-- never ToggleWorldMap: the hub opens our own window"), "rule 9: the game's toggle named in a comment is not a call")
check(not clean("Compendium.lua", "local function f() ToggleFrame(WorldMapFrame) end"), "rule 9: ToggleFrame on the game's map outside WorldMap.lua fails")
check(not clean("WikiMap.lua", "local function f(wm) local tf = rawget(_G, \"ToggleFrame\") tf(wm) end"), "rule 9: ToggleFrame fetched by name outside WorldMap.lua fails")
check(clean("WorldMap.lua", "function WM.openWays()\n  local function looked(out)\n    out.ToggleFrame = isFn(rawget(_G, \"ToggleFrame\"))\n  end\nend"), "rule 9: ToggleFrame looked at in WM.openWays: clean")
check(clean("WorldMap.lua", "WM.OPEN_WAYS = { \"ToggleWorldMap\", \"ShowUIPanel\" }"), "rule 9: a plain table of the ways' names inside WorldMap.lua: clean")
check(not clean("WorldMap.lua", "function WM.pressCompendium()\n  pcall(rawget(_G, \"ToggleWorldMap\"))\nend"),
  "rule 9: the Compendium button's click reaching ToggleWorldMap inside WorldMap.lua fails (review of S10, Should 2)")
check(not clean("WorldMap.lua", "local function looked(out)\n  out.ToggleFrame = isFn(rawget(_G, \"ToggleFrame\"))\nend"),
  "rule 9: a game's way named in another WorldMap.lua function fails")
check(not clean("WorldMap.lua", "function WM.openGame()\nend\nlocal function f() HideUIPanel(WorldMapFrame) end"),
  "rule 9: after WM.openGame's end, HideUIPanel in WorldMap.lua fails")
check(not clean("WorldMap.lua", "WM.OPEN_WAYS = { \"ToggleWorldMap\" } ToggleWorldMap()"), "rule 9: a call beside the names' table fails")
check(not clean("Compendium.lua", "local function f() HideUIPanel(WorldMapFrame) end"), "rule 9: HideUIPanel outside WorldMap.lua fails")
check(not clean("Compendium.lua", "local function f() WorldMapFrame:Show() end"), "rule 9: WorldMapFrame:Show() outside WorldMap.lua fails")
check(not clean("Hub.lua", "local function f(on) WorldMapFrame:SetShown(on) end"), "rule 9: WorldMapFrame:SetShown(...) outside WorldMap.lua fails")
check(not clean("WikiMap.lua", "local function f() pcall(WorldMapFrame.Show, WorldMapFrame) end"), "rule 9: WorldMapFrame.Show handed to pcall fails")
check(not clean("Pins.lua", "local function f()\n  local wm = rawget(_G, \"WorldMapFrame\")\n  if wm then wm:Show() end\nend"),
  "rule 9: Show on a local the file assigns the game's map frame to fails")
check(not clean("Pins.lua", "local function f()\n  local wm = rawget(_G, \"WorldMapFrame\")\n  call(wm, \"SetShown\", true)\nend"),
  "rule 9: the same through a call-by-name helper fails")
check(not clean("Pins.lua", "local function f()\n  o.wm = _G.WorldMapFrame\n  o.wm.Show(o.wm)\nend"), "rule 9: the same through a field fails")
check(clean("Pins.lua", "local function f()\n  local wm = rawget(_G, \"WorldMapFrame\")\n  return wm and wm:IsShown() and wm:GetMapID()\nend"),
  "rule 9: reading whether the game's map is shown is not showing it")
check(clean("Window.lua", "local function f(o)\n  o.frame:Show()\n  o.map.frame:SetShown(true)\n  call(o.frame, \"Show\")\nend"),
  "rule 9: showing a frame of ours: clean")
check(clean("WorldMap.lua", "local function f()\n  local wm = rawget(_G, \"WorldMapFrame\")\n  out.show = isFn(wm.Show)\nend"), "rule 9: inside WorldMap.lua the frame's Show may be named")
check(not clean("Pins.lua", "local function f(p) pcall(C_Map.SetUserWaypoint, p) end"), "rule 1: the game's waypoint set anywhere fails (S27)")
-- rule 10: the chat link
local LINK = "local function insertLink(l)\n  return \"ChatEdit_InsertLink\"\nend\nfunction Game.chatLink(id)\n  return insertLink(id)\nend"
check(clean("Game.lua", LINK), "rule 10: the link call in one holder reached from Game.chatLink: clean")
check(not clean("HubTabItems.lua", "local function f(l) pcall(rawget(_G, \"ChatEdit_InsertLink\"), l) end"),
  "rule 10: the game's link call outside Game.lua fails")
check(not clean("Game.lua", LINK .. "\nfunction Game.refresh()\n  insertLink(1)\nend"), "rule 10: the holder reached from elsewhere in Game.lua fails")
check(clean("HubTabItems.lua", "function HubTabItems.pressRow(o, w)\n  local G = NS.Game\n  if isFn(G.chatLink) then pcall(G.chatLink, 1) end\nend\n"
  .. "local function newRow(b)\n  b:SetScript(\"OnClick\", function() guarded(\"x\", HubTabItems.pressRow, o, w) end)\nend"),
  "rule 10: Items' press calls the link and is named on its OnClick line: clean")
check(not clean("HubTabItems.lua", "function HubTabItems.paint(o)\n  NS.Game.chatLink(1)\nend"), "rule 10: the link from Items' paint fails")
check(not clean("HubTabItems.lua", "function HubTabItems.pressRow(o, w)\nend\nNS.on(\"BAG_UPDATE\", function() HubTabItems.pressRow(o, w) end)"),
  "rule 10: Items' press reached from an event fails")
check(not clean("HubTabItems.lua", "function HubTabItems.pressRow(o, w)\nend\nlocal function tick()\n  NS.after(1, function() HubTabItems.pressRow(o, w) end)\nend"),
  "rule 10: Items' press reached from a timer fails")
check(not clean("HubTabProfs.lua", "function P.chatLink(id)\n  NS.Game.chatLink(id)\nend\nfunction P.paint(o)\n  P.chatLink(1)\nend"),
  "rule 10: Professions' P.chatLink called outside P.pressRow fails")
check(clean("HubTabProfs.lua", "function P.chatLink(id)\n  return NS.Game.chatLink(id)\nend\nfunction P.pressRow(f)\n  P.chatLink(1)\nend"),
  "rule 10: Professions' P.chatLink called from P.pressRow: clean")
check(not clean("Chat.lua", "NS.command(\"link\", function(a) NS.Game.chatLink(tonumber(a)) end)"), "rule 10: the link from a slash word fails")
-- M1-086: the current client's insert (ChatFrameUtil.InsertLink) is held as the old one is; opening the chat box is not
local LINK2 = "local function insertLink(l)\n  return fnAt(\"ChatFrameUtil.InsertLink\") or fnAt(\"ChatEdit_InsertLink\")\nend\n"
  .. "function Game.chatLink(id)\n  return insertLink(id)\nend"
check(clean("Game.lua", LINK2), "rule 10: both inserts in the one holder: clean")
check(not clean("Game.lua", LINK2 .. "\nfunction Game.refresh()\n  pcall(ChatFrameUtil.InsertLink, 'x')\nend"),
  "rule 10: ChatFrameUtil.InsertLink outside its holder fails")
check(not clean("HubTabItems.lua", "local function f(l) ChatFrameUtil.InsertLink(l) end"), "rule 10: ChatFrameUtil.InsertLink outside Game.lua fails")
check(not clean("Game.lua", "local function insertLink(l)\n  ChatFrameUtil.OpenChat(l)\nend"), "rule 10: opening the chat box fails, even in the holder")
check(not clean("HubTabItems.lua", "local function f(id) ChatFrameUtil.LinkItem(id) end"), "rule 10: the game's item linker (it opens chat) fails")
check(clean("Game.lua", "function Game.chatLinkDebug()\n  return tostring(fnAt(\"ChatFrameUtil.GetActiveWindow\"))\nend"),
  "rule 10: reading which box is active is not an action: clean")
check(#functions("local function a() return 1 end\nfunction B.c()\n  x()\nend") == 2, "functions: one-line and block functions")

-- ---- the addon's files: every .lua and .xml of the folder, and every file the .toc lists ---------------------------
local files, seen = {}, {}
local function add(name)
  name = name:gsub("\\", "/")
  if not seen[name:lower()] then seen[name:lower()] = true files[#files + 1] = name end
end
local list
if package.config:sub(1, 1) == "\\" then
  list = io.popen('dir /b "' .. dir:gsub("/", "\\") .. '\\*.lua" "' .. dir:gsub("/", "\\") .. '\\*.xml" 2>nul')
else
  list = io.popen('ls "' .. dir .. '"/*.lua "' .. dir .. '"/*.xml 2>/dev/null')
end
for name in list:lines() do
  name = name:match("([^/\\]+)$")
  if name and (name:match("%.lua$") or name:match("%.xml$")) then add(name) end
end
list:close()
local toc = io.open(dir .. "/KoboldsCandle.toc", "rb")
check(toc ~= nil, "can read the .toc")
if toc then
  for line in toc:lines() do
    line = line:gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if line ~= "" and not line:match("^#") then add(line) end
  end
  toc:close()
end
table.sort(files)
check(#files > 0, "found addon files in " .. dir)
local holdersSeen = nil
OPENER_CLICKS = {}                 -- the matcher checks above added theirs: counted again for the addon's own files
for _, name in ipairs(files) do
  local f = io.open(dir .. "/" .. name, "rb")
  check(f ~= nil, "can read " .. name)
  if f then
    local text = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local probs, holders = allProblems(name, text)
    for _, p in ipairs(probs) do check(false, p) end
    check(#probs == 0, name .. ": every rule")
    if name == STRICT_FILE then holdersSeen = holders end
  end
end
-- Game.lua holds the action calls in their holders (the names this test was written for)
if holdersSeen then
  local n = 0
  for _ in pairs(holdersSeen) do n = n + 1 end
  check(n == 5 and holdersSeen.setWatch and holdersSeen.pushQuest and holdersSeen.showAbandon and holdersSeen.withSelected
    and holdersSeen.insertLink,
    "Game.lua: the action calls sit in five holders: setWatch, pushQuest, showAbandon, withSelected, insertLink (" .. n .. ")")
end
check(holdersSeen ~= nil, "Game.lua was read")
-- rule 9 c: the game's map is opened by us from one click at most (the "Game's map" chip, Window.lua)
check(#OPENER_CLICKS <= 1, "rule 9: at most one click in the addon names the opener of the game's map ("
  .. #OPENER_CLICKS .. ": " .. table.concat(OPENER_CLICKS, ", ") .. ")")

io.write(string.format("noauto_test: %d files, %d checks, %d failed\n", #files, checks, fails))
os.exit(fails == 0 and 0 or 1)
