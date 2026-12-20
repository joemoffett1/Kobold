-- Kobold's Candle: chat commands (M1). Game layer, tiny: prints the Model's rows. Needs NS.command and NS.print
-- from Core.lua and NS.env from Game.lua; each is checked before use.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Chat = {}
NS.Chat = Chat

Chat.MAX_LINES = 40

local HEX = {
  dim = "ff808080", gold = "ffffd100", white = "ffffffff", red = "ffff2020", amber = "ffffa040",
  grey = "ff9d9d9d", green = "ff40c040", yellow = "ffffff00", orange = "ffff8040",
}
Chat.HEX = HEX

local function out(text)
  if type(NS.print) == "function" then return NS.print(text) end
  if type(print) == "function" then print(text) end
end
Chat.out = out

local function paint(colour, text)
  local h = HEX[colour]
  if not h then return text end
  return "|c" .. h .. text .. "|r"
end

local function envNow()
  if type(NS.env) ~= "function" then return nil end
  local ok, e = pcall(NS.env)
  if ok and type(e) == "table" then return e end
  return nil
end

local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local function ready()
  if not (NS.DB and NS.Model and NS.Rules) then out("Kobold's Candle: the quest data is not loaded."); return nil end
  local env = envNow()
  if not env then out("Kobold's Candle: your character has not been read yet; try again in a moment."); return nil end
  return env
end

local function reward(kind, text)
  return NS.Skin and NS.Skin.rewardText and NS.Skin.rewardText(kind, text) or text
end

local function rowLine(r)
  local lv = (r.level and r.level >= 0) and tostring(r.level) or "?"
  local parts = { paint(r.colour, "[" .. lv .. "] " .. r.name) .. (r.marks ~= "" and (" " .. r.marks) or "") }
  parts[#parts + 1] = r.stateText
  if r.xp then parts[#parts + 1] = reward("xp", NS.Xp.num(r.xp) .. " XP") end
  if r.starts then parts[#parts + 1] = r.starts .. (r.hub and (" (" .. r.hub .. ")") or "") end
  if r.labelText and r.labelText ~= "" then parts[#parts + 1] = r.labelText end
  return table.concat(parts, " - ")
end
Chat.rowLine = rowLine

local function detailLine(r)
  local t = r.text
  if r.head then return paint("gold", t) end
  if r.ok == true then t = "+ " .. t elseif r.ok == false then t = paint("red", "x " .. t) elseif r.kind == "req" then t = "? " .. t end
  if r.kind == "xp" or r.kind == "xpline" or (r.kind == "reward" and t:find("^XP:")) then t = reward("xp", t) end
  if r.kind == "title" then t = paint(r.colour, t) end
  return t
end
Chat.detailLine = detailLine

local function pickQuest(arg, env)
  arg = trim(arg)
  if arg == "" then out("Give a quest id or name."); return nil end
  local ids = NS.Model.findQuests(arg, env)
  if #ids == 0 then out("No quest matches \"" .. arg .. "\"."); return nil end
  if #ids > 1 then
    out(#ids .. " quests match \"" .. arg .. "\"; showing the first. Others:")
    for i = 2, math.min(#ids, 8) do
      local q = NS.DB.quest(ids[i], env.side)
      out("  " .. ids[i] .. " " .. (q and q.name or "?") .. (q and q.level and (" (level " .. q.level .. ")") or ""))
    end
  end
  return ids[1]
end

-- /candle quest track game: forget Candle's own tracked list and use the game's again (Chat names none of the game's
-- calls itself). /candle quest status was removed on 2026-12-13 (M1-055).

function Chat.trackGame()
  local G = NS.Game
  if type(G) ~= "table" or type(G.trackReset) ~= "function" then out("Kobold's Candle: the game layer is not loaded.") return end
  local ok, done, why = pcall(G.trackReset)
  if not ok then out("Kobold's Candle: that did not work (" .. tostring(done) .. ").") return end
  if done then out("Tracking follows the game's tracked quests again (Candle's own list is cleared).")
  else out(type(why) == "string" and why or "Your character has not been read yet; try again in a moment.") end
end

function Chat.quest(arg)
  local low = trim(arg):lower()
  if low == "track game" then return Chat.trackGame() end
  local env = ready(); if not env then return end
  local id = pickQuest(arg, env); if not id then return end
  local rows = NS.Model.questDetail(id, env)
  if not rows then out("Quest " .. id .. " is not in the data."); return end
  for _, r in ipairs(rows) do
    if r.kind ~= "data" and not (r.head and r.text == "Data") then out(detailLine(r)) end
  end
end

local function zoneOf(arg, env)
  arg = trim(arg)
  if arg == "" then
    local key = NS.Model.hereZone(env)
    if not key then out("Where you stand is not known; give a zone name."); return nil end
    return key
  end
  local key, cands = NS.Model.findZone(arg, env)
  if key then return key end
  if cands and #cands > 1 then
    local names = {}
    for i = 1, math.min(#cands, 8) do names[#names + 1] = NS.Model.zoneName(cands[i], env) end
    out("Several zones match \"" .. arg .. "\": " .. table.concat(names, ", "))
  else
    out("No zone matches \"" .. arg .. "\".")
  end
  return nil
end

local function countLine(name, c)
  local t = name .. ": " .. c.text
  local extra = {}
  if c.open > 0 then extra[#extra + 1] = c.open .. " can take" end
  if c.active > 0 then extra[#extra + 1] = c.active .. " in your log" end
  if c.locked > 0 then extra[#extra + 1] = c.locked .. " locked" end
  if c.lostText then extra[#extra + 1] = c.lostText end
  if c.unknown > 0 then extra[#extra + 1] = c.unknown .. " not known" end
  if c.repeatable > 0 then extra[#extra + 1] = c.repeatable .. " repeatable" end
  if c.seasonal > 0 then extra[#extra + 1] = c.seasonal .. " seasonal" end
  if #extra > 0 then t = t .. " (" .. table.concat(extra, ", ") .. ")" end
  return t
end
Chat.countLine = countLine

function Chat.zone(arg)
  local env = ready(); if not env then return end
  local key = zoneOf(arg, env); if not key then return end
  local c = NS.Model.zoneCount(key, env)
  out(paint("gold", countLine(NS.Model.zoneName(key, env), c)))
  local rows, info = NS.Model.questRows(key, env, { show = "all" })
  local sec, n = nil, 0
  for _, r in ipairs(rows) do
    if r.section ~= sec then
      sec = r.section
      if sec == "startsHere" then out(paint("gold", "Starts here, belongs elsewhere:"))
      elseif sec == "repeatable" then out(paint("gold", "Repeatable:")) end
    end
    n = n + 1
    if n > Chat.MAX_LINES then out("... and " .. (#rows - Chat.MAX_LINES) .. " more."); break end
    out(rowLine(r) .. (r.belongs and (" [" .. r.belongs .. "]") or ""))
  end
  if not info.greyKnown then out("The game did not report its grey range: nothing is shown grey.") end
end

function Chat.count(arg)
  local env = ready(); if not env then return end
  arg = trim(arg)
  if arg:lower() == "all" then
    local done, total, lost = 0, 0, 0
    local rows = NS.Model.zoneList(env)
    for _, z in ipairs(rows) do
      done, total, lost = done + z.done, total + z.total, lost + z.count.lost
    end
    out(paint("gold", "All zones: " .. done .. " / " .. total .. (lost > 0 and (" (" .. lost .. " locked out)") or "")))
    local n = 0
    for _, z in ipairs(rows) do
      if z.total > 0 then
        n = n + 1
        if n > Chat.MAX_LINES then out("..."); break end
        out(countLine(z.name, z.count) .. (z.lo and ("  levels " .. z.lo .. "-" .. z.hi) or ""))
      end
    end
    return
  end
  local key = zoneOf(arg, env); if not key then return end
  out(countLine(NS.Model.zoneName(key, env), NS.Model.zoneCount(key, env)))
end

function Chat.chain(arg)
  local env = ready(); if not env then return end
  local id = pickQuest(arg, env); if not id then return end
  local R = NS.Rules
  local c = NS.Chains.pos(id, env)        -- the quest page's numbers (its line, M1-056)
  local q = NS.DB.quest(id, env.side)
  if c then out(paint("gold", c.name .. ": this is step " .. c.index .. " of " .. c.count))
  else out(paint("gold", (q and q.name or tostring(id)) .. ": not part of a chain")) end
  local g = NS.Chains.goal(id, env)
  local function stateText(s) return R.STATE_TEXT[s] or tostring(s) end
  -- on a line: its steps as the quest page shows them (Box.chainBlocks over Chains.shown: the lead-ins apart, the
  -- other faction's steps greyed and numbered, the "one of" sets; second review of M1-056: this listed what the quest
  -- needs, Chains.goal, numbered 1..k, beside the line's "step N of M"). Else what the quest needs, then itself.
  local blocks = c and NS.Box and type(NS.Box.chainBlocks) == "function" and NS.Box.chainBlocks(id, env, true, {}) or {}
  if c and blocks[1] and blocks[1].kind == "chain" then
    local done = 0
    for _, b in ipairs(blocks) do if (b.kind == "step" or (b.kind == "group" and not b.role)) and b.state == "done" then done = done + 1 end end
    out("Steps (" .. done .. " / " .. blocks[1].n .. " done):")
    local role
    for j = 2, #blocks do
      local b = blocks[j]
      if b.kind == "step" then
        role = nil
        out("  " .. b.num .. ". " .. b.text .. " - " .. stateText(b.state) .. (b.other and " (other faction)" or "")
          .. (b.here and " <- this quest" or ""))
      elseif b.kind == "group" and not b.role then
        role = "alts"
        out("  " .. b.num .. ". " .. b.text .. " - " .. stateText(b.state) .. (b.here and " <- this quest is one" or ""))
      elseif b.kind == "group" then
        role = b.role
        out("  " .. b.text)
      elseif b.kind == "qitem" then
        out("     - " .. b.text .. " - " .. stateText(b.state) .. ((b.here and role == "lead") and " <- this quest" or ""))
      elseif b.kind == "note" then
        out("  " .. b.text)
      end
    end
  else
    out("Steps (" .. g.done .. " / " .. g.total .. " done):")
    for i, s in ipairs(g.steps) do
      if s.any then
        local names = {}
        for _, a in ipairs(s.any) do names[#names + 1] = a.name end
        out("  " .. i .. ". One of: " .. table.concat(names, " or ") .. " - " .. stateText(s.state))
      else
        out("  " .. i .. ". " .. s.name .. " - " .. stateText(s.state))
      end
    end
  end
  for _, w in ipairs(g.warnings) do out(paint("amber", "  ! " .. w.text)) end
  local after = NS.Chains.after(id, env.side)
  if #after > 0 then
    local names = {}
    for _, a in ipairs(after) do names[#names + 1] = R.tagged(a, env) end
    out("Opens: " .. table.concat(names, ", "))
  end
end

function Chat.find(arg)
  local env = ready(); if not env then return end
  arg = trim(arg)
  if arg == "" then out("Give some text to find."); return end
  local res = (type(NS.DB.find) == "function" and NS.DB.find(arg)) or {}
  local qs = res.quests or {}
  out(paint("gold", #qs .. " quests, " .. #(res.npcs or {}) .. " people, " .. #(res.items or {}) .. " items match \"" .. arg .. "\""))
  local n = 0
  for _, id in ipairs(qs) do
    local q = NS.DB.quest(id, env.side)
    if q then
      n = n + 1
      if n > Chat.MAX_LINES then out("..."); break end
      local r = NS.Model.questRow(q, env, q.home, "main")
      out(id .. " " .. rowLine(r) .. " [" .. NS.Model.zoneName(q.home, env) .. "]")
    end
  end
  for i, id in ipairs(res.npcs or {}) do
    if i > 10 then break end
    local npc = NS.DB.npc and NS.DB.npc(id)
    if npc then out("Person: " .. npc.name .. (npc.title and (" <" .. npc.title .. ">") or "")) end
  end
  for i, id in ipairs(res.items or {}) do
    if i > 10 then break end
    local it = NS.DB.item and NS.DB.item(id)
    if it then out("Item: " .. it.name) end
  end
end

-- ---- M6: copy a chain, goals ---------------------------------------------------------------------------------------

-- The copy window: a small movable window with the text in a selectable box. The game cannot write the clipboard,
-- so the player presses Ctrl+C (the text is selected when the window opens). Escape or the close button hides it.
-- Chat.copyWindow(title, lines) -> true when shown, false when the client cannot make the window (then the lines
-- go to chat).
local copyFrame
local function makeCopyFrame()
  if type(CreateFrame) ~= "function" or UIParent == nil then return nil end
  local f
  do
    local ok, w = pcall(CreateFrame, "Frame", "KoboldsCandleCopy", UIParent)
    if not ok or type(w) ~= "table" then return nil end
    f = w
    f:SetSize(480, 340)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 10, -8)
    f.body = f
    -- its own background and Escape (the old kit's window frame gave both until 2026-11-18)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    pcall(bg.SetAllPoints, bg, f)
    pcall(bg.SetColorTexture, bg, 0.17, 0.145, 0.125, 0.97)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "KoboldsCandleCopy") end
  end
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  -- above Candle's window in every state: with the hub on the window goes to DIALOG while the game's map shows
  pcall(f.SetFrameStrata, f, "FULLSCREEN_DIALOG")
  pcall(f.SetMovable, f, true)
  pcall(f.EnableMouse, f, true)
  pcall(f.RegisterForDrag, f, "LeftButton")
  f:SetScript("OnDragStart", function(self) pcall(self.StartMoving, self) end)
  f:SetScript("OnDragStop", function(self) pcall(self.StopMovingOrSizing, self) end)
  local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -28)
  hint:SetText("The text is selected: press Ctrl+C to copy it, then Escape.")
  f.hint = hint
  local okS, sf = pcall(CreateFrame, "ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  if not okS or type(sf) ~= "table" then sf = CreateFrame("ScrollFrame", nil, f) end
  sf:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -48)
  sf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 14)
  local eb = CreateFrame("EditBox", nil, sf)
  pcall(eb.SetMultiLine, eb, true)
  pcall(eb.SetFontObject, eb, "ChatFontNormal")
  pcall(eb.SetAutoFocus, eb, false)
  eb:SetWidth(430)
  eb:SetHeight(280)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
  -- read-only: anything typed is put back
  eb:SetScript("OnTextChanged", function(self, user)
    if user and self:GetText() ~= f.copyText then self:SetText(f.copyText or ""); pcall(self.HighlightText, self) end
  end)
  eb:SetScript("OnEditFocusGained", function(self) pcall(self.HighlightText, self) end)
  pcall(sf.SetScrollChild, sf, eb)
  f.scroll, f.edit = sf, eb
  f.copyText = ""
  f:Hide()
  return f
end

function Chat.copyWindow(title, lines)
  local text = table.concat(lines or {}, "\n")
  if not copyFrame then copyFrame = makeCopyFrame() end
  if not copyFrame then
    for _, l in ipairs(lines or {}) do out(l) end
    return false
  end
  copyFrame.copyText = text
  if copyFrame.title then copyFrame.title:SetText("Kobold's Candle - " .. (title or "copy")) end
  copyFrame.edit:SetText(text)
  copyFrame:Show()
  pcall(copyFrame.edit.SetFocus, copyFrame.edit)
  pcall(copyFrame.edit.HighlightText, copyFrame.edit)
  return true
end
function Chat.copyFrame() return copyFrame end

-- What `/candle copy <arg>` and the Goals page copy: a named chain by name or key, else the chain of a quest (by id
-- or name), else the quest's own steps. -> lines, title or nil, why
function Chat.copyLines(arg, env)
  arg = trim(arg)
  if arg == "" then return nil, "Give a chain's name, or a quest's id or name." end
  local C = NS.Chains
  local key = C.find(arg, env.side)
  if key then
    local st = C.steps(key, env)
    if st then return C.text(key, env), st.name end
  end
  local ids = NS.Model.findQuests(arg, env)
  if #ids == 0 then return nil, "No chain or quest matches \"" .. arg .. "\"." end
  local id = ids[1]
  local c = C.of(id, env.side)
  if c then return C.text(c.key, env), c.name end
  return C.text(id, env), NS.Rules.tagged(id, env)
end

function Chat.copy(arg)
  local env = ready(); if not env then return end
  local lines, title = Chat.copyLines(arg, env)
  if not lines then out(title); return end
  if not Chat.copyWindow(title, lines) then return end
  out("Copy window open: " .. title .. " (" .. #lines .. " lines). Press Ctrl+C, then Escape.")
end

local function goalLine(s, i)
  local t = (i and (i .. ". ") or "") .. s.name .. " - " .. s.done .. " / " .. s.total .. " done"
  if s.finished then
    t = t .. " - finished"
  elseif not s.reachable then
    t = t .. " - " .. paint("red", "cannot be reached: " .. (s.why or "?"))
  elseif s.next then
    t = t .. " - next: " .. s.next.name .. (s.next.any and (" (or " .. (s.next.any - 1) .. " other)") or "")
      .. " (" .. (NS.Chains.stateWord(s.next.state)) .. ")"
  end
  return t
end
Chat.goalLine = goalLine

function Chat.goals()
  local env = ready(); if not env then return end
  local G = NS.Goals
  if not G then out("Goals are not loaded."); return end
  local list = G.summaries(env)
  if #list == 0 then
    out("No goals yet. /candle goal <quest id or name> pins one (at most " .. G.MAX .. ").")
    return
  end
  out(paint("gold", "Your goals (" .. #list .. " of at most " .. G.MAX .. "):"))
  for i, s in ipairs(list) do
    out(goalLine(s, i))
    for _, w in ipairs(s.warnings) do
      if w.kind == "exclusive" or w.kind == "breadcrumb" then out(paint("amber", "     ! " .. w.text)) end
    end
  end
end

-- /candle goal <id or name>   /candle goal remove <id or name>   /candle goal (no word) = /candle goals
function Chat.goal(arg)
  arg = trim(arg)
  if arg == "" or arg:lower() == "list" then return Chat.goals() end
  local env = ready(); if not env then return end
  local G = NS.Goals
  if not G then out("Goals are not loaded."); return end
  local word, rest = arg:match("^(%S+)%s*(.*)$")
  if word and (word:lower() == "remove" or word:lower() == "rm" or word:lower() == "del") then
    rest = trim(rest)
    if rest == "" then out("Give the goal's quest id or name."); return end
    local id = tonumber(rest)
    if not id then
      -- a goal by name first (the list is short), then any quest
      local low = rest:lower()
      for _, g in ipairs(G.list()) do
        local name = NS.Rules.tagged(g, env):lower()
        if name == low or (not id and name:find(low, 1, true)) then id = g end
      end
      if not id then id = pickQuest(rest, env) end
    end
    if not id then return end
    local ok, why = G.remove(id)
    if ok then out("Goal removed: " .. NS.Rules.tagged(id, env) .. ".")
    else out("Could not remove " .. NS.Rules.tagged(id, env) .. ": " .. tostring(why) .. ".") end
    return
  end
  local id = pickQuest(arg, env); if not id then return end
  local ok, why = G.add(id)
  if not ok then out("Could not set " .. NS.Rules.tagged(id, env) .. " as a goal: " .. tostring(why) .. "."); return end
  local s = G.summary(id, env)
  out(paint("gold", "Goal set: ") .. (s and goalLine(s) or NS.Rules.tagged(id, env)))
  for _, w in ipairs(s and s.warnings or {}) do out(paint("amber", "  ! " .. w.text)) end
end

-- /candle wiki: "wiki" alone opens or closes the Compendium's window (Compendium.lua, ticket M1-035; loaded later in
-- the .toc, so it is looked up at the call); any other word goes to NS.Wiki.command when a later file offers one.
-- (The throwaway client probe behind "wiki probe", M1-032, was removed on 2026-12-13: notes/wiki-probe.md.)
-- M1-050: "wiki" alone opens the Compendium on its home page (shown on another page: goes home; shown on the home
-- page: closes); "wiki <words>" searches them as the Compendium's own search box does (filter keys and all:
-- notes/searchview.md "M1-050"). /compendium and /kc are the same command (Core-free: registered below).
function Chat.wiki(arg)
  local text = tostring(arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local W, CP = NS.Wiki, NS.Compendium
  if text == "" and type(CP) == "table" and type(CP.toggle) == "function" then
    local cur = type(W) == "table" and type(W.current) == "function" and W.current() or nil
    local shown = type(CP.shown) == "function" and CP.shown()
    if shown and cur and cur.kind == "home" then return CP.toggle(false) end
    -- the one window (hub on): bring back the page the player left, not Home (S07's facade answers toggle)
    if type(NS.Hub) == "table" and type(NS.Hub.on) == "function" and NS.Hub.on() then return CP.toggle(true) end
    if type(CP.open) == "function" and CP.open("home") then return true end
    return CP.toggle(true)
  end
  if type(W) == "table" and type(W.command) == "function" then return W.command(arg) end
  if type(CP) == "table" and type(CP.search) == "function" then
    if CP.search(text) then return true end
  end
  out("Kobold's Candle: /candle wiki opens Kobold's Compendium; /candle wiki <words> searches it.")
end

-- /compendium and /kc, each only when no other addon has claimed it (M1-050 fix round: the first check read
-- hash_SlashCmdList, which the game fills only as commands are first typed, so at load it always said "free").
-- An addon claims a command by a global SLASH_<NAME><n> = "/cmd" (the game's own way); every addon that is not
-- load-on-demand has set its globals by PLAYER_LOGIN, so the check runs then and reads those globals themselves,
-- plus the game's hash and its own commands (a command the game knows). A command another addon claimed is left to
-- it, never overwritten. An addon loaded on demand after login is not seen: then the game runs whichever it finds
-- first (notes/wiki-home.md).
function Chat.slashTaken(cmd)
  cmd = tostring(cmd or ""):lower()
  local hash = rawget(_G, "hash_SlashCmdList")
  if type(hash) == "table" and hash[cmd:upper()] ~= nil then return true end
  -- the name first (an "S", then "SLASH_"), the value lowered only then: no string made for the other ~70,000
  -- globals (second review: 17 ms and 3.8 MB of garbage at login before, about 2 ms and none now)
  for k, v in pairs(_G) do
    if type(k) == "string" and k:byte(1) == 83 and k:find("^SLASH_") and type(v) == "string"
        and v:lower() == cmd and not k:find("^SLASH_KOBOLDSCOMPENDIUM%d+$") then
      return true, k
    end
  end
  return false
end
function Chat.registerAliases()
  local list = rawget(_G, "SlashCmdList")
  if type(list) ~= "table" then return false end
  if Chat.aliases then return true end
  local function run(msg)
    local ok, err = pcall(Chat.wiki, msg)
    if not ok then out("Kobold's Candle: that command failed (" .. tostring(err) .. ").") end
  end
  local comp, kc = not Chat.slashTaken("/compendium"), not Chat.slashTaken("/kc")
  Chat.kcFree, Chat.compendiumFree = kc, comp
  if not (comp or kc) then
    if type(Chat.refreshWikiHelp) == "function" then pcall(Chat.refreshWikiHelp) end
    return false
  end
  -- named globals (never a computed key, noauto_test): the first one the free command, the second the other
  SLASH_KOBOLDSCOMPENDIUM1 = comp and "/compendium" or "/kc"
  SLASH_KOBOLDSCOMPENDIUM2 = (comp and kc) and "/kc" or nil
  list.KOBOLDSCOMPENDIUM = run
  if type(Chat.refreshWikiHelp) == "function" then pcall(Chat.refreshWikiHelp) end
  return true
end
-- /candle's help line for "wiki" names only the aliases really registered (second review: a taken /kc was skipped
-- while the help still offered it): our SLASH_KOBOLDSCOMPENDIUM1/2 with our handler in SlashCmdList, else none
Chat.WIKI_HELP = "wiki: open Kobold's Compendium on its home page; wiki <words>: search it (keys such as"
  .. " kind:item zone:\"Western Plaguelands\" level:20-30)"
function Chat.wikiHelp()
  local names = {}
  local list = rawget(_G, "SlashCmdList")
  if type(list) == "table" and type(list.KOBOLDSCOMPENDIUM) == "function" then
    if type(SLASH_KOBOLDSCOMPENDIUM1) == "string" then names[#names + 1] = SLASH_KOBOLDSCOMPENDIUM1 end
    if type(SLASH_KOBOLDSCOMPENDIUM2) == "string" then names[#names + 1] = SLASH_KOBOLDSCOMPENDIUM2 end
  end
  if #names == 0 then return Chat.WIKI_HELP end
  return Chat.WIKI_HELP .. "; " .. table.concat(names, " and ") .. (#names == 1 and " does" or " do") .. " the same"
end

Chat.COMMANDS = {
  { "quest", Chat.quest, "quest <id or name>: what a quest needs and gives; quest track game: use the game's tracked"
    .. " quests again" },
  { "zone", Chat.zone, "zone [name]: the quests of a zone (default: where you stand)" },
  { "count", Chat.count, "count [zone | all]: done / total" },
  { "chain", Chat.chain, "chain <id or name>: the chain a quest is in" },
  { "find", Chat.find, "find <text>: quests, people and items by name, in chat (/candle look find <text> for the window)" },
  { "copy", Chat.copy, "copy <chain or quest>: the chain as text to copy" },
  { "goal", Chat.goal, "goal <id or name> | goal remove <id or name>: pin or unpin a goal" },
  { "goals", Chat.goals, "goals: your goals with their next step" },
  { "wiki", Chat.wiki, Chat.WIKI_HELP },   -- the aliases are added once registered (Chat.refreshWikiHelp)
}

local function safe(fn)
  return function(arg)
    local ok, err = pcall(fn, arg)
    if not ok then out("Kobold's Candle: that command failed (" .. tostring(err) .. ").") end
  end
end

function Chat.register()
  if type(NS.command) ~= "function" then return false end
  for _, c in ipairs(Chat.COMMANDS) do NS.command(c[1], safe(c[2]), c[3]) end
  return true
end
Chat.registered = Chat.register()
-- the "wiki" help line again, naming the aliases registered now (Chat.wikiHelp)
function Chat.refreshWikiHelp()
  local text = Chat.wikiHelp()
  for _, c in ipairs(Chat.COMMANDS) do
    if c[1] == "wiki" then
      c[3] = text
      if Chat.registered and type(NS.command) == "function" then NS.command("wiki", safe(c[2]), text) end
    end
  end
  return text
end
-- at PLAYER_LOGIN, once every other addon has set its SLASH_ globals (Chat.slashTaken)
Chat.aliases = false
if type(NS.on) == "function" then
  pcall(NS.on, "PLAYER_LOGIN", function()
    local ok, r = pcall(Chat.registerAliases)
    Chat.aliases = ok and r or false
  end)
end
