-- The reader's markers in shipped quest text (ticket P2-046): Box.readerText(text, who) turns $N, $C, $R, $B and
-- $G a:b; into what the player should read; the quest page shows the result; the stored data, the search and the
-- saved file keep the marker. Then the quests that carry a marker in the REAL data today.
--   luajit tests/lua/readertext_test.lua KoboldsCandle
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local F = dofile(here .. "fixtures_logic.lua")
local realPrint = print
print = function() end

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function eq(got, want, name)
  return check(got == want, name .. " (got " .. string.format("%q", tostring(got)) .. ", wanted " .. string.format("%q", tostring(want)) .. ")")
end

local files = { "Rules", "Xp", "Labels", "Chains", "Model" }
for _, f in ipairs({ "Where", "Goals", "View" }) do
  local h = io.open(dir .. "/" .. f .. ".lua", "r")
  if h then h:close() files[#files + 1] = f end
end
files[#files + 1] = "Box"
local NS = F.load(dir, files)
local Box = NS.Box
local R = Box.readerText
check(type(R) == "function", "Box.readerText exists")

local WHO = { name = "Wickit", class = "Hunter", race = "Troll", sex = 2 }
local SHE = { name = "Wickit", class = "Hunter", race = "Troll", sex = 3 }

-- the name
eq(R("Return to me, $N.", WHO), "Return to me, Wickit.", "$N is the name")
eq(R("Well done, $n!", WHO), "Well done, Wickit!", "$n too")
eq(R("$N, $N and $N's friends", WHO), "Wickit, Wickit and Wickit's friends", "every one, and before 's")
eq(R("Go, $N.", { name = "Per%cent%1" }), "Go, Per%cent%1.", "a name with a percent sign is put in as it is")
-- class and race, as the client writes them and in lower case
eq(R("A $C of the $R people; a $c, a $r.", WHO), "A Hunter of the Troll people; a hunter, a troll.", "$C $R $c $r")
do
  -- a client whose lower() changes bytes above 127 (as one with a one-byte locale would): a name in another
  -- script must come through untouched
  local real = string.lower
  string.lower = function(s) return (real(s):gsub("[\128-\255]", "?")) end
  eq(R("a $c", { class = "\208\150\209\128\208\181\209\134" }), "a \208\150\209\128\208\181\209\134", "a class name outside ASCII is not lower-cased by bytes")
  eq(R("a $r", { race = "Troll" }), "a troll", "an ASCII name still is")
  string.lower = real
end
-- a line break
eq(R("One.$B$BTwo.$bThree.", WHO), "One.\n\nTwo.\nThree.", "$B and $b are line breaks")
-- the word that depends on the character's sex
eq(R("Thank you, $G lad:lass;.", WHO), "Thank you, lad.", "$G: the first form for a male character")
eq(R("Thank you, $G lad:lass;.", SHE), "Thank you, lass.", "$G: the second form for a female character")
eq(R("Thank you, $glad:lass;.", SHE), "Thank you, lass.", "$g, no space after it")
eq(R("Thank you, $G lad : lass ;.", SHE), "Thank you, lass.", "$G: spaces around the forms are not kept")
eq(R("Thank you, $G lad:lass;.", { name = "Wickit" }), "Thank you, lad.", "$G: the first form when the sex is not known")
eq(R("Thank you, $G lad:lass;.", { name = "Wickit", sex = 1 }), "Thank you, lad.", "$G: the first form for an answer that is neither")
eq(R("$G Brother:Sister; $N, hear me.", SHE), "Sister Wickit, hear me.", "$G and $N together")
eq(R("Is it $G him:her; or $G his:hers;?", WHO), "Is it him or his?", "two $G in one text")
eq(R("A $G broken form", WHO), "A $G broken form", "$G without its forms is left as it is")
-- unknown markers stay
eq(R("Costs $1oa and $T and $5.", WHO), "Costs $1oa and $T and $5.", "markers Candle does not know are left as they are")
eq(R("It costs 5$ here", WHO), "It costs 5$ here", "a lone $ is left")
eq(R("No markers at all.", WHO), "No markers at all.", "a text without markers is the same text")
-- nothing known about the reader: the class and race markers stay; the name leaves with its comma where the
-- sentence still reads, and stays where it would not
eq(R("Find them, then return to me, $N.", nil), "Find them, then return to me.", "no name: \", $N\" is dropped with its comma")
eq(R("Good luck, $N; it is a big world.", {}), "Good luck; it is a big world.", "no name: before a semicolon")
eq(R("And $N, remember his words.", {}), "And remember his words.", "no name: \"$N, \" is dropped with its comma")
eq(R("$N, you must hurry.", {}), "You must hurry.", "no name: at the start, the next word gets its capital")
eq(R("Wait.\n\n$N, you must hurry.", {}), "Wait.\n\nYou must hurry.", "no name: at the start of a paragraph")
eq(R("He said. $N, you must hurry.", {}), "He said. You must hurry.", "no name: at the start of a sentence")
eq(R("Tell $N to come.", {}), "Tell $N to come.", "no name: in the middle of a sentence the marker stays")
eq(R("It is $N's.", { name = "" }), "It is $N's.", "an empty name is no name")
eq(R("A brave $C of the $R.", {}), "A brave $C of the $R.", "no class, no race: the markers stay")
eq(R("A brave $c.", { name = "Wickit" }), "A brave $c.", "the name known, the class not: only the class marker stays")
check(not R("Return to me, $N.", {}):find("adventurer", 1, true), "nothing is invented in the name's place")
-- no env at all (a paint before the character is known)
do
  local okR, who = pcall(Box.reader, nil)
  check(okR and who == nil, "no env: no reader, no error (" .. tostring(who) .. ")")
  eq(R("Tell $N to come.", who), "Tell $N to come.", "no env: the text still comes back")
  local w = Box.reader({ name = "Wickit", className = "Hunter", raceName = "Troll", sex = 3 })
  check(w.name == "Wickit" and w.class == "Hunter" and w.race == "Troll" and w.sex == 3, "the reader is read from the env")
end
-- not a text
check(R(nil, WHO) == nil and R(12, WHO) == 12, "what is not a text comes back as it is")
check(select("#", R("a $N", WHO)) == 1, "one value comes back (not gsub's count)")

---------------------------------------------------------------------------------------------------------------
-- the quest page shows it; the data keeps the marker
---------------------------------------------------------------------------------------------------------------
do
  local DB = F.makeDB()
  F.extend(DB, {
    [960] = { name = "Marked", level = 9, minLevel = 6, text = "Find them, then return to me, $N.$BBe quick, $c." },
    [961] = { name = "Plain", level = 9, minLevel = 6, text = "Bring the thing." },
  })
  NS.DB = DB
  NS.Model.clearCache()
  local env = F.env({ name = "Wickit", className = "Hunter", raceName = "Troll", sex = 2 })
  local function para(id, e)
    local blocks = Box.boxBlocks(id, e, false)
    for i, b in ipairs(blocks) do
      if b.kind == "head" and b.text == "Objective" then return blocks[i + 1] and blocks[i + 1].text, blocks end
    end
  end
  local text, blocks = para(960, env)
  eq(text, "Find them, then return to me, Wickit.\nBe quick, hunter.", "the quest page's objective is filled in")
  local twice = 0
  for _, b in ipairs(blocks) do
    if type(b.text) == "string" and (b.text:find("return to me", 1, true)) then twice = twice + 1 end
    check(not (type(b.text) == "string" and b.text:find("$N", 1, true)), "no block of the page shows $N (" .. tostring(b.kind) .. ")")
  end
  eq(twice, 1, "the objective text is on the page once, not again under Objectives")
  eq(DB.quest(960, "H").text, "Find them, then return to me, $N.$BBe quick, $c.", "the stored text keeps its markers")
  eq(para(961, env), "Bring the thing.", "a text without markers is shown as it is")
  eq(para(960, F.env()), "Find them, then return to me.\nBe quick, $c.", "nothing known about the reader: the page still reads")
  -- a description from the data (later stages ship them raw) is filled in too
  local q = DB.quest(960, "H")
  q.desc = "Greetings, $R.$B$BThe $C's work is never done, $N."
  local pb = Box.pageBlocks(960, env, q)
  local desc
  for _, b in ipairs(pb) do if b.desc then desc = b.text end end
  eq(desc, "Greetings, Troll.\n\nThe Hunter's work is never done, Wickit.", "a shipped description is filled in")
  q.desc = nil
  -- the game's own text of a held quest is shown as the game gave it
  local held = F.env({ name = "Wickit", log = { [960] = "active" }, questText = function() return "The game's own words, $5 and all." end })
  for _, b in ipairs(Box.pageBlocks(960, held, q)) do
    if b.desc then eq(b.text, "The game's own words, $5 and all.", "the game's own description is not touched") end
  end
  -- only the quest box fills markers in: the search, the tooltip index and the collectors read the stored text
  for _, name in ipairs({ "Query", "SearchView", "TipIndex", "Collect", "Mine", "DB", "Model" }) do
    local h = io.open(dir .. "/" .. name .. ".lua", "r")
    local src = h and h:read("*a") or ""
    if h then h:close() end
    check(src ~= "" and not src:find("readerText", 1, true), name .. ".lua does not fill markers in")
  end
end

---------------------------------------------------------------------------------------------------------------
-- the real data: which quests carry a marker today, and that each reads with the name on the page
---------------------------------------------------------------------------------------------------------------
do
  local client = dofile(here .. "client.lua")
  local list = {}
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then list[#list + 1] = line end
  end
  f:close()
  client.install()
  local loaded, err = pcall(client.load, dir, list)
  check(loaded, "real: every file loads: " .. tostring(err))
  client.login()
  local N = KoboldsCandleNS
  local env = N.Box.env()
  local me = UnitName("player")
  check(env.name == me and type(env.className) == "string" and type(env.raceName) == "string",
    "real: the env carries the reader's name, class and race as the client writes them ("
    .. tostring(env.name) .. ", " .. tostring(env.className) .. ", " .. tostring(env.raceName) .. ")")
  local marked, shown, names = 0, 0, {}
  for _, side in ipairs({ "A", "H" }) do
    for _, id in ipairs(N.DB.questIds(side)) do
      local q = N.DB.quest(id, side)
      if q and type(q.text) == "string" and q.text:find("%$[NnCcRrBbGg]") and not names[id] then
        marked = marked + 1
        names[id] = q.name
        local e = {}
        for k, v in pairs(env) do e[k] = v end
        e.side = side
        local okB, blocks = pcall(N.Box.boxBlocks, id, e, false)
        local good = okB and type(blocks) == "table"
        local hasName = false
        if good then
          for _, b in ipairs(blocks) do
            if type(b.text) == "string" then
              if b.text:find("%$[NnCcRrBbGg]") then good = false end
              if b.text:find(me, 1, true) then hasName = true end
            end
          end
        end
        if q.text:find("%$[Nn]") and not hasName then good = false end
        check(good, "real: quest " .. id .. " (" .. tostring(q.name) .. ") reads with the name and without a marker")
        if good then shown = shown + 1 end
        check(N.DB.quest(id, side).text:find("%$[NnCcRrBbGg]") ~= nil, "real: quest " .. id .. " keeps its marker in the data")
      end
    end
  end
  local ids = {}
  for id in pairs(names) do ids[#ids + 1] = id end
  table.sort(ids)
  local out = {}
  for _, id in ipairs(ids) do out[#out + 1] = id .. " " .. names[id] end
  realPrint("  quests with a reader's marker in the data today: " .. marked .. " (" .. table.concat(out, "; ") .. ")")
  check(marked == shown, "real: every marked quest is shown filled in (" .. shown .. " of " .. marked .. ")")
  -- nothing of the reader is written into the saved table by showing them
  local function holds(v, text, depth)
    if type(v) == "string" then return v:find(text, 1, true) ~= nil end
    if type(v) ~= "table" or (depth or 0) > 8 then return false end
    for k, x in pairs(v) do if holds(k, text, (depth or 0) + 1) or holds(x, text, (depth or 0) + 1) then return true end end
    return false
  end
  local saved = KoboldsCandleDB or {}
  local inCollect = holds(saved.collect or {}, me)
  check(not inCollect, "real: showing the quests wrote the reader's name nowhere under collect")
end

io.stdout:write(string.format("readertext_test: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
