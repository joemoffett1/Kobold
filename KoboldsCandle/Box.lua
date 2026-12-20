-- Kobold's Candle: what the quest box says (NS.Box). Moved here unchanged from the third look test (LookTest.lua,
-- notes/looktest3.md) when the old views were removed (2026-11-18, notes/standard-window.md); Window.lua draws it.
-- Logic only: it reads Candle's data and logic (DB, Model, Rules, Chains, Xp) and the character's env (NS.env, from
-- Game.lua); it makes no call to the game client itself.
--
--   NS.Box.env()                        -> the env of the character shown (NS.env, through pcall)
--   NS.Box.zone(env)                    -> zone key, "here" | "first": where the character stands, else the first
--                                          zone with quests for this side
--   NS.Box.zoneName(key, env)           -> the zone's name
--   NS.Box.stateWord(state, minLevel)   -> "Can take", "In your log" ...
--   NS.Box.tagged(id, env)              -> the quest's name with its tag (Model.taggedName)
--   NS.Box.tagText(text, ids, env)      -> a line with every named quest tagged
--   NS.Box.spots(id, env, map)          -> { start = {x, y} | nil, finish = {x, y} | nil } on that map
--   NS.Box.chainBlocks(id, env, all, o) -> the quest's chain as blocks (o.lists: lists of quests unfolded)
--   NS.Box.boxBlocks(id, env, more, o)  -> the quest box, top to bottom, as blocks; info
--   NS.Box.pageBlocks(id, env, q)       -> failed, timer, money needed, description (the game's page; env functions)
--   NS.Box.timeText(seconds)            -> "12 min 34 s"
-- Block kinds: title, sub, head, para, where, chain, step, group, fold, line, items, gains, check, note, pair, money
-- ({ text = "Requires", copper, money }), qitem, qfold (a list of quests, CHAIN2: see Box.questItems), controls
-- ({ quest, items = Box.pageControls }: under the title), gap ({ text = "... 14 earlier steps", n }: steps of a long
-- chain not shown). A block with more = true belongs to "More details".
--   NS.Box.pageControls(id, env)        -> Set as goal / Hide this quest / Mark done, as the page offers them
--   NS.Box.canMarkDone(id, env)         -> true | false, why: Mark done is offered only where the game cannot say
--   NS.Box.questItems(ids, env, o)      -> one qitem block per quest (+ a qfold when long)
--   NS.Box.fromText(id, env)            -> "Owen Thadd · Undercity": who gives the quest and where
--   NS.Box.listLabel(text, ids, env)    -> "Do one of these 40 quests" for a sentence that names them all
--   NS.Box.thereLine(place, env)        -> { kind = "note", there = true, text = "Getting there: ..." } | nil: how to
--                                          reach a place in words (Travel.lua, ticket P2-035); never a mark or arrow

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Box = NS.Box or {}
NS.Box = Box

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function list(t) if isTable(t) then return t end return {} end

Box.SEP = " \194\183 "       -- " · "
Box.CHAIN_FOLD = 7            -- a chain longer than this shows the step in front of the player, the rest folded
Box.CHAIN_AROUND = 2          -- ... with this many steps before and after it (review U17)

-- The character playing (the old window's "show another character" choice, NS.viewChar, went with it).
function Box.env()
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then return e end
  end
  return {}
end

-- The reader's markers in quest text (ticket P2-046). The game writes its texts with markers it fills in for
-- whoever reads: $N the character's name, $C the class, $R the race, $B a line break, $G male:female; a word by
-- the character's sex. The data ships them raw (the Kobold DB import puts $N back where a recording had a
-- player's name). Box.readerText(text, who) -> the text as the player should read it. Logic only: `who` is
-- { name, class, race, sex } as the env has them (Box.reader(env)); the stored text is never changed, and nothing
-- here is saved or searched.
--   $N $n         who.name
--   $C $R         who.class / who.race as the client writes them; $c $r the same in lower case (ASCII names only)
--   $B $b         a line break
--   $G a:b;  $g   a when who.sex is not 3, b when it is 3 (UnitSex: 3 is female); spaces around a form are dropped
--   anything else ($T, $1oa, a lone $) is left as it is
-- With no name known, nothing is invented: ", $N" and "$N, " leave with their comma (the sentence still reads;
-- at the start of a sentence the next word gets its capital), and $N anywhere else stays "$N". A class or race
-- marker with no class or race known stays as it is.
local function known(v) return type(v) == "string" and v ~= "" and v or nil end
local function lowered(s) if s:find("[\128-\255]") then return s end return s:lower() end

function Box.readerText(text, who)
  if type(text) ~= "string" or not text:find("$", 1, true) then return text end
  who = isTable(who) and who or {}
  local name, class, race = known(who.name), known(who.class), known(who.race)
  local female = who.sex == 3
  local out = text:gsub("%$[Gg]%s*([^:;$]-)%s*:%s*([^:;$]-)%s*;", function(a, b) return female and b or a end)
  if name then
    out = out:gsub("%$[Nn]", function() return name end)
  else
    out = out:gsub(",%s*%$[Nn]", "")
    out = out:gsub("^%$[Nn],%s*(%a)", function(c) return c:upper() end)
    out = out:gsub("([%.!%?\n]%s*)%$[Nn],%s*(%a)", function(pre, c) return pre .. c:upper() end)
    out = out:gsub("%$[Nn],%s*", "")
  end
  if class then
    out = out:gsub("%$C", function() return class end)
    out = out:gsub("%$c", function() return lowered(class) end)
  end
  if race then
    out = out:gsub("%$R", function() return race end)
    out = out:gsub("%$r", function() return lowered(race) end)
  end
  out = out:gsub("%$[Bb]", "\n")
  return out
end

-- What Box.readerText needs of an env: the reader's name, class and race as the client writes them, and sex.
function Box.reader(env)
  if not isTable(env) then return nil end
  return { name = env.name, class = env.className, race = env.raceName, sex = env.sex }
end


local WORD = { open = "Can take", active = "In your log", ready = "Ready to turn in", done = "Done", locked = "Locked",
  never = "Not for you", lost = "Locked out", unknown = "Requirements not known" }
Box.WORD = WORD
function Box.stateWord(st, minLevel)
  if st == "soon" then return "Needs level " .. tostring(minLevel or "?") end
  return WORD[st] or tostring(st)
end
local ICON = { open = "take", active = "log", ready = "turnin", done = "done", unknown = "unknown" }
Box.ICON = ICON
local function iconOf(st) return ICON[st] or "no" end

local function zoneRows(key, env)
  local ok, rows = pcall(NS.Model.questRows, key, env, { myFaction = true })
  if ok and isTable(rows) then return rows end
  return {}
end

-- The zone the window shows: where the character stands when it has quests for its side, else the first that has.
function Box.zone(env)
  local M = NS.Model
  if not isTable(M) then return nil end
  env = env or Box.env()
  local ok, here = pcall(M.hereZone, env)
  if ok and here and #zoneRows(here, env) > 0 then return here, "here" end
  local ok2, zones = pcall(M.zoneList, env, { counts = false, ranges = false })
  if ok2 and isTable(zones) then
    for _, z in ipairs(zones) do
      if z.key and #zoneRows(z.key, env) > 0 then return z.key, "first" end
    end
  end
  return nil
end

local function zoneRec(key, env)
  local d = NS.DB
  return isTable(d) and isFn(d.zone) and key and d.zone(key, env and env.side) or nil
end
function Box.zoneName(key, env)
  local z = zoneRec(key, env)
  return z and z.name or (key and tostring(key) or "No zone")
end
local function mapName(m, env)
  if env and isFn(env.mapInfo) then
    local ok, info = pcall(env.mapInfo, m)
    if ok and isTable(info) and type(info.name) == "string" then return info.name end
  end
  local z = zoneRec("m" .. tostring(m), env)
  return z and z.name or ("map " .. tostring(m))
end

local function fmt(v) return string.format("%.1f", v) end

-- A quest's name with the tag that tells it apart from same-named quests (Model.questTag: the same everywhere).
local function tagged(id, env)
  local M = NS.Model
  if isTable(M) and isFn(M.taggedName) then
    local ok, full = pcall(M.taggedName, id, env)
    if ok and type(full) == "string" then return full end
  end
  local R = NS.Rules
  return R and R.questName(id, env and env.side) or ("quest " .. tostring(id))
end
Box.tagged = tagged

-- Puts the tag after every quest name a line names (the lines of Rules and Chains name quests by their plain name).
-- The ids are taken in the order the line names them (Rules builds its lines that way), each from where the last
-- one ended, so two quests of the same name in one line ("One of: X or X") each get their own tag.
local function tagText(text, ids, env)
  text = tostring(text or "")
  local seen, cursor = {}, 1
  for _, id in ipairs(ids) do
    if type(id) == "number" and not seen[id] then
      seen[id] = true
      local full, plain = nil, nil
      if isTable(NS.Model) and isFn(NS.Model.taggedName) then
        local ok, f, p = pcall(NS.Model.taggedName, id, env)
        if ok then full, plain = f, p end
      end
      if type(plain) == "string" and plain ~= "" then
        local from = cursor
        while true do
          local a, b = text:find(plain, from, true)
          if not a then break end
          if not text:sub(b + 1, b + 1):match("[%w']") then
            -- the line may name it tagged already (Rules' lines do since review R14): never tag twice
            if full ~= plain and text:sub(a, a + #full - 1) ~= full then
              text = text:sub(1, a - 1) .. full .. text:sub(b + 1)
              b = a + #full - 1
            end
            cursor = b + 1
            break
          end
          from = b + 1
        end
      end
    end
  end
  return text
end
Box.tagText = tagText

-- Who starts or ends a quest and where: { name, place, map, x, y, key, unknown } per NPC, object or item.
local function places(ref, kinds, env, zoneMap)
  local d = NS.DB
  local out = {}
  for _, k in ipairs(kinds) do
    for _, id in ipairs(list(ref and ref[k])) do
      local rec = isFn(d[k]) and d[k](id) or nil
      local name = rec and rec.name or (k .. " " .. tostring(id))
      if k == "item" then
        out[#out + 1] = { name = name, place = "an item: it starts the quest when you have it", item = id, unknown = true }
      else
        -- the first good spawn on the zone's map, else on the lowest map that has one ((-1, -1) is "place not
        -- known", review R19)
        local M = NS.Model
        local m, px, py
        if isTable(M) and isFn(M.spotOn) then
          px, py = M.spotOn(rec, zoneMap)
          if px then m = zoneMap else m, px, py = M.firstSpot(rec) end
        end
        local pt = m and { px, py } or nil
        local place = "place not known"
        if pt then
          place = mapName(m, env) .. " (" .. fmt(pt[1]) .. ", " .. fmt(pt[2]) .. ")"
          if isFn(d.hubName) then
            local ok, hub = pcall(d.hubName, m, pt[1], pt[2])
            if ok and type(hub) == "string" and hub ~= "" then place = hub .. ", " .. place end
          end
        end
        out[#out + 1] = { name = name .. ((rec and rec.title) and (" <" .. rec.title .. ">") or ""), plain = name, place = place,
          map = m, x = pt and pt[1] or nil, y = pt and pt[2] or nil, key = (k == "npc" and "n:" or "o:") .. tostring(id),
          npc = (k == "npc") and id or nil,            -- a person's number, for the giver's picture (P2-037)
          unknown = pt == nil }
      end
    end
  end
  return out
end

-- "Getting there" for one place ({ map, x, y } as places() gives them): the flight to take, from the flight points
-- this character knows, then the walk (Travel.lua). A line of words; nil when Travel.lua is not loaded, the place
-- has no position on the world, or the data addon has no flight routes.
function Box.thereLine(place, env)
  local Tr = NS.Travel
  if not (isTable(Tr) and isFn(Tr.line) and isTable(place) and place.map and place.x and place.y) then return nil end
  local ok, text = pcall(Tr.line, { map = place.map, x = place.x, y = place.y }, env)
  if ok and type(text) == "string" and text ~= "" then
    return { kind = "note", there = true, text = text }
  end
  return nil
end

-- Where the quest starts and ends on one map (the first giver and the first ender that stand on it).
function Box.spots(id, env, map)
  env = env or Box.env()
  local q = id and NS.DB.quest(id, env.side) or nil
  local out = {}
  if not q or not map then return out end
  for _, p in ipairs(places(q.starts, { "npc", "object" }, env, map)) do
    if p.map == map and not out.start then out.start = { p.x, p.y } end
  end
  for _, p in ipairs(places(q.ends, { "npc", "object" }, env, map)) do
    if p.map == map and not out.finish then out.finish = { p.x, p.y } end
  end
  return out
end

local function trim(s) return (tostring(s):gsub("^%s+", "")) end

-- ---------------------------------------------------------------- a list of quests is a list (CHAIN2, 2026-11-19)
-- The owner, on a chain step that is one of forty quests drawn as one "or" paragraph: "lists like this are a little
-- cluttered. can they be bulleted/labeled better and easy to see as an item with a hover state and saying where its
-- from". Wherever the box names two or more quests together, it now gives a short label (the block that held the
-- sentence) and one "qitem" block per quest:
--   { kind = "qitem", quest = id, text = tagged name, from = where it is from, state, icon, here = true | nil,
--     list = key, pos = n, hidden = true | nil, indent, more }
-- in the order: this quest, in your log, can take, not yet, done, not for you; by name inside each. Past
-- Box.LIST_FOLD items the rest are hidden = true and a "qfold" block follows:
--   { kind = "qfold", list = key, n = total, open = false, text = "Show all 40" }  ("Show fewer" when unfolded)
-- The painter shows hidden items when its view says that list is unfolded (QuestSheet: host.view.lists); a caller
-- of Box can unfold one itself with opts.lists = { [key] = true }. opts.chainAll unfolds the chain's steps, not its
-- lists: each list folds on its own.
Box.LIST_FOLD = 8

-- the order of a list: 0 this quest, 1 in your log, 2 can take, 3 not yet, 4 done, 5 not for you
local RANK = { active = 1, ready = 1, open = 2, soon = 3, locked = 3, unknown = 3, done = 4, never = 5, lost = 5 }
Box.LIST_RANK = RANK

local function stateOf(id, env)
  local q = NS.DB.quest(id, env.side)
  if not q then return "unknown" end
  local ok, s = pcall(NS.Rules.state, q, env)
  return ok and type(s) == "string" and s or "unknown"
end

-- A starter's place: the quest's own zone map first, else the lowest map with a good spawn -> zone name or nil
local function zoneOfRec(rec, homeMap, env)
  local M = NS.Model
  if not (isTable(M) and isFn(M.spotOn) and isTable(rec)) then return nil end
  local m
  if homeMap and M.spotOn(rec, homeMap) then m = homeMap
  else m = M.firstSpot(rec) end
  return m and mapName(m, env) or nil
end

-- Where a quest is from, in a few words: "Owen Thadd · Undercity", "Owen Thadd · Undercity, or Scrolls · Darkshore",
-- "from the item Strange Note (drops from Kobold Miner)", "giver not known". Two givers at most, then "(+N more)".
function Box.fromText(id, env)
  env = env or Box.env()
  local d = NS.DB
  local q = isTable(d) and isFn(d.quest) and d.quest(id, env.side) or nil
  if not q then return "giver not known" end
  local home = zoneRec(q.home, env)
  home = home and home.map or nil
  local parts, total = {}, 0
  for _, k in ipairs({ "npc", "object", "item" }) do
    for _, gid in ipairs(list(isTable(q.starts) and q.starts[k] or nil)) do
      total = total + 1
      if #parts < 2 then
        local rec = isFn(d[k]) and d[k](gid) or nil
        local name = rec and rec.name or nil
        if k == "item" then
          local t = "from the item " .. (name or ("item " .. tostring(gid)))
          local drops = isTable(rec) and list(rec.drops) or {}
          if #drops > 0 then
            local n1 = isFn(d.npc) and d.npc(drops[1]) or nil
            if n1 and n1.name then
              t = t .. " (drops from " .. n1.name .. (#drops > 1 and (" and " .. (#drops - 1) .. " more") or "") .. ")"
            end
          end
          parts[#parts + 1] = t
        elseif name then
          local z = zoneOfRec(rec, home, env)
          parts[#parts + 1] = name .. (z and (Box.SEP .. z) or "")
        else
          total = total - 1
        end
      end
    end
  end
  if #parts == 0 then return "giver not known" end
  local text = table.concat(parts, ", or ")
  if total > #parts then text = text .. " (+" .. (total - #parts) .. " more)" end
  return text
end

-- The blocks of one list of quests (see above). ids: quest ids (or { id = , state = } entries); o = { key, here =
-- the open quest, indent, more, all = unfolded }. -> a list of blocks (items, then a qfold when it is long)
function Box.questItems(ids, env, o)
  o = isTable(o) and o or {}
  local rows, seen = {}, {}
  for _, x in ipairs(list(ids)) do
    local id, st = x, nil
    if isTable(x) then id, st = x.id, x.state end
    if type(id) == "number" and not seen[id] then
      seen[id] = true
      st = (type(st) == "string" and RANK[st]) and st or stateOf(id, env)
      local full = tagged(id, env)
      local plainName = full
      local q = NS.DB.quest(id, env.side)
      if q and type(q.name) == "string" then plainName = q.name end
      rows[#rows + 1] = { id = id, state = st, text = full, sort = plainName:lower() .. "\0" .. full:lower(),
        rank = (id == o.here) and 0 or (RANK[st] or 3) }
    end
  end
  table.sort(rows, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.sort ~= b.sort then return a.sort < b.sort end
    return a.id < b.id
  end)
  local out = {}
  local fold = (not o.all) and #rows > Box.LIST_FOLD + 1        -- never fold away a single item: show it instead
  for i, r in ipairs(rows) do
    out[#out + 1] = { kind = "qitem", quest = r.id, text = r.text, from = Box.fromText(r.id, env), state = r.state,
      icon = iconOf(r.state), here = (r.id == o.here) or nil, list = o.key, pos = i,
      hidden = (fold and i > Box.LIST_FOLD) or nil, indent = o.indent, more = o.more }
  end
  if #rows > Box.LIST_FOLD + 1 then
    out[#out + 1] = { kind = "qfold", list = o.key, n = #rows, open = o.all == true, shown = fold and Box.LIST_FOLD or #rows,
      text = o.all and "Show fewer" or ("Show all " .. #rows), indent = o.indent, more = o.more }
  end
  return out
end

-- A sentence that names several quests ("Do one of: A or B or C", "Opened by: A or B", "Locked out: needs one of A or
-- B, but you did C") -> its label ("Do one of these 3 quests", "Opened by one of these 2 quests", "Locked out: needs
-- one of these 2 quests, but you did C"); short = true leaves out "these" (the first view's state line). nil when
-- the names cannot be found in the sentence (it then stays as it is).
function Box.listLabel(text, ids, env, short)
  text = tostring(text or "")
  local first, last, cursor = nil, nil, 1
  local n = 0
  for _, id in ipairs(list(ids)) do
    if type(id) == "number" then
      n = n + 1
      local full, plainName = nil, nil
      if isTable(NS.Model) and isFn(NS.Model.taggedName) then
        local ok, f, p = pcall(NS.Model.taggedName, id, env)
        if ok then full, plainName = f, p end
      end
      local a, b
      for _, s in ipairs({ full, plainName }) do
        if type(s) == "string" and s ~= "" and not a then a, b = text:find(s, cursor, true) end
      end
      if not a then return nil end
      first = first or a
      last, cursor = b, b + 1
    end
  end
  if n < 2 or not first then return nil end
  local prefix = text:sub(1, first - 1):gsub("[%s:]+$", "")
  local suffix = text:sub(last + 1)
  local noun = (short and "" or "these ") .. n .. " quests"
  local label
  if prefix == "" then label = "One of " .. noun
  elseif prefix:lower():find("one of$") then label = prefix .. " " .. noun
  else label = prefix .. " one of " .. noun end
  return label .. suffix
end

-- The quest's chain, for the first view: the chain's name when it has one, then every step in order with its state
-- and tagged name, the open quest marked. A chain longer than Box.CHAIN_FOLD opens at the step in front of the player
-- (review U17: the first step in the log, else the first not done; that step carries front = true and the chain block
-- its number as `front`) with Box.CHAIN_AROUND steps before and after it, plus the open quest's own step; the steps
-- left out are "gap" lines and a fold "Show all N steps" unfolds the chain (all = true shows every step, with "Show
-- fewer steps"). Variants of a step for another race or class are left out when one for this character is there
-- (said once).
--
-- The chain is the quest's LINE (Chains.line, M1-056): the quest data's own line through it (back along the
-- prerequisite, forward along `next`), never every quest it touches. Its lead-ins (breadcrumbs) are a "group" block
-- with role = "lead" and their items (list "chain:lead") before the steps, never steps; what the open quest opens or
-- needs off the line (another chain) follows the steps as role = "opens" / "needs" groups (lists "chain:opens",
-- "chain:needs"), each quest a link to its own page and chain.
function Box.chainBlocks(id, env, all, opts)
  local C = NS.Chains
  local out = {}
  if not isTable(C) or not isFn(C.shown) then return out end
  -- the line as the page shows it (Chains.shown: other races' and classes' variants left out): the one count every
  -- "N of M" reads (Chains.pos)
  local okL, view = pcall(C.shown, id, env)
  if not okL or not isTable(view) then return out end
  local line, hidden, nHidden = view.line, view.hidden or {}, view.nHidden or 0
  local steps, here = {}, nil
  for _, s in ipairs(view.steps) do
    local alts = s.ids
    do
      local isHere = s.here == true
      local text, sid, sst, group
      if #alts > 1 then
        -- a set of alternatives: a heading line, then one item per quest (CHAIN2)
        text = "One of these " .. #alts .. " quests"
        group = alts
        sid = isHere and id or alts[1]
        -- the set's state: done when one of them is, else the most open one (Chains.STATE_RANK)
        local SR = C.STATE_RANK or {}
        for _, x in ipairs(alts) do
          local xs = stateOf(x, env)
          if xs == "done" then sst = "done" break end
          if not sst or (SR[xs] or 9) < (SR[sst] or 9) then sst = xs end
        end
        if isHere then
          local q = NS.DB.quest(id, env.side)
          local okR, ss = pcall(NS.Rules.state, q, env)
          if okR then sst = ss end
        end
      else
        sid = alts[1]
        text = tagged(sid, env)
        local okR, ss = pcall(NS.Rules.state, NS.DB.quest(sid, env.side), env)
        sst = okR and ss or "unknown"
      end
      if group then
        steps[#steps + 1] = { kind = "group", text = text, n = #group, alts = group, state = sst, here = isHere }
      else
        -- a quest the other faction's only (s.other): a numbered step, greyed by its state ("never", as Candle shows
        -- the other side's quests elsewhere), never left out (the review of M1-056: 13 lines numbered on past them)
        steps[#steps + 1] = { kind = "step", quest = sid, text = text, state = sst, icon = iconOf(sst), here = isHere,
          other = s.other or nil }
      end
      if isHere then here = #steps end
    end
  end
  -- the lead-ins: not steps (M1-056). A lone quest with lead-ins is no chain (Chains.shown gives none): its lead-ins
  -- are its own notes ("Keep in mind", Box.NOTE_KINDS)
  local leads = view.leads or {}
  local named = line.named == true
  local headText = named and tostring(line.name) or ""
  out[#out + 1] = { kind = "chain", text = headText, estimate = line.estimate,
    count = (here and ("Step " .. here .. " of " .. #steps)) or (#steps .. " steps"),
    named = named, n = #steps, at = here, key = line.key, lead = (line.lead == id) or nil, renamed = line.renamed }
  local lists0 = isTable(opts) and isTable(opts.lists) and opts.lists or {}
  if #leads > 0 then
    out[#out + 1] = { kind = "group", role = "lead", n = #leads, state = nil,
      text = #leads == 1 and "Lead-in (optional, leads to step 1):" or ("Lead-in (optional, leads to step 1), one of these " .. #leads .. " quests:") }
    for _, b in ipairs(Box.questItems(leads, env, { key = "chain:lead", here = id, indent = 2,
        all = lists0["chain:lead"] == true })) do
      out[#out + 1] = b
    end
  end
  -- the step in front of the player (review U17): the first step in the log, else the first not done; a chain done
  -- to its end has none (the open quest's step stands in)
  local front
  for i, s in ipairs(steps) do
    if s.state == "active" or s.state == "ready" then front = i break end
  end
  if not front then
    for i, s in ipairs(steps) do if s.state ~= "done" then front = i break end end
  end
  out[1].front = front
  if front and front ~= here then steps[front].front = true end
  -- which steps show: all of them, or (a chain longer than Box.CHAIN_FOLD) the step in front of the player with
  -- Box.CHAIN_AROUND before and after it, and the open quest's own step; each gap is one dim line
  local show = {}
  if all or #steps <= Box.CHAIN_FOLD then
    for i = 1, #steps do show[i] = true end
  else
    local at = front or here or 1
    local span = 2 * Box.CHAIN_AROUND + 1
    local from = max(1, at - Box.CHAIN_AROUND)
    local to = min(#steps, from + span - 1)
    from = max(1, to - span + 1)
    for i = from, to do show[i] = true end
    if here then show[here] = true end
  end
  local lists = isTable(opts) and isTable(opts.lists) and opts.lists or {}
  local gap, shownN = 0, 0
  local function gapLine(n, where)
    local word = where == "first" and " earlier step" or (where == "last" and " more step" or " step")
    out[#out + 1] = { kind = "gap", text = "... " .. n .. word .. (n == 1 and "" or "s"), n = n }
  end
  for i = 1, #steps do
    if show[i] then
      if gap > 0 then gapLine(gap, shownN == 0 and "first" or "middle") gap = 0 end
      shownN = shownN + 1
      local s = steps[i]
      s.num = i
      local alts = s.alts
      s.alts = nil
      out[#out + 1] = s
      if alts then
        s.list = "chain:" .. i
        for _, b in ipairs(Box.questItems(alts, env, { key = s.list, here = id, indent = 2,
            all = lists[s.list] == true })) do
          out[#out + 1] = b
        end
      end
    else
      gap = gap + 1
    end
  end
  if gap > 0 then gapLine(gap, "last") end
  if #steps > Box.CHAIN_FOLD then
    if all then out[#out + 1] = { kind = "fold", text = "Show fewer steps", open = true }
    elseif shownN < #steps then out[#out + 1] = { kind = "fold", text = "Show all " .. #steps .. " steps", open = false, n = #steps } end
  end
  if nHidden > 0 then
    out[#out + 1] = { kind = "note", text = nHidden .. (nHidden == 1 and " step" or " steps") .. " for another race or class not listed." }
  end
  -- another chain met here (M1-056): what this quest opens or needs off its line, each a link (Needs and opens below
  -- keeps the whole graph)
  for _, part in ipairs({ { "opens", line.opens, "Also opens, another chain:", "Also opens, other chains:" },
      { "needs", line.needs, "Also needs, from another chain:", "Also needs, from other chains:" } }) do
    local xs = {}
    for _, x in ipairs(list(part[2])) do if not hidden[x] then xs[#xs + 1] = x end end
    if #xs > 0 then
      local key = "chain:" .. part[1]
      out[#out + 1] = { kind = "group", role = part[1], n = #xs, text = #xs == 1 and part[3] or part[4] }
      for _, b in ipairs(Box.questItems(xs, env, { key = key, here = id, indent = 2, all = lists0[key] == true })) do
        out[#out + 1] = b
      end
    end
  end
  return out
end

-- Lines of a quest's checklist that are not requirements: things that close the quest for good once something else
-- happens, and lead-ins. They go under "Keep in mind" as notes while they hold; a failed one is a requirement not met.
Box.NOTE_KINDS = { next = true, breadcrumbFor = true, exclusive = true, untilDone = true, disabledBy = true,
  breadcrumbDone = true, breadcrumb = true, suggest = true }

local function reasonIds(r)
  local ids = {}
  if type(r.quest) == "number" then ids[#ids + 1] = r.quest end
  for _, x in ipairs(list(r.quests)) do ids[#ids + 1] = x end
  if type(r.via) == "number" then ids[#ids + 1] = r.via end
  return ids
end

-- What the game's own quest page shows of a quest beyond Candle's data (the QUEST item, 2026-11-19), read through
-- env's functions (Game.lua makes the calls; Box makes none): for a held quest, "This quest has failed.", the time
-- left on its timer, the money it needs; then the quest's own description under "Description" (the game's text for
-- a held quest, else the long text the collector read at the giver, DB's `desc`). Nothing is added when nothing
-- answered. -> blocks, in the game's page order (they follow the objective sentence and its lines)
local function envCall(env, name, id)
  local fn = isTable(env) and env[name] or nil
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn, id)
  if ok then return v end
  return nil
end

-- 754 -> "12 min 34 s"; 720 -> "12 min"; 3725 -> "1 h 2 min"; 9 -> "9 s"
function Box.timeText(secs)
  secs = max(0, floor((tonumber(secs) or 0) + 0.5))
  local h, m, s = floor(secs / 3600), floor((secs % 3600) / 60), secs % 60
  if h > 0 then return h .. " h " .. m .. " min" end
  if m > 0 then return m .. " min" .. (s > 0 and (" " .. s .. " s") or "") end
  return s .. " s"
end

function Box.timerSeconds(id, env)
  local state = isTable(env) and isTable(env.log) and env.log[id]
  if not state or state == "failed" then return nil end
  local secs = envCall(env, "questTimer", id)
  if type(secs) == "number" and secs > 0 and secs < math.huge then return math.ceil(secs) end
  return nil
end

function Box.timerText(secs, compact)
  if not secs then return "" end
  if compact then return string.format("%d:%02d", floor(secs / 60), secs % 60) end
  local words = Box.timeText(secs)
  if secs >= 3600 and secs % 60 > 0 then words = words .. " " .. (secs % 60) .. " s" end
  return "Time left: " .. words
end

function Box.questFee(id, env)
  if not (isTable(env) and isTable(env.log) and env.log[id] ~= nil) then return end
  local copper = envCall(env, "questMoney", id)
  if type(copper) == "number" and copper > 0 then return copper end
end

function Box.pageBlocks(id, env, q)
  local out = {}
  env = isTable(env) and env or {}
  local held = isTable(env.log) and env.log[id] ~= nil
  if held then
    if env.log[id] == "failed" then out[#out + 1] = { kind = "line", text = "This quest has failed.", tone = "warn", failed = true } end
    local secs = Box.timerSeconds(id, env)
    if secs then out[#out + 1] = { kind = "line", text = Box.timerText(secs), timer = secs, timerId = id } end
    local copper = Box.questFee(id, env)
    if copper then
      local M = NS.Model
      local text = (isTable(M) and isFn(M.money)) and M.money(copper) or (tostring(copper) .. "c")
      out[#out + 1] = { kind = "money", text = "Requires", copper = copper, money = text }
    end
  end
  local desc = held and envCall(env, "questText", id) or nil
  if type(desc) ~= "string" or desc == "" then
    -- from the data: its reader's markers filled in (the game's own text above already is)
    desc = isTable(q) and type(q.desc) == "string" and q.desc ~= "" and Box.readerText(q.desc, Box.reader(env)) or nil
  end
  if desc then
    out[#out + 1] = { kind = "head", text = "Description" }
    out[#out + 1] = { kind = "para", text = desc, desc = true }
  end
  return out
end

-- ---------------------------------------------------------------- the page's own controls (SHEET, wave C, 2026-11-21)
-- Under the title: Set as goal / Remove goal, Hide this quest / Show this quest again, Mark done / Not done. Each
-- changes only Candle's own saved data (Goals, Model's saved marks), never the game; QuestSheet draws them and makes
-- the change on a click. Only for the character playing (env.mine ~= false): another character's page shows none.
--
-- "Mark done" is offered only where the game cannot tell Candle about the quest (wave C default 4):
--   the log is known and the quest is not in it, AND no completed-quest call of the client answered
--   (env.doneSrc is not "game", from C_QuestLog.GetAllCompletedQuestIDs, nor "flag", from
--   C_QuestLog.IsQuestFlaggedCompleted: it is "saved", "none" or not given), AND the client's answer is not still
--   awaited (the login grace: Box.doneAwaited, review L4), AND it is not done already, AND it is not hidden (review
--   L6: one mark a quest, so Mark done would silently lose the hide; "Show this quest again" first).
-- "Not done" shows whenever the quest carries the mark (the way to take it off). Where the game's list has answered
-- and says the quest is NOT done, the game wins (Model.markOverruled): the page works its state out without the mark,
-- says "You marked this done; the game says it is not" (the controls block's `note`) and the chip reads "Clear my mark".
-- "Hide this quest" is "ignore", shown for every quest the data has unless it is marked done (one quest holds one
-- mark: a done mark hides it from the default list already).
--   Box.canMarkDone(id, env) -> true | false, why
--   Box.pageControls(id, env) -> { { key = "goal" | "hide" | "done", label, on, tip }, ... }   (empty: none)
function Box.canMarkDone(id, env)
  env = isTable(env) and env or {}
  if env.mine == false then return false, "another character's quests are not marked here" end
  if not isTable(env.log) then return false, "the game has not given the quest log yet" end
  if env.log[id] ~= nil then return false, "in your quest log: the game says how it stands" end
  local src = env.doneSrc
  if src == "game" or src == "flag" then return false, "the game says which quests you have done" end
  if Box.doneAwaited(env) then return false, "the game has not answered yet which quests you have done" end
  if isTable(env.done) and env.done[id] == true then return false, "already done" end
  local M = NS.Model
  if isTable(M) and isFn(M.markOf) and M.markOf(id, env) == "ignore" then
    return false, "hidden in Candle: show it again first"     -- review L6: one mark a quest; Mark done would lose the hide
  end
  return true
end

-- Is the client's completed list still awaited (the login grace, review L4)? env.doneWait when Game.lua gives it;
-- else the saved list standing in for an empty answer at login (Game.probes.doneEmpty, set only then) while the
-- source is still "saved". A client that refused or lacks the call for good never sets that probe.
function Box.doneAwaited(env)
  env = isTable(env) and env or {}
  if env.doneWait ~= nil then return env.doneWait == true end
  if env.doneSrc ~= "saved" then return false end
  local G = NS.Game
  return isTable(G) and isTable(G.probes) and G.probes.doneEmpty ~= nil or false
end

-- The page's line when the game overrules a done mark (review L4), nil otherwise.
function Box.overruledNote(id, env)
  local M = NS.Model
  if isTable(M) and isFn(M.markOverruled) and M.markOverruled(id, env) then
    return "You marked this done; the game says it is not. The game's answer is used."
  end
  return nil
end

function Box.pageControls(id, env)
  env = isTable(env) and env or {}
  local out = {}
  if type(id) ~= "number" or env.mine == false then return out end
  local M, G = NS.Model, NS.Goals
  local mark = (isTable(M) and isFn(M.markOf)) and M.markOf(id, env) or nil
  if isTable(G) and isFn(G.has) and isFn(G.add) and isFn(G.remove) then
    local okH, has = pcall(G.has, id, type(env.key) == "string" and env.key or nil)
    has = okH and has == true
    out[#out + 1] = { key = "goal", label = has and "Remove goal" or "Set as goal", on = has,
      tip = has and "A goal of yours: Candle lists it under Goals. Click to remove it."
        or "Keep this quest as a goal: Candle lists it and the steps to it. Nothing changes in the game." }
  end
  local canSet = isTable(M) and isFn(M.setMark)
  if canSet and mark ~= "done" then
    local hidden = mark == "ignore"
    out[#out + 1] = { key = "hide", label = hidden and "Show this quest again" or "Hide this quest", on = hidden,
      -- review L8: "Show done and not for you" brings it back in the list only; the maps never draw a hidden quest
      tip = hidden and "Hidden in Candle: it shows in the list only with \"Show done and not for you\", and not on the maps."
        or "Hide it in Candle's list and on its maps (\"Show done and not for you\" still shows it in the list). Nothing changes in the game." }
  end
  if canSet then
    if mark == "done" and Box.overruledNote(id, env) then
      out[#out + 1] = { key = "done", label = "Clear my mark", on = true, overruled = true,
        tip = "You marked this quest done in Candle, but the game says it is not done, and the game wins. Click to take "
          .. "your mark off." }
    elseif mark == "done" then
      out[#out + 1] = { key = "done", label = "Not done", on = true,
        tip = "You marked this quest done in Candle. Click to take the mark off." }
    elseif Box.canMarkDone(id, env) then
      out[#out + 1] = { key = "done", label = "Mark done", on = false,
        tip = "The game does not say whether you have done this quest. Mark it done in Candle; nothing changes in the game." }
    end
  end
  return out
end

-- A quest in the character's log that Candle's data lacks (review R4): is it one?
function Box.unknownLog(id, env)
  return isTable(env) and isTable(env.log) and env.log[id] ~= nil
end

-- Its box: the game's name and level (env.logInfo, from the log walk), the state, a note that Candle has no data,
-- and the game's own objective lines (View.objectives with no data: the game's text and numbers alone).
function Box.unknownBlocks(id, env)
  local li = isTable(env.logInfo) and isTable(env.logInfo[id]) and env.logInfo[id] or {}
  local out = {}
  local name = type(li.name) == "string" and li.name ~= "" and li.name or ("Quest " .. tostring(id))
  out[#out + 1] = { kind = "title", text = name, id = id, unknown = true }
  local levelColour, level = NS.Rules.difficulty({ id = id, level = li.level }, env)
  local lv = type(level) == "number" and level > 0 and ("Level " .. level) or "Level not known"
  local v = env.log[id]
  local word = v == "ready" and WORD.ready or (v == "failed" and "Failed" or WORD.active)
  out[#out + 1] = { kind = "sub", text = lv, levelColour = levelColour, state = word, icon = v == "ready" and "turnin" or "log",
    tone = v == "ready" and "ready" or "active" }
  out[#out + 1] = { kind = "note", text = "Candle has no data for this quest. What the game says about it:" }
  out[#out + 1] = { kind = "head", text = "Objective" }
  local V = NS.View
  local objs = {}
  if isTable(V) and isFn(V.objectives) then
    local ok, o = pcall(V.objectives, { id = id }, env)
    if ok and isTable(o) then objs = o end
  elseif isFn(env.objectives) then                    -- without View: the game's lines as they are
    local ok, g = pcall(env.objectives, id)
    for _, e in ipairs(ok and isTable(g) and g or {}) do
      if isTable(e) and type(e.text) == "string" and e.text ~= "" then objs[#objs + 1] = { name = e.text } end
    end
  end
  if #objs == 0 then out[#out + 1] = { kind = "line", text = "The game gave no objectives.", tone = "dim" } end
  for _, o in ipairs(objs) do
    out[#out + 1] = { kind = "line", text = tostring(o.name) .. (o.text and (": " .. o.text) or ""),
      tone = o.done and "dim" or nil }
  end
  for _, b in ipairs(Box.pageBlocks(id, env, nil)) do out[#out + 1] = b end
  return out, { state = v == "ready" and "ready" or "active", unknown = true }
end

-- The quest box, top to bottom, as the game's quest page: title; level and state; Objective; Starts at; Turn in;
-- Where each objective of a quest is got, one short line each, for the box's FIRST view (the owner, 2026-11-19:
-- "I'd also like for the quests to always tell the user where to get the item they need. Hovering over could show
-- the item too"). Built from Model.questDetail's "Objectives" rows, the same rows "Where to find" lists in full
-- under More details, so the two cannot disagree.
--   -> { { kind = "npc" | "object" | "item", id, objective = i, name, text, none = true | nil, more = n,
--          tip = { { text, colour? } ... } } }   in the data's objective order
--   text: "Found in Xavian Waterfall · Ashenvale", "Drops from Venture Co. Enforcer (level 14-17), ~10% · The
--   Barrens (+2 more)", "Ashenvale: 22 known spots" (a creature or object is its own source), "Where to get it: not
--   recorded". tip: every source and place the rows have, for the hover.
function Box.objectiveWhere(id, env)
  env = env or Box.env()
  local M = NS.Model
  if not (isTable(M) and isFn(M.questDetail)) then return {} end
  local ok, rows = pcall(M.questDetail, id, env)
  if not ok or not isTable(rows) then return {} end
  local out, byT, inObj = {}, {}, false
  for _, r in ipairs(rows) do
    if r.head == true then inObj = r.text == "Objectives"
    elseif inObj and isTable(r.target) and r.role == "objective" then
      local t = r.target
      local e = byT[t]
      if not e then
        e = { kind = t.kind, id = t.id, objective = t.objective, name = t.name, rows = {} }
        byT[t] = e
        out[#out + 1] = e
      end
      e.rows[#e.rows + 1] = r
    end
  end
  local dim = { 0.72, 0.68, 0.6 }
  -- a quest done in a dungeon (Model.dungeonOf, the one rule): an objective with no place outdoors is "In the dungeon
  -- City of Dalaran", never "Place not known" (the owner in game, 2026-12-14)
  local dg = isFn(M.dungeonOf) and M.dungeonOf(id, env) or nil
  local inWords = dg and Box.inDungeonWords(dg) or nil
  for _, e in ipairs(out) do
    local first, place, sources, hidden = nil, nil, 0, 0
    local tipRows = { { text = tostring(e.name or "?") } }
    for _, r in ipairs(e.rows) do
      local text = trim(r.text)
      if r.kind == "tsource" then
        sources = sources + 1
        if not first then first = text end
        tipRows[#tipRows + 1] = { text = text }
      elseif r.kind == "tplace" then
        if sources <= 1 and not place then place = r end
        tipRows[#tipRows + 1] = { text = (sources > 0 and "   " or "") .. text, colour = dim }
      elseif r.kind == "tnone" then
        e.none = true
        tipRows[#tipRows + 1] = { text = text, colour = dim }
      elseif r.kind == "tmore" then
        hidden = hidden + (tonumber(r.hidden) or 0)
      end
    end
    -- "(+N more)": every other place to get it, one per source and zone (a source with no place counts once), from
    -- the target's own lists: the rows fold sources and zones past a few, so they cannot be counted (review LG6)
    local t = e.rows[1] and e.rows[1].target
    local all = 0
    for _, s in ipairs(isTable(t) and isTable(t.sources) and t.sources or {}) do
      local n = isTable(s.places) and #s.places or 0
      all = all + (n > 0 and n or 1)
    end
    local more
    if e.none and inWords then
      e.text, e.none, e.dungeon, more = inWords, nil, dg, 0
    elseif e.none then
      e.text = "Where to get it: not recorded"
      more = 0
    elseif first then
      local where = place and ((place.unknown and (inWords or "place not known")) or place.zoneName or trim(place.text)) or nil
      e.text = first .. (where and (Box.SEP .. where) or "")
      if place and place.unknown and inWords then e.dungeon = dg end
      more = math.max(0, all - 1)
    elseif place then
      e.text = place.unknown and (inWords or "Place not known") or trim(place.text)
      if place.unknown and inWords then e.dungeon = dg end
      more = math.max(0, all - 1)
    elseif inWords then
      e.text, e.dungeon, more = inWords, dg, 0
    else
      e.text, e.none, more = "Where to get it: not recorded", true, 0
    end
    if more > 0 then e.text = e.text .. " (+" .. more .. " more)" end
    if hidden > 0 then tipRows[#tipRows + 1] = { text = "+ " .. hidden .. " more under More details", colour = dim } end
    e.more, e.tip, e.rows = more, tipRows, nil
  end
  return out
end

-- A quest done in a dungeon or raid (Model.dungeonOf, 2026-12-14): the words under its objective.
--   Box.inDungeonWords(d) -> "In the dungeon City of Dalaran" | "In the raid Onyxia's Lair"
--   Box.dungeonBlock(id, env) -> nil | a "where" block (QuestSheet draws it as the other places: the name, the place
--     under it, "Pin on map" when the entrance is known): name = the words above, place = "Entrance: Alterac
--     Mountains 8.5, 59.2" (", seen in game" when the owner's reading, Model.SEEN_ENTRANCES) or Model.NO_ENTRANCE
function Box.inDungeonWords(d)
  if not isTable(d) then return nil end
  return "In the " .. (d.kind == "raid" and "raid" or "dungeon") .. " " .. tostring(d.name)
end
function Box.dungeonBlock(id, env)
  local M = NS.Model
  local d = isTable(M) and isFn(M.dungeonOf) and M.dungeonOf(id, env) or nil
  if not d then return nil end
  local e = d.entrance
  local place = (isFn(M.entranceWords) and M.entranceWords(d)) or M.NO_ENTRANCE or "Its entrance is not in the data yet."
  local hasPins = isTable(NS.Pins) and isFn(NS.Pins.add)
  return { kind = "where", role = "dungeon", name = Box.inDungeonWords(d), place = place, dungeon = d,
    pin = (hasPins and e) and { map = e.map, x = e.x, y = e.y, text = tostring(d.name) .. " entrance", quest = id,
      kind = "objective" } or nil }
end

-- The things of a dungeon quest that the data left out of the dungeon's map by its 8-point rule (ticket P2-054):
-- one quiet line each, or nothing.
Box.LEFT_OUT_WORDS = "places inside the dungeon, too many to mark on its map"
function Box.dungeonLeftOut(id, env, q)
  local D = NS.Dungeon
  q = q or (id and NS.DB.quest(id, (env or Box.env()).side)) or nil
  if not (isTable(D) and isFn(D.questLeftOut) and isTable(q) and type(q.home) == "string") then return {} end
  local ok, list = pcall(D.questLeftOut, q.home, id)
  if not ok or not isTable(list) or #list == 0 then return {} end
  local out = {}
  for _, t in ipairs(list) do
    out[#out + 1] = { kind = "line", tone = "dim", leftOut = t.key,
      text = ("%s: in %s %s"):format(tostring(t.name), t.points and tostring(t.points) or "many", Box.LEFT_OUT_WORDS) }
  end
  return out
end

-- Quest chain; Rewards. more = true adds, underneath: Before this, Opens, Requirements, Keep in mind, XP by your
-- level, Where to find, Labels. opts.chainAll = true unfolds a long chain. Nothing about where a value came from is
-- ever listed here (owner, 2026-11-17).
function Box.boxBlocks(id, env, more, opts)
  env = env or Box.env()
  opts = isTable(opts) and opts or {}
  local M, X, R = NS.Model, NS.Xp, NS.Rules
  local q = (id and NS.DB.quest(id, env.side)) or nil
  if not q then
    if id and Box.unknownLog(id, env) then return Box.unknownBlocks(id, env) end
    return { { kind = "note", text = id and ("Quest " .. tostring(id) .. " is not in Candle's data.") or "Pick a quest in the list." } }, nil
  end
  -- the game wins over an overruled done mark (review L4): the page's state is worked out without it
  local envS = isFn(M.gameWins) and M.gameWins(id, env) or env
  local ok, rows, info = pcall(M.questDetail, id, envS)
  rows = (ok and isTable(rows)) and rows or {}
  info = (ok and isTable(info)) and info or {}
  local st = info.state or "unknown"
  -- Older parts of the sheet also name linked quests. Apply the Tree's visibility
  -- rule to their text and click targets, without changing the eligibility verdict.
  local function visible(x)
    return not opts.compactLinks or NS.WikiQuest.linkedQuest(x, env) ~= nil
  end
  local function visibleReason(r)
    if opts.compactLinks then
      for _, x in ipairs(reasonIds(r)) do if not visible(x) then return false end end
    end
    return true
  end
  local by, sec = { top = {} }, "top"
  for _, r in ipairs(rows) do
    if r.head == true then sec = r.text; by[sec] = by[sec] or {}
    else local t = by[sec]; t[#t + 1] = r end
  end
  local out = {}
  local function add(b) out[#out + 1] = b; return b end
  local zmap = zoneRec(q.home, env)
  zmap = zmap and zmap.map or nil

  local _, _, tag = M.taggedName(id, env)
  add({ kind = "title", text = q.name or ("quest " .. tostring(id)), id = id, tag = tag })
  local controls = Box.pageControls(id, env)
  if #controls > 0 then add({ kind = "controls", quest = id, items = controls, note = Box.overruledNote(id, env) }) end
  local lv, level = nil, info.level or q.level
  if type(level) == "number" then lv = level < 0 and "Scales with your level" or ("Level " .. level)
  else lv = "Level not known" end
  local need = q.minLevel and ("Available from level " .. q.minLevel)
    or "Level needed not known"
  local stLine = Box.stateWord(st, q.minLevel)
  if st == "active" and isTable(env.log) and env.log[id] == "failed" then stLine = "Failed" end
  if st == "never" or st == "lost" or st == "locked" then
    local okL, line = pcall(R.stateLine, q, env, st, info.reasons)
    if okL and type(line) == "string" then
      -- a reason that names several quests says how many, not every name (CHAIN2: the first view never grows by a list)
      for _, f in ipairs(info.reasons and info.reasons.fails or {}) do
        if f.text == line and not visibleReason(f) then line = nil break end
        if f.text == line and #list(f.quests) >= 2 then
          line = Box.listLabel(line, f.quests, env, true) or line
          break
        end
      end
    end
    if okL and type(line) == "string" and line ~= stLine then stLine = stLine .. ": " .. line:gsub("^Locked out: ", "") end
  end
  add({ kind = "sub", text = lv .. Box.SEP .. need, state = tagText(stLine, reasonIds((info.reasons and info.reasons.fails and info.reasons.fails[1]) or {}), env),
    icon = iconOf(st), tone = st, levelColour = info.levelColour })

  -- Not in the game yet (ticket P2-055): the data's mark, said on the page with its reason in plain words. Not said
  -- for a quest in the character's log or handed in: the game beats the mark (Model.notInGameNote).
  if isFn(M.notInGameNote) and isFn(M.notInGame) then
    local okN, note = pcall(M.notInGameNote, id, env)
    if okN and type(note) == "string" then
      local _, _, why = pcall(M.notInGame, id)
      local text = note:sub(1, 1):upper() .. note:sub(2)
      if type(why) == "string" and why ~= "" then text = text .. ": " .. why end
      add({ kind = "line", text = text .. ".", tone = "warn", notInGame = true })
    end
  end

  local page = Box.pageBlocks(id, env, q)
  if opts.compactLinks then
    local fee
    for _, b in ipairs(page) do if b.kind == "money" then fee = b.copper end end
    add({ kind = "fieldGuide", facts = NS.WikiQuest.rewardFacts(q, env, fee) })
  end

  add({ kind = "head", text = "Objective" })
  add({ kind = "para", text = Box.readerText(q.text, Box.reader(env)) or "Not recorded.", tone = (not q.text) and "dim" or nil })
  -- a quest done in a dungeon: which one, and where its door is (with "Pin on map"), under the objectives
  local dgb = Box.dungeonBlock(id, env)
  if dgb then add(dgb) end
  for _, b in ipairs(page) do
    if not opts.compactLinks or b.kind ~= "money" then add(b) end
  end
  -- Inside a dungeon (P2-054): a creature or object of this quest that stands in more than 8 places inside its
  -- dungeon gets no mark on the dungeon's map; it is named here, under the objectives, with how many places
  for _, b in ipairs(Box.dungeonLeftOut(id, env, q)) do add(b) end

  local hasPins = isTable(NS.Pins) and isFn(NS.Pins.add)
  -- "Getting there" (P2-035): one line of words under the place the player goes to next: where the quest is handed
  -- in while it is in the log, where it starts before that; none once it is done. The first giver or ender with a
  -- place is the one meant.
  local held = isTable(env.log) and env.log[id] ~= nil
  local thereRole = (st ~= "done") and (held and "end" or "start") or nil
  local function whereBlocks(head, ref, kinds, role)
    add({ kind = "head", text = head })
    local ps = places(ref, kinds, env, zmap)
    if #ps == 0 then add({ kind = "line", text = "Not known", tone = "dim" }) end
    local first
    for _, p in ipairs(ps) do
      add({ kind = "where", role = role, name = p.name, place = p.place, unknown = p.unknown == true, npc = p.npc, item = p.item,
        pin = (hasPins and not p.unknown) and { map = p.map, x = p.x, y = p.y, key = p.key, text = p.plain, quest = id,
          kind = role } or nil })
      if not first and not p.unknown and p.map then first = p end
    end
    if role == thereRole and first then
      local line = Box.thereLine(first, env)
      if line then add(line) end
    end
  end
  whereBlocks("Starts at", q.starts, { "npc", "object", "item" }, "start")
  whereBlocks("Turn in", q.ends, { "npc", "object" }, "end")

  -- the chain, in the first view (owner, 2026-11-17: "For chains I'd like the other quests in the chain to show here")
  local chain = opts.compactLinks and {} or Box.chainBlocks(id, env, opts.chainAll == true, opts)
  if #chain > 0 then
    add({ kind = "head", text = "Quest chain" })
    for _, b in ipairs(chain) do add(b) end
  end

  if opts.compactLinks then
    local chain, tree = NS.WikiQuest.relationships({ id = id, q = q, env = env, chain = NS.WikiQuest.chain(id, env) })
    add({ kind = "questLinks", sections = { chain, tree } })
  else
    -- rewards: what you choose, what you get, then XP and money with the game's icons, reputation as a line
    add({ kind = "head", text = "Rewards", rule = true })
    local rw = isTable(q.reward) and q.reward or {}
    local function itemsOf(t)
      local o = {}
      for _, it in ipairs(list(t)) do
        local rec = isFn(NS.DB.item) and NS.DB.item(it[1]) or nil
        o[#o + 1] = { id = it[1], n = tonumber(it[2]) or 1, name = (rec and rec.name) or ("item " .. tostring(it[1])) }
      end
      return o
    end
    local choices, fixed = itemsOf(rw.choices), itemsOf(rw.items)
    if #choices == 1 then table.insert(fixed, 1, choices[1]); choices = {} end
    if #choices > 0 then
      add({ kind = "line", text = "Choose one reward:" })
      add({ kind = "items", role = "choice", items = choices })
    end
    if #fixed > 0 then
      add({ kind = "line", text = "You will receive:" })
      add({ kind = "items", role = "fixed", items = fixed })
    end
    add({ kind = "line", text = (#choices > 0 or #fixed > 0) and "You will also receive:" or "You will receive:" })
    local gains = { kind = "gains" }
    if X.known(q) then gains.xp = X.num(X.full(q))
    else gains.xp = "XP not known" end
    if type(rw.money) == "number" and rw.money > 0 then gains.copper, gains.money = rw.money, M.money(rw.money) end
    for _, rr in ipairs(list(q.repReward)) do
      if isTable(rr) and rr[1] and tonumber(rr[2]) then
        local v = tonumber(rr[2])
        add({ kind = "line", rep = true, change = v, factionName = R.factionName(rr[1]), text = "Reputation: " .. (v >= 0 and "+" or "") .. v .. " " .. R.factionName(rr[1]) })
      end
    end
    add(gains)
    if q.reward == nil then add({ kind = "note", text = "Money and items: not read yet." }) end
  end

  if more ~= true then return out, info end

  -- ---- More details (same page, underneath)
  local function head(text, mark) return add({ kind = "head", text = text, more = true, rule = text == "Before this", mark = mark }) end
  local C = NS.Chains
  head("Before this")
  local okB, before = pcall(C.before, id, env)
  before = okB and isTable(before) and before or {}
  if opts.compactLinks then
    -- Chains.before/after return fresh lists. Keep each surviving alternative.
    for i = #before, 1, -1 do
      local s = before[i]
      if s.any then
        for j = #s.any, 1, -1 do if not visible(s.any[j].id) then table.remove(s.any, j) end end
        if #s.any == 0 then table.remove(before, i) end
      elseif not visible(s.id) then table.remove(before, i) end
    end
    for i = #(before.cuts or {}), 1, -1 do
      local cut = before.cuts[i]
      if not visible(cut.from) or not visible(cut.to) then table.remove(before.cuts, i) end
    end
  end
  if #before == 0 then add({ kind = "line", more = true, tone = "dim", text = "Nothing" }) end
  local lists = isTable(opts.lists) and opts.lists or {}
  -- a list of two or more quests: its label is the block before it, then one item per quest (CHAIN2)
  local function items(ids, key, indent)
    for _, b in ipairs(Box.questItems(ids, env, { key = key, here = id, indent = indent, more = true,
        all = lists[key] == true })) do
      add(b)
    end
  end
  for i, s in ipairs(before) do
    if s.any and #s.any >= 2 then
      add({ kind = "line", more = true, text = i .. ". One of these " .. #s.any .. " quests", list = "before:" .. i })
      items(s.any, "before:" .. i, 1)
    elseif s.any then
      local a = s.any[1] or {}
      add({ kind = "line", more = true, quest = a.id, text = i .. ". " .. tagged(a.id, env) .. " ("
        .. (R.STATE_TEXT[a.state] or tostring(a.state)) .. ")", tone = a.state == "done" and "dim" or nil })
    else
      add({ kind = "line", more = true, quest = s.id, text = i .. ". " .. tagged(s.id, env) .. " ("
        .. (R.STATE_TEXT[s.state] or tostring(s.state)) .. ")", tone = s.state == "done" and "dim" or nil })
    end
  end
  for ci, c in ipairs(before.cuts or {}) do
    if c.from ~= c.to then
      add({ kind = "line", more = true, tone = "warn", text = "The quests loop between these two: one link was cut", list = "cut:" .. ci })
      items({ c.from, c.to }, "cut:" .. ci, 1)
    else
      add({ kind = "line", more = true, tone = "warn", quest = c.from,
        text = "The quests loop between " .. tagged(c.from, env) .. " and " .. tagged(c.to, env) .. ": one link was cut" })
    end
  end
  head("Opens")
  local okA, after = pcall(C.after, id, env.side)
  after = okA and isTable(after) and after or {}
  for i = #after, 1, -1 do if not visible(after[i]) then table.remove(after, i) end end
  if #after == 0 then add({ kind = "line", more = true, tone = "dim", text = "Nothing recorded" }) end
  if #after >= 2 then items(after, "opens", 0)
  else
    for _, a in ipairs(after) do add({ kind = "line", more = true, text = tagged(a, env), quest = a }) end
  end

  head("Requirements")
  local notes, anyReq = {}, false
  local reasons = {}
  for _, r in ipairs(list(info.reasons)) do if visibleReason(r) then reasons[#reasons + 1] = r end end
  -- "Choice: not with X" for several X: one note with a label and the quests as items
  local choices = {}
  for _, r in ipairs(reasons) do
    if r.kind == "exclusive" and r.ok ~= false and type(r.quest) == "number" then choices[#choices + 1] = r.quest end
  end
  for ri, r in ipairs(reasons) do
    local text = tagText(r.text, reasonIds(r), env)
    local many = #list(r.quests) >= 2 and Box.listLabel(text, r.quests, env) or nil
    if Box.NOTE_KINDS[r.kind] and r.ok ~= false then
      if r.kind == "exclusive" and #choices >= 2 then
        if r.quest == choices[1] then
          notes[#notes + 1] = { kind = "note", more = true, text = "Choice: not with any of these " .. #choices .. " quests",
            reason = r.kind, list = "choice" }
          notes[#notes + 1] = { ids = choices, key = "choice" }
        end
      else
        notes[#notes + 1] = { kind = "note", more = true, text = text, quest = r.quest,
          tone = (r.kind == "breadcrumb") and "warn" or nil, reason = r.kind }
      end
    else
      anyReq = true
      local word, mark
      if r.ok == true then word, mark = "Met", "check"
      elseif r.ok == false and not r.soft then word, mark = "Not met", "cross"
      elseif r.soft then word, mark = "Not judged", "unknown"
      else word, mark = "Not known", "unknown" end
      if many then
        add({ kind = "check", more = true, text = many, ok = r.ok, word = word, mark = mark, reason = r.kind, list = "req:" .. ri })
        items(r.quests, "req:" .. ri, 1)
      else
        add({ kind = "check", more = true, text = text, ok = r.ok, word = word, mark = mark, quest = r.quest, reason = r.kind })
      end
    end
  end
  if not anyReq then add({ kind = "check", more = true, text = "None recorded", ok = true, word = "Met", mark = "check" }) end
  if #notes > 0 then
    head("Keep in mind")
    for _, b in ipairs(notes) do
      if b.ids then items(b.ids, b.key, 1) else add(b) end
    end
  end
  head("XP by your level")
  local br = X.brackets(q)
  if br then
    for _, b in ipairs(br) do
      local you = type(env.level) == "number" and env.level >= b[1] and env.level <= b[2]
      add({ kind = "pair", more = true, left = (b[1] == b[2] and ("Level " .. b[1]) or ("Levels " .. b[1] .. " to " .. b[2]))
        .. (you and " (you)" or ""), xp = true, right = X.num(b[3]), you = you or false })
    end
  else
    add({ kind = "line", more = true, tone = "dim",
      text = (type(q.level) == "number" and q.level < 0) and "Scales with your level: not known" or "XP not known" })
  end
  -- Show the chance separately from the dropper's name.
  local found = {}
  for _, r in ipairs(by["Objectives"] or {}) do
    if r.kind == "objective" and r.objective == nil and q.text and r.text == q.text then
      -- the objective text: already the box's first paragraph
    elseif r.kind == "tsource" then
      local c = r.chance and M.chanceText(r.chance) or nil
      found[#found + 1] = { kind = "pair", more = true, indent = 1, left = trim(r.who or r.text), right = c or "", chance = r.chance }
    elseif r.kind == "tmore" then
      found[#found + 1] = { kind = "line", more = true, indent = 1, tone = "dim",
        text = trim(r.text):gsub("^%+ ", ""):gsub(" %(click to show%)$", "") .. " (not listed here)" }
    else
      local lead = #(tostring(r.text):match("^( *)") or "")
      local text = trim(r.text)
      if r.quest then text = tagText(text, { r.quest }, env) end
      found[#found + 1] = { kind = "line", more = true, indent = floor(lead / 2), text = text,
        tone = (lead > 0 or r.kind ~= "objective") and "dim" or nil, quest = r.quest }
    end
  end
  if #found > 0 then
    head("Where to find")
    for _, b in ipairs(found) do add(b) end
  end
  head("Labels")
  local labels
  for _, r in ipairs(by.top) do if r.kind == "labels" then labels = r.text end end
  add({ kind = "line", more = true, text = labels or "None", tone = labels == nil and "dim" or nil })
  return out, info
end
