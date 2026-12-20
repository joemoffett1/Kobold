-- Kobold's Candle: the mining sweep (PLAN.md M3; the survey of 2026-11-16 answered U1 and U2 with yes).
-- /candle mine walks every quest id of the shipped data, asks the game to load each one and records what the
-- game then says about it into KoboldsCandleDB.collect.mined, for tools/import_collected.py.
--
-- It only reads. Nothing here takes, hands in, drops, watches or passes on a quest, and no Blizzard frame is
-- touched. Every game call is checked with type() and wrapped in pcall; a missing call only removes its field.
--
--   /candle mine              start a sweep (or say how far the running one is)
--   /candle mine stop         stop it; what was read stays, a later /candle mine goes on with the rest
--   /candle mine status       how far it is, or what the last sweep did
--   /candle mine again        read every quest again, also those that already have a reading
--   /candle mine rate <n>     quests released a second, 1 to 50 (settings.mineRate, default 10)
--   /candle mine more         the second sweep: the quest ids the client's own QuestV2 table lists and the shipped
--                             data does not (Kobold DB); saved APART from
--                             the shipped quests' readings, in collect.minedMore / collect.mineMore, so nothing
--                             lays them over the data. `mine more again` reads them all again. One sweep at a time;
--                             stop, status and rate are shared. /candle mine status reports both.
--
-- Pacing: a frame of ours (OnUpdate), or C_Timer when no frame can be made, releases at most `rate` ids in any
-- second and keeps at most 5 loads waiting. A quest is read when QUEST_DATA_LOAD_RESULT says its load succeeded;
-- a load that failed, or no word within 3 seconds, counts as "no answer": listed in the summary, never saved.
-- Without a load result (the event refused, the request call missing, or no result a second after the title
-- answered) a quest whose title answers is still read, but then zero, false and empty answers are left out:
-- nothing says the data had arrived. A load result that comes later reads it again in full.
-- Ids that gave no answer are asked last by the next sweep, so going on after a stop reads new quests first.
--
-- Saved (the field names of PLAN.md 3.6's collect.quests where they overlap; absent = not read, "" = read and
-- empty):
--   collect.mined[id] = { t, lv, tag, tagName, group, type, obj, objs = { { text, kind, n } }, xp, money,
--                         items = "id:n,id:n", choices = "id:n,id:n" (an item as "id" alone: the game named
--                         the item but its count was not read, see below), rep = true|false,
--                         plv = level of the character whose xp and money these are,
--                         scales = true when characters of different levels were told different levels,
--                         xpAt = "plv:xp,plv:xp" (reward XP other levels of this account read, same build),
--                         side = "A"|"H", build = <client build>, day }
--   collect.mine = { build, day, char = "Name-Realm", plv, total, read, miss = "id,id", secs, done,
--                    samples = { { id, kind = "choice"|"reward", n, ni, choice = <call>, reward = <call>,
--                                  choice2 = <call>, reward2 = <call> } } }
--   collect.minedMore[id] = the same record, for an id of Kobold DB (at most MORE_MAX records);
--   collect.mineMore = the same summary, for the last `mine more` (its miss = ids the game did not answer).
--   total / read / secs are the last sweep's; miss = every id asked on this build (by this sweep or an earlier
--   one) that gave no answer and still has no reading; done = false while it runs or when it stopped early.
--   where a <call> is { ok = true, n = <count>, [1..n] = returns } | { ok = false, err } | { missing = true }: the
--   raw answers of GetQuestLogChoiceInfo(1, id) and GetQuestLogRewardInfo(1, id) for the first 3 quests with a
--   choice (n = choices, ni = reward items) and the first 3 with a reward item and no choice, so the return
--   positions can be checked from a saved file; choice2 / reward2 = the same calls at the second look.
--
-- Reward and choice items: in the survey's saved file the reward call answered an item id with no name, no
-- texture and quality 0 (also for green items), and the same "count 1" for an item that was not there at all.
-- So a count is believed only when the item's name came with it. An item without its name gets one more look a
-- second later; if it still has none, its id is saved alone ("4598") and the overlays keep the shipped count.
-- A quest saved that way is read again by the first /candle mine of a later session.
--
-- The reward XP the game answers is for the asking character (notes/client-data.md): it is the quest's full XP
-- only when plv <= lv. DB.lua, tools/import_collected.py and tools/make_data.py apply that rule; this file
-- records the figure with plv and never judges it. A lower character's figure is kept over a higher one's.
--
-- Assumed, not confirmed in game (notes/mine.md): GetQuestLogChoiceInfo(i, id) returns the name 1st, the count
-- 3rd and the item id 6th, as GetQuestLogRewardInfo(i, id) does; an item's name arrives a moment after it was
-- first asked for.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Mine = NS.Mine or {}
NS.Mine = Mine

local type, pairs, ipairs, pcall, tostring, tonumber, select = type, pairs, ipairs, pcall, tostring, tonumber, select
local floor, concat = math.floor, table.concat

local VERSION = 1              -- the collect table's version this file writes into (as Collect.lua)
local RATE_DEFAULT, RATE_MIN, RATE_MAX = 10, 1, 50
local MAX_OUT = 5              -- loads waiting for an answer at once
local TIMEOUT = 3              -- seconds without an answer = "no answer"
local GRACE = 1                -- seconds a quest whose title answers still waits for its load result
local RETRY = 1                -- seconds before the one second look at reward items whose id or name did not come
local TEXT_MAX = 2000          -- a title or objective text, cut beyond this (as Collect.lua)
local ITEMS_MAX = 10           -- reward or choice items read per quest
local SAMPLES_MAX = 3
local XPAT_MAX = 6
local MORE_MAX = 4000          -- records kept in collect.minedMore (the generated list holds 1,712 ids)
local IDS_MAX = 20000          -- ids decoded from Kobold DB at most
local TICK = 0.1               -- the timer's step when no frame can be made
local STEP_MAX = 0.5           -- a longer frame counts as this much time
Mine.RATE_DEFAULT, Mine.RATE_MIN, Mine.RATE_MAX = RATE_DEFAULT, RATE_MIN, RATE_MAX
Mine.MAX_OUT, Mine.TIMEOUT, Mine.MORE_MAX = MAX_OUT, TIMEOUT, MORE_MAX

-- The two sweeps: where each saves its records and its summary, and how it names itself in chat.
local KINDS = {
  shipped = { recs = "mined", sum = "mine", word = "mine" },
  more = { recs = "minedMore", sum = "mineMore", word = "mine more", cap = MORE_MAX },
}
Mine.KINDS = KINDS

---------------------------------------------------------------------------------------------------------------
-- Calling the client (the same rule as Game.lua and Collect.lua: type() then pcall)
---------------------------------------------------------------------------------------------------------------

local function fnAt(path)
  local t = _G
  for part in path:gmatch("[^%.]+") do
    if type(t) ~= "table" then return nil end
    t = t[part]
  end
  return type(t) == "function" and t or nil
end

-- true, returns...  when the call exists and ran; false when it is missing or raised.
local function try(path, ...)
  local fn = fnAt(path)
  if not fn then return false end
  return pcall(fn, ...)
end

local function first(ok, v)
  if ok then return v end
  return nil
end

local function num(v)
  v = tonumber(v)
  if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
  return v
end

local function posInt(v)
  v = num(v)
  if v and v > 0 and v == floor(v) then return v end
  return nil
end

-- A short name for a "," list or a one-word field: no ";" "," "|" or line breaks, trimmed; nil when empty.
local function clean(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("[;,\r\n|]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if s == "" then return nil end
  return s
end

-- Free text for the table form: kept as the game gave it, cut at TEXT_MAX; nil when it holds nothing.
local function text(s)
  if type(s) ~= "string" or not s:find("%S") then return nil end
  if #s > TEXT_MAX then s = s:sub(1, TEXT_MAX) end
  return s
end

local function side()
  local f = first(try("UnitFactionGroup", "player"))
  return f == "Horde" and "H" or f == "Alliance" and "A" or nil
end

local function build()
  local ok, _, b = try("GetBuildInfo")
  return ok and posInt(b) or nil
end

local function playerLevel()
  return posInt(first(try("UnitLevel", "player")))
end

local function today()
  local t = posInt(first(try("time")))
  return t and floor(t / 86400) or nil
end

-- A value the saved file can hold, for the samples: scalars as they came, long strings cut, the rest named.
local function raw(v)
  local t = type(v)
  if t == "number" or t == "boolean" then return v end
  if t == "string" then return #v > 200 and (v:sub(1, 200) .. "...") or v end
  if t == "nil" then return nil end
  return "<" .. t .. ">"
end

local function pack(ok, ...)
  if not ok then return { ok = false, err = tostring((...)) } end
  local n = select("#", ...)
  local out = { ok = true, n = n }
  for i = 1, n do out[i] = raw((select(i, ...))) end
  return out
end

local function packCall(path, ...)
  local fn = fnAt(path)
  if not fn then return { missing = true } end
  return pack(pcall(fn, ...))
end

---------------------------------------------------------------------------------------------------------------
-- The saved tables, through Core's typed readers; a corrupt part is healed once a session
---------------------------------------------------------------------------------------------------------------

local NUMBER_FIELDS = { lv = true, tag = true, group = true, type = true, xp = true, money = true, build = true,
  day = true, plv = true }
local STRING_FIELDS = { t = true, tagName = true, obj = true, items = true, choices = true, side = true, xpAt = true }

local function healRecord(r)
  for k, v in pairs(r) do
    if NUMBER_FIELDS[k] then
      if type(v) ~= "number" or v ~= v then r[k] = nil end
    elseif STRING_FIELDS[k] then
      if type(v) ~= "string" then r[k] = nil end
    elseif k == "rep" or k == "scales" then
      if type(v) ~= "boolean" then r[k] = nil end
    elseif k == "objs" then
      if type(v) ~= "table" then r[k] = nil
      else
        local out = {}
        for _, o in ipairs(v) do
          if type(o) == "table" and type(o[1]) == "string" then
            out[#out + 1] = { o[1], type(o[2]) == "string" and o[2] or nil, num(o[3]) }
          end
        end
        r[k] = out
      end
    end
  end
end

local healed = {}     -- per records key: the table last healed

-- collect and its records table (collect.mined, or collect.minedMore for kind "more"), or nil when nothing may be
-- written (no saved table yet, or one a newer Candle wrote).
local function store(kind)
  local K = KINDS[kind or "shipped"] or KINDS.shipped
  if type(NS.saved) ~= "function" or type(NS.rdObj) ~= "function" then return nil end
  local ok, db = pcall(NS.saved)
  if not ok or type(db) ~= "table" then return nil end
  local c = NS.rdObj(db, "collect")
  local v = NS.rdNum(c, "v", nil, 1, nil, true)
  if v and v > VERSION then return nil end
  local mined = NS.rdObj(c, K.recs)
  if healed[K.recs] ~= mined then
    for id, r in pairs(mined) do
      if not posInt(id) or type(r) ~= "table" then mined[id] = nil else healRecord(r) end
    end
    healed[K.recs] = mined
  end
  return c, mined
end
Mine.store = store

local function rate()
  if type(NS.settings) ~= "function" then return RATE_DEFAULT end
  local ok, s = pcall(NS.settings)
  if not ok then return RATE_DEFAULT end
  return NS.rdNum(s, "mineRate", RATE_DEFAULT, RATE_MIN, RATE_MAX, true)
end
Mine.rate = rate

---------------------------------------------------------------------------------------------------------------
-- Reading one quest
---------------------------------------------------------------------------------------------------------------

-- "id:n,id:n" from the count call and the info call (name 1st, count 3rd, item id 6th return); "" = the game
-- says none; nil = not read. An item whose name did not come is written as its id alone: its count is not
-- believed. Second value true when a later look may do better (an id or a name was missing).
local function itemList(countPath, infoPath, id, trusted)
  local n = num(first(try(countPath, id)))
  if not n or n < 0 or n ~= floor(n) then return nil, false end
  if n == 0 then return trusted and "" or nil, false end
  if n > ITEMS_MAX or not fnAt(infoPath) then return nil, false end
  local parts, later = {}, false
  for i = 1, n do
    local v = { try(infoPath, i, id) }           -- v[1] = ran; the call's own returns follow
    local iid = v[1] == true and posInt(v[7]) or nil
    if not iid then return nil, true end
    if type(v[2]) == "string" and v[2] ~= "" then
      parts[#parts + 1] = iid .. ":" .. (posInt(v[4]) or 1)
    else
      parts[#parts + 1] = tostring(iid)
      later = true
    end
  end
  return concat(parts, ","), later
end

-- Does a list hold an item without its count ("4598" beside "159:2")?
local function countless(list)
  if type(list) ~= "string" then return false end
  for part in list:gmatch("[^,]+") do
    if not part:find(":", 1, true) then return true end
  end
  return false
end
Mine.countless = countless

-- What the game says about one quest. trusted: its load result said success, so "none" answers are answers.
-- Returns the record (stamps included), whether the game said anything about the quest at all, and whether a
-- second look might name reward items the game only counted.
local function readQuest(id, trusted)
  local r = {}
  local t = text(first(try("C_QuestLog.GetTitleForQuestID", id)))
  if t then r.t = t end
  local lv = posInt(first(try("C_QuestLog.GetQuestDifficultyLevel", id)))
  if lv then r.lv = lv end
  local okTag, tag = try("C_QuestLog.GetQuestTagInfo", id)
  if okTag then
    if type(tag) == "table" then
      r.tag = num(tag.tagID)
      r.tagName = clean(tag.tagName)
    elseif tag == nil and trusted then
      r.tagName = ""
    end
  end
  local g = num(first(try("C_QuestLog.GetSuggestedGroupSize", id)))
  if g and (g > 0 or (trusted and g == 0)) then r.group = g end
  local qt = num(first(try("C_QuestLog.GetQuestType", id)))
  if qt and (qt ~= 0 or trusted) then r.type = qt end
  local rep = first(try("C_QuestLog.IsRepeatableQuest", id))
  if rep == true or (rep == false and trusted) then r.rep = rep end
  -- the objective text: the tooltip's wrapped line
  local tip = first(try("C_TooltipInfo.GetHyperlink", "quest:" .. id))
  if type(tip) == "table" and type(tip.lines) == "table" then
    local found, any = nil, false
    for _, line in ipairs(tip.lines) do
      any = true
      if type(line) == "table" and line.wrapText == true and type(line.leftText) == "string" then
        found = text(line.leftText)
        break
      end
    end
    if found then r.obj = found elseif any and trusted then r.obj = "" end
  end
  local objs = first(try("C_QuestLog.GetQuestObjectives", id))
  if type(objs) == "table" then
    local out = {}
    for _, o in ipairs(objs) do
      if type(o) == "table" and type(o.text) == "string" then
        out[#out + 1] = { #o.text > TEXT_MAX and o.text:sub(1, TEXT_MAX) or o.text, clean(o.type), num(o.numRequired) }
      end
    end
    if #out > 0 or trusted then r.objs = out end
  end
  local xp = num(first(try("GetQuestLogRewardXP", id)))
  if xp and (xp > 0 or (trusted and xp == 0)) then r.xp = xp end
  local money = num(first(try("GetQuestLogRewardMoney", id)))
  if money and (money > 0 or (trusted and money == 0)) then r.money = money end
  local items, again1 = itemList("GetNumQuestLogRewards", "GetQuestLogRewardInfo", id, trusted)
  local choices, again2 = itemList("GetNumQuestLogChoices", "GetQuestLogChoiceInfo", id, trusted)
  r.items, r.choices = items, choices
  local got = r.t ~= nil or r.lv ~= nil or r.obj ~= nil and r.obj ~= "" or r.objs ~= nil and #r.objs > 0
    or r.tag ~= nil or (r.xp or 0) > 0 or (r.money or 0) > 0 or (items ~= nil and items ~= "")
    or (choices ~= nil and choices ~= "")
  r.side = side()
  r.build = build()
  r.day = today()
  r.plv = playerLevel()
  return r, got and true or false, again1 or again2
end
Mine.read = readQuest

-- "36:650,25:1300" with one more pair; the same level is not listed twice, the oldest pairs go first.
local function addXpAt(list, plv, xp)
  if type(plv) ~= "number" or type(xp) ~= "number" or xp <= 0 then return list end
  local parts, seen = {}, false
  for part in (type(list) == "string" and list or ""):gmatch("[^,]+") do
    local p, x = part:match("^(%d+):(%d+)$")
    if p then
      if tonumber(p) == plv then seen = true end
      parts[#parts + 1] = p .. ":" .. x
    end
  end
  if not seen then parts[#parts + 1] = plv .. ":" .. xp end
  while #parts > XPAT_MAX do table.remove(parts, 1) end
  if #parts == 0 then return nil end
  return concat(parts, ",")
end

-- A new reading over the saved one. On the same client build the reward XP read by the lower character stays
-- (it is the fuller figure: full when plv <= lv), with its money and plv; the other figure goes into xpAt.
local function lay(old, r)
  if type(old) ~= "table" or old.build ~= r.build then return r end
  for _, k in ipairs({ "items", "choices" }) do      -- the same items, read with their counts before: those stay
    local was, now = old[k], r[k]
    if countless(now) and type(was) == "string" and not countless(was)
        and was:gsub(":%d+", "") == now:gsub(":%d+", "") then
      r[k] = was
    end
  end
  -- scales = true: characters of different levels were told different levels for this quest, so its level follows
  -- the asker (second sweep, 2026-11-17: Battle of Warsong Gulch 8389 is 19 to a level 36 character and 10 to a
  -- level 1). DB.lua then lays neither that level nor its XP over the shipped record. Once seen it stays.
  if old.scales == true or (type(old.lv) == "number" and type(r.lv) == "number" and old.lv ~= r.lv
      and type(old.plv) == "number" and type(r.plv) == "number" and old.plv ~= r.plv) then
    r.scales = true
  end
  local hist = type(old.xpAt) == "string" and old.xpAt or nil
  if type(old.plv) == "number" and type(r.plv) == "number" and old.plv ~= r.plv then
    if old.plv < r.plv and type(old.xp) == "number" then
      hist = addXpAt(hist, r.plv, r.xp)
      r.xp, r.money, r.plv = old.xp, old.money, old.plv
    else
      hist = addXpAt(hist, old.plv, old.xp)
    end
  end
  r.xpAt = hist
  return r
end
Mine.lay = lay

-- Does this id need a reading? Not when it has one of this client build, unless everything is read again, or its
-- XP was not the full amount (read by a character above the quest's level) and this character is lower than that.
function Mine.wanted(old, clientBuild, level, again)
  if again or type(old) ~= "table" then return true end
  if old.build ~= clientBuild then return true end
  if type(old.plv) == "number" and type(old.lv) == "number" and old.lv > 0 and old.plv > old.lv
      and type(level) == "number" and level < old.plv then
    return true
  end
  return false
end

---------------------------------------------------------------------------------------------------------------
-- The sweep
---------------------------------------------------------------------------------------------------------------

local run = nil           -- the running sweep (this session only)
local driver = nil        -- our frame, made at the first sweep; false when none can be made
local listening = nil     -- whether the client accepted QUEST_DATA_LOAD_RESULT (nil = not asked yet)
local hooked = false      -- the load and logout handlers are registered once
local soft = {}           -- ids read this session without a load result (-> the sweep kind): a later result
                          -- reads them again in full
local asked = { shipped = {}, more = {} }   -- ids read this session, per sweep (an item count that did not come
                                            -- is asked for again only in a later session)

function Mine.running() return run ~= nil end

local function commas(n)
  local s = tostring(floor(n))
  local k
  repeat s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end

local function howLong(secs)
  secs = floor(secs + 0.5)
  if secs < 90 then return secs .. " second" .. (secs == 1 and "" or "s") end
  return floor(secs / 60 + 0.5) .. " minutes"
end

local function say(line)
  if type(NS.print) == "function" then NS.print(line) end
end

local function summaryOf(c, kind)
  local K = KINDS[kind or "shipped"] or KINDS.shipped
  local m = type(c) == "table" and c[K.sum] or nil
  return type(m) == "table" and m or nil
end

-- Every id known to give no answer that still has no reading: this sweep's, and the earlier sweeps' ids this
-- one has not asked again yet (they wait at the end of its list).
local function missText(s)
  local parts = {}
  for i, id in ipairs(s.miss) do parts[i] = tostring(id) end
  for i = s.i, #s.ids do
    local id = s.ids[i]
    if s.prior[id] then parts[#parts + 1] = tostring(id) end
  end
  for id in pairs(s.out) do
    if s.prior[id] then parts[#parts + 1] = tostring(id) end
  end
  table.sort(parts, function(a, b) return tonumber(a) < tonumber(b) end)
  return concat(parts, ",")
end

-- The summary in the saved table, kept current so a /reload in the middle leaves a true picture.
local function note(s, final)
  local sum = s.sum
  sum.read = s.read
  sum.secs = floor(s.clock + 0.5)
  if final ~= nil or s.missDirty then
    sum.miss = missText(s)
    s.missDirty = false
  end
  if final ~= nil then sum.done = final end
end

local function stopDriver()
  if driver then pcall(driver.SetScript, driver, "OnUpdate", nil) end
end

-- Ends the sweep. why: nil = every id was handled; else the reason it stopped early. quiet: no chat (logging out).
local function finish(why, quiet)
  local s = run
  if not s then return end
  run = nil
  stopDriver()
  -- what was still waiting was neither read nor refused: it stays for the next sweep
  note(s, why == nil)
  if s.read > 0 and s.kind == "shipped" then
    local Ch = NS.Chains                 -- chain names come from quest titles: let them be worked out again
    if type(Ch) == "table" and type(Ch.reset) == "function" then pcall(Ch.reset) end
  end
  if quiet then return end
  local w = s.word
  if why == nil then
    say(("%s: finished. %s read, %s no answer, %s seconds. /reload writes the saved file; then send it.")
      :format(w, commas(s.read), commas(#s.miss), commas(s.clock)))
  else
    say(("%s: stopped (%s). %s of %s read, %s no answer, %s seconds. /candle %s goes on with the rest.")
      :format(w, why, commas(s.read), commas(s.total), commas(#s.miss), commas(s.clock), w))
  end
  if s.unsaved > 0 then
    say(("%s: %s answered but not saved: the saved list is full (%s readings)."):format(w, commas(s.unsaved),
      commas(s.cap or 0)))
  end
  if #s.miss > 0 then
    local parts = {}
    for i = 1, math.min(#s.miss, 20) do parts[i] = tostring(s.miss[i]) end
    say(w .. ": no answer for " .. concat(parts, ", ")
      .. (#s.miss > 20 and (" and " .. commas(#s.miss - 20) .. " more (all in the saved file)") or "")
      .. ". They have no reading and are asked again by the next /candle " .. w .. ".")
  end
end

local function progress(s)
  local handled = s.read + #s.miss + s.unsaved
  local tenth = floor(handled * 10 / s.total)
  if tenth > s.tenth then
    s.tenth = tenth
    note(s)
    if tenth < 10 then
      say(("%s: %d%% (%s of %s read, %s no answer)"):format(s.word, tenth * 10, commas(s.read), commas(s.total),
        commas(#s.miss)))
    end
  end
end

local function drop(s, id)
  if s.out[id] then
    s.out[id] = nil
    s.nOut = s.nOut - 1
  end
end

local function missed(s, id)
  drop(s, id)
  s.miss[#s.miss + 1] = id
  s.missDirty = true
  progress(s)
end

-- The raw answers of the two item calls: for the first 3 quests with a choice and the first 3 with a reward item
-- and no choice. second: this is the second look at the quest; its answers are added to the sample it has.
local function sample(s, id, second)
  local samples = s.sum.samples
  local kinds = { choice = 0, reward = 0 }
  for _, e in ipairs(samples) do
    if type(e) == "table" then
      if e.id == id then
        if second then
          e.choice2 = packCall("GetQuestLogChoiceInfo", 1, id)
          e.reward2 = packCall("GetQuestLogRewardInfo", 1, id)
        end
        return
      end
      local k = e.kind == "reward" and "reward" or "choice"
      kinds[k] = kinds[k] + 1
    end
  end
  if second then return end
  local n = num(first(try("GetNumQuestLogChoices", id))) or 0
  local ni = num(first(try("GetNumQuestLogRewards", id))) or 0
  local kind = n >= 1 and "choice" or ni >= 1 and "reward" or nil
  if not kind or kinds[kind] >= SAMPLES_MAX then return end
  samples[#samples + 1] = { id = id, kind = kind, n = n, ni = ni, choice = packCall("GetQuestLogChoiceInfo", 1, id),
    reward = packCall("GetQuestLogRewardInfo", 1, id) }
end

-- Reads the quest and saves the reading. trusted: its load result said success.
local function take(s, id, trusted)
  local o = s.out[id]
  local r, got, again = readQuest(id, trusted)
  if got then pcall(sample, s, id, o ~= nil and o.looked == true) end
  if again and o and not o.looked then      -- an item's id or name did not come yet: one more look
    o.looked = true
    o.retry = s.clock + RETRY
    o.trusted = trusted
    return
  end
  if not got then
    missed(s, id)
    return
  end
  local c, mined = store(s.kind)
  if not c then
    finish("the saved table cannot be written")
    return
  end
  if s.cap and mined[id] == nil then
    if s.kept >= s.cap then          -- full: a new id is not saved (ids that have a reading are still read again)
      drop(s, id)
      s.unsaved = s.unsaved + 1
      progress(s)
      return
    end
    s.kept = s.kept + 1
  end
  mined[id] = lay(mined[id], r)
  asked[s.kind][id] = true
  drop(s, id)
  soft[id] = (not trusted) and s.kind or nil
  s.read = s.read + 1
  s.sum.read = s.read
  s.sum.secs = floor(s.clock + 0.5)
  progress(s)
end

local function onLoad(_, questID, success)
  if type(questID) ~= "number" then return end
  local s = run
  local o = s and s.out[questID]
  if o then
    if o.retry then return end
    if success == true then take(s, questID, true) else missed(s, questID) end
  elseif success == true and soft[questID] then
    -- read earlier without a load result: now that it has loaded, the full reading replaces that one
    local kind = soft[questID]
    soft[questID] = nil
    local c, mined = store(kind)
    local r, got = readQuest(questID, true)
    if c and got then mined[questID] = lay(mined[questID], r) end
  end
end

local function titleAnswers(id)
  return text(first(try("C_QuestLog.GetTitleForQuestID", id))) ~= nil
end

local function release(s)
  local id = s.ids[s.i]
  s.i = s.i + 1
  local o = { at = s.clock }
  s.out[id] = o
  s.nOut = s.nOut + 1
  s.relTail = s.relTail + 1
  s.rel[s.relTail] = s.clock
  local request = fnAt("C_QuestLog.RequestLoadQuestByID")
  if not request then
    o.alone, o.now = true, true          -- nothing will load it: its title answers already or never
  else
    local ok = pcall(request, id)        -- the load result may arrive inside this call
    if s.out[id] == o and (not ok or not listening) then o.alone = true end
  end
end

-- One frame (or timer step) of the sweep.
local function step(elapsed)
  local s = run
  if not s then return end
  elapsed = num(elapsed) or 0
  if elapsed < 0 then elapsed = 0 elseif elapsed > STEP_MAX then elapsed = STEP_MAX end
  s.clock = s.clock + elapsed
  -- the loads that are waiting (at most 5)
  local waiting = {}
  for id in pairs(s.out) do waiting[#waiting + 1] = id end
  for _, id in ipairs(waiting) do
    local o = s.out[id]
    if run ~= s then return end
    if o then
      local age = s.clock - o.at
      if o.retry then
        if s.clock >= o.retry then take(s, id, o.trusted) end
      elseif (o.alone or age >= GRACE) and titleAnswers(id) then
        take(s, id, false)
      elseif o.now or age >= TIMEOUT then
        missed(s, id)
      end
    end
  end
  if run ~= s then return end
  -- release: at most `rate` in any second, never more than 5 waiting, and no burst after a slow frame
  local perSecond = rate()
  local cap = math.max(1, math.min(elapsed * perSecond, MAX_OUT))    -- one frame's share, never more than 5
  s.tokens = math.min(s.tokens + elapsed * perSecond, cap)
  local rel = s.rel
  while s.relHead <= s.relTail and s.clock - rel[s.relHead] >= 1 do
    rel[s.relHead] = nil
    s.relHead = s.relHead + 1
  end
  while run == s and s.tokens >= 1 and s.nOut < MAX_OUT and s.i <= #s.ids
      and (s.relTail - s.relHead + 1) < perSecond do
    s.tokens = s.tokens - 1
    release(s)
  end
  if run == s and s.i > #s.ids and s.nOut == 0 then finish(nil) end
end

-- Exposed for the tests and for nothing else: one step of the given length.
function Mine.step(elapsed)
  local ok, err = pcall(step, elapsed)
  if not ok and run then finish("an error: " .. tostring(err)) end
end

local function startDriver(s)
  if driver == nil then
    driver = false
    if type(CreateFrame) == "function" then
      local ok, f = pcall(CreateFrame, "Frame")
      if ok and type(f) == "table" and type(f.SetScript) == "function" then driver = f end
    end
  end
  if driver and pcall(driver.SetScript, driver, "OnUpdate", function(_, elapsed) Mine.step(elapsed) end) then
    return true
  end
  if type(NS.after) ~= "function" then return false end
  local function tick()
    if run ~= s then return end
    Mine.step(TICK)
    if run == s and not NS.after(TICK, tick) then finish("the client's timer stopped") end
  end
  return NS.after(TICK, tick) == true
end

local function questIds()
  local db = NS.DB
  if type(db) ~= "table" or type(db.questIds) ~= "function" then return nil end
  local ok, list = pcall(db.questIds)
  if not ok or type(list) ~= "table" then return nil end
  return list
end

-- Work on a private list. The shared reader owns the sorted client-only quest ids.
function Mine.moreIds()
  local ids = NS.DB and NS.DB.mineIds and NS.DB.mineIds()
  if type(ids) ~= "table" then return nil end
  local out, seen = {}, {}
  for _, id in ipairs(ids) do
    if #out >= IDS_MAX then break end
    if type(id) == "number" and id > 0 and id % 1 == 0 and not seen[id] then
      out[#out + 1] = id
      seen[id] = true
    end
  end
  if #out == 0 then return nil end
  table.sort(out)
  return out
end

-- The ids a sweep of this kind walks; nil and the reason when there are none.
local function listFor(kind)
  if kind ~= "more" then
    local all = questIds()
    if not all or #all == 0 then return nil, "mine: no quest data is loaded, so there is no list of quests to read." end
    return all
  end
  local list = Mine.moreIds()
  if not list then
    return nil, "mine more: the list of the client's quest ids (Kobold DB) is not loaded. Update the quest data and"
      .. " restart the game."
  end
  local shipped = {}               -- an id the data ships now belongs to the first sweep
  for _, id in ipairs(questIds() or {}) do shipped[id] = true end
  local out = {}
  for _, id in ipairs(list) do if not shipped[id] then out[#out + 1] = id end end
  if #out == 0 then return nil, "mine more: every quest id of the client's list is shipped now; /candle mine reads them." end
  return out
end

local statusLines

function Mine.start(again, kind)
  kind = (kind == "more") and "more" or "shipped"
  local K = KINDS[kind]
  if run then
    for _, line in ipairs(statusLines()) do say(line) end
    return false
  end
  local c, mined = store(kind)
  if not c then
    say(K.word .. ": nothing can be saved (the saved readings were written by a newer Candle, or are not loaded yet).")
    return false
  end
  local all, why = listFor(kind)
  if not all then
    say(why)
    return false
  end
  local b, level = build(), playerLevel()
  local before = summaryOf(c, kind)
  -- ids an earlier sweep on this build got no answer for: asked last
  local prior, late = {}, {}
  if before and before.build == b and type(before.miss) == "string" then
    for part in before.miss:gmatch("%d+") do prior[tonumber(part)] = true end
  end
  local ids = {}
  for _, id in ipairs(all) do
    id = posInt(id)
    local old = id and mined[id]
    -- also: an item count that did not come in an earlier session is asked for again, once a session
    if id and (Mine.wanted(old, b, level, again)
        or (not asked[kind][id] and type(old) == "table" and (countless(old.items) or countless(old.choices)))) then
      if prior[id] and type(mined[id]) ~= "table" then late[#late + 1] = id else ids[#ids + 1] = id prior[id] = nil end
    end
  end
  for id in pairs(prior) do prior[id] = nil end
  for _, id in ipairs(late) do ids[#ids + 1] = id prior[id] = true end
  if #ids == 0 then
    say(("%s: all %s quests already have a reading from this client build. /candle %s again reads them all again.")
      :format(K.word, commas(#all), K.word))
    return false
  end
  if not hooked then
    hooked = true
    listening = type(NS.on) == "function" and NS.on("QUEST_DATA_LOAD_RESULT", onLoad) == true
    if type(NS.on) == "function" then
      NS.on("PLAYER_LOGOUT", function() finish("logging out", true) end)
      NS.on("PLAYER_LEAVING_WORLD", function() finish("leaving the world", true) end)
    end
  end
  -- the last sweep's samples of the same build are kept until there are three
  local samples = {}
  if before and before.build == b and type(before.samples) == "table" then
    for _, e in ipairs(before.samples) do
      if type(e) == "table" and #samples < 2 * SAMPLES_MAX then samples[#samples + 1] = e end
    end
  end
  local kept = 0
  for _ in pairs(mined) do kept = kept + 1 end
  local s = { ids = ids, i = 1, total = #ids, out = {}, nOut = 0, read = 0, miss = {}, missDirty = true,
    prior = prior, clock = 0, tokens = 1, rel = {}, relHead = 1, relTail = 0, tenth = 0,
    kind = kind, word = K.word, cap = K.cap, kept = kept, unsaved = 0 }
  s.sum = { build = b, day = today(), char = type(NS.charKey) == "function" and NS.charKey() or nil, plv = level,
    total = #ids, read = 0, miss = "", secs = 0, done = false, samples = samples }
  c[K.sum] = s.sum
  run = s
  if not startDriver(s) then
    run = nil
    c[K.sum] = before
    say(K.word .. ": this client gives no frame and no timer to pace a sweep with, so none was started.")
    return false
  end
  local perSecond = rate()
  local already = #ids < #all and (" (" .. commas(#all - #ids) .. " already read on this client build)") or ""
  if kind == "more" then
    say(("mine more: reading %s of the %s quest ids the client knows and Candle does not ship%s, %d a second: about"
      .. " %s if the game answers every one, up to %s if it answers none (an unanswered id waits %d seconds, %d at"
      .. " a time). /candle mine stop stops it.")
      :format(commas(#ids), commas(#all), already, perSecond, howLong(#ids / perSecond),
        howLong(#ids * TIMEOUT / MAX_OUT), TIMEOUT, MAX_OUT))
  else
    say(("mine: reading %s of %s quests%s, %d a second: about %s if the game answers at once. /candle mine stop stops it.")
      :format(commas(#ids), commas(#all), already, perSecond, howLong(#ids / perSecond)))
  end
  if not fnAt("C_QuestLog.RequestLoadQuestByID") then
    say(K.word .. ": this client has no call to load a quest, so only quests it already knows will answer.")
  elseif not listening then
    say(K.word .. ": this client does not report when a quest has loaded, so empty answers are not recorded.")
  end
  return true
end

function Mine.stop()
  if not run then
    say("mine: no sweep is running.")
    return false
  end
  finish("you stopped it")
  return true
end

local function countMisses(sum)
  local misses = 0
  for _ in (NS.rdStr(sum, "miss", "") or ""):gmatch("%d+") do misses = misses + 1 end
  return misses
end

-- The second sweep's lines: its readings, and its last run.
local function moreLines(lines)
  local c, mined = store("more")
  local have, same = 0, 0
  local b = build()
  for _, r in pairs(mined or {}) do
    have = have + 1
    if r.build == b then same = same + 1 end
  end
  local list = Mine.moreIds() and listFor("more")
  if list then
    lines[#lines + 1] = ("mine more: %s of the %s client quest ids Candle does not ship have a reading (%s from this"
      .. " client build)."):format(commas(have), commas(#list), commas(same))
  else
    lines[#lines + 1] = ("mine more: %s readings; the list of the client's quest ids (Kobold DB) is not loaded.")
      :format(commas(have))
  end
  local sum = summaryOf(c, "more")
  if sum then
    lines[#lines + 1] = ("mine more: the last one read %s of %s, %s no answer, %s seconds%s.")
      :format(commas(NS.rdNum(sum, "read", 0)), commas(NS.rdNum(sum, "total", 0)), commas(countMisses(sum)),
        commas(NS.rdNum(sum, "secs", 0)), NS.rdBool(sum, "done", false) and "" or " (it did not finish)")
  end
end

function statusLines()
  local lines = {}
  local s = run
  if s then
    local left = s.total - s.read - #s.miss
    lines[1] = ("%s: %s of %s read, %s no answer, %d waiting; about %s left at %d a second.")
      :format(s.word, commas(s.read), commas(s.total), commas(#s.miss), s.nOut, howLong(left / rate()), rate())
    if s.kind == "more" then
      local _, mined = store()
      local have = 0
      for _ in pairs(mined or {}) do have = have + 1 end
      lines[2] = ("mine: %s shipped quests have a reading."):format(commas(have))
    else
      moreLines(lines)
    end
    return lines
  end
  local c, mined = store()
  local have, same = 0, 0
  local b = build()
  for _, r in pairs(mined or {}) do
    have = have + 1
    if r.build == b then same = same + 1 end
  end
  lines[1] = ("mine: no sweep is running. %s quests have a reading (%s from this client build)."):format(commas(have), commas(same))
  local sum = summaryOf(c)
  if sum then
    lines[2] = ("mine: the last sweep read %s of %s, %s no answer, %s seconds%s.")
      :format(commas(NS.rdNum(sum, "read", 0)), commas(NS.rdNum(sum, "total", 0)), commas(countMisses(sum)),
        commas(NS.rdNum(sum, "secs", 0)), NS.rdBool(sum, "done", false) and "" or " (it did not finish)")
  end
  moreLines(lines)
  lines[#lines + 1] = ("mine: /candle mine starts or continues; mine again reads everything again; mine more reads the"
    .. " client's quest ids Candle does not ship; mine rate <%d to %d> (now %d a second).")
    :format(RATE_MIN, RATE_MAX, rate())
  return lines
end
Mine.status = statusLines

local function command(rest)
  rest = (rest or ""):lower()
  local word, value = rest:match("^(%S*)%s*(%S*)")
  if word == "" then
    Mine.start(false)
  elseif word == "again" then
    if run then
      say("mine: a sweep is running. /candle mine stop first.")
    else
      Mine.start(true)
    end
  elseif word == "more" then
    if value == "status" then
      for _, line in ipairs(statusLines()) do say(line) end
    elseif run and value == "again" then
      say("mine more: a sweep is running. /candle mine stop first.")
    else
      Mine.start(value == "again", "more")       -- while one runs: its status
    end
  elseif word == "stop" then
    Mine.stop()
  elseif word == "status" then
    for _, line in ipairs(statusLines()) do say(line) end
  elseif word == "rate" then
    local n = tonumber(value)
    if n and n == floor(n) and n >= RATE_MIN and n <= RATE_MAX and type(NS.settings) == "function" then
      NS.settings().mineRate = n
      say(("mine: %d quests a second."):format(n))
    else
      say(("mine: %d quests a second. /candle mine rate <%d to %d> changes it."):format(rate(), RATE_MIN, RATE_MAX))
    end
  else
    say("mine: /candle mine (start or status), mine stop, mine status, mine again, mine more, mine more again,"
      .. " mine rate <n>.")
  end
end

if type(NS.command) == "function" then
  NS.command("mine", command,
    "read every quest from the game into the saved file (mine stop | status | again | more | rate <n>; read-only)")
end
