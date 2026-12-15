-- Every "no data yet" the Compendium still shows (ticket M1-050; docs/work/kobolds-compendium/research/no-data-yet.md).
-- Runs every page kind off-game over a sample of ids with the real shipped Kobold DB parts (all of them), each page's
-- slices pumped to the end and every tab opened, and lists each place a page says "no data yet": the page kind, the
-- block (section title, fact label, info box row, list column) and how many of the sample pages said it there.
-- Not a test (it judges nothing): a tool to find them by running the pages, not by reading code.
--   luajit tools/nodata_sweep.lua KoboldsCandle > out.tsv
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = "tests/lua/"
local client = dofile(here .. "client.lua")
local out = function(s) io.stdout:write(s, "\n") end
local err = function(s) io.stderr:write(s, "\n") end

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
local kdb = client.kdb
local function loadPart(part)
  local list = kdb.tocFiles(kdb.dir .. "/" .. part .. "/" .. part .. ".toc")
  if not list then return false end
  for _, name in ipairs(list) do
    local chunk = loadfile(kdb.dir .. "/" .. part .. "/" .. name)
    if chunk then pcall(chunk, part, {}) end
  end
  return true
end
local S = client.defaultState()
S.player.side = "Horde"
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
assert(kdb.load(true))
for _, p in ipairs({ "KoboldDB_Items", "KoboldDB_World", "KoboldDB_Crafts", "KoboldDB_Text", "KoboldDB_Compendium" }) do
  if not loadPart(p) then err("no part " .. p) end
end
assert(pcall(client.load, dir, files))
client.login()
local NS = KoboldsCandleNS
local W = NS.Wiki

local ND = "no data yet"
local found = {}          -- [kind .. "\t" .. where] = { n, ids = { } }
local pages = {}          -- [kind] = pages swept
local function note(kind, where, id)
  local k = kind .. "\t" .. where
  local f = found[k]
  if not f then f = { n = 0, ids = {} } found[k] = f end
  f.n = f.n + 1
  if #f.ids < 4 then f.ids[#f.ids + 1] = tostring(id) end
end
local function says(v)
  if v == nil or v == "" then return true end
  return type(v) == "string" and v:find(ND, 1, true) ~= nil
end
local function strip(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function sweepModel(kind, id, m, tabName)
  local pre = tabName and ("[" .. tabName .. "] ") or ""
  if not m then note(kind, "(no page)", id) return end
  for _, line in ipairs(m.facts or {}) do
    for _, f in ipairs(line) do if says(f.value) then note(kind, pre .. "fact: " .. strip(f.label), id) end end
  end
  for _, s in ipairs(m.sections or {}) do
    local title = pre .. "block: " .. strip(s.title or ("(" .. s.kind .. ")"))
    if s.kind == "empty" then note(kind, title, id)
    elseif s.kind == "text" and says(s.text) then note(kind, title, id)
    elseif s.kind == "facts" then
      for _, line in ipairs(s.facts or {}) do
        for _, f in ipairs(line) do if says(f.value) then note(kind, title .. " / " .. strip(f.label), id) end end
      end
    elseif s.kind == "list" then
      if #(s.rows or {}) == 0 and s.empty and says(s.empty) then note(kind, title .. " (empty list)", id) end
      local cols = s.columns or {}
      local seen = {}
      for i, r in ipairs(s.rows or {}) do
        if i > 40 then break end
        for _, c in ipairs(cols) do
          if type(c.text) == "function" and not seen[c.key] then
            local ok, t = pcall(c.text, r)
            if ok and type(t) == "string" and t:find(ND, 1, true) then
              seen[c.key] = true
              note(kind, title .. " / column " .. strip(c.title or c.key), id)
            end
          end
        end
      end
    elseif s.kind == "doors" then
      for _, d in ipairs(s.doors or {}) do if d.nodata then note(kind, title .. " / door " .. d.title, id) end end
    end
    if s.note and says(s.note) and s.note:find(ND, 1, true) then note(kind, title .. " (note)", id) end
  end
  local box = m.infobox
  if box then
    for _, g in ipairs(box.groups or {}) do
      for _, f in ipairs(g.rows or {}) do
        if says(f.value) then note(kind, pre .. "info box: " .. strip(g.title or "") .. " / " .. strip(f.label), id) end
      end
    end
  end
  if m.sub and m.sub:find(ND, 1, true) then note(kind, pre .. "sub line", id) end
  if m.lead and m.lead:find(ND, 1, true) then note(kind, pre .. "lead", id) end
end

-- a page's slices are handed over while it is built (Wiki.wait inside the model's build): build, pump them all, build
-- again (several rounds: a page may hand over new work as it fills)
local function pump()
  for _ = 1, 6 do
    W.model()
    if not W.work() then break end
    for _ = 1, 50000 do
      if not W.work() then break end
      W.stepWork()
    end
    W.refresh()
  end
end
local function sweep(kind, id, variant)
  W.reset()
  local ok, res = pcall(W.open, kind, id, variant)
  if not ok or res == false then err("cannot open " .. kind .. " " .. tostring(id) .. ": " .. tostring(res)) return end
  pump()
  local m = W.model()
  pages[kind] = (pages[kind] or 0) + 1
  sweepModel(kind, id, m)
  for _, t in ipairs(m and m.tabs or {}) do
    if not t.cur then
      W.setTab(t.key)
      pump()
      sweepModel(kind, id, W.model(), t.label)
    end
  end
end

-- the sample: a few of each kind, the ones the pictures and tests use, and some picked from each landing's own list
local SAMPLE = {
  creature = { 4494, 12943, 3715, 1853, 10184, 3057, 6109, 2748, 7023, 3297, 11583, 8929 },
  item = { 14047, 14152, 4632, 2589, 19019, 6948, 2901, 13446, 17771, 4306, 12360, 2449 },
  quest = { 8181, 7463, 5, 783, 4641, 5726, 2382, 1, 7, 8, 6, 9 },
  place = { 1429, 1412, 1422, 1453, 1454, 1637, 1413, 1440, 1446, 1425 },
  faction = { 529, 76, 169, 15, 609, 59, 270, 576, 730, 510 },
  class = { 1, 2, 3, 4, 5, 7, 8, 9, 11 },
  race = { 1, 2, 3, 4, 5, 6, 7, 8 },
  profession = { 171, 164, 333, 202, 182, 165, 186, 393, 197, 185, 129, 356 },
}
local landings = { "quests", "creatures", "items", "places", "profs", "classes", "dungeons", "rep", "pvp", "home",
  "questProgress" }
for _, k in ipairs(landings) do if W.registered(k) then sweep(k, 0) end end
for kind, ids in pairs(SAMPLE) do for _, id in ipairs(ids) do sweep(kind, id) end end
-- dungeons, raids and battlegrounds: from the sections' own lists
local DG = NS.WikiDungeon
local I = DG and DG.instances() or { list = {} }
for i, d in ipairs(I.list or {}) do if i <= 10 or d.kind == "raid" then sweep("dungeon", d.key) end end
for _, b in ipairs(NS.WikiPvpData.list() or {}) do sweep("battleground", b.id) end
-- a boss page or two (the dungeon's first bosses) when the dungeon section opens them as creatures: covered by creature
-- towns
for _, t in ipairs({ { 1429, "Goldshire" }, { 1412, "Bloodhoof Village" }, { 1411, "Razor Hill" } }) do sweep("place", t[1], t[2]) end

local keys = {}
for k in pairs(found) do keys[#keys + 1] = k end
table.sort(keys)
out("kind\twhere\tpages\tof\tids")
for _, k in ipairs(keys) do
  local kind = k:match("^([^\t]+)")
  out(k .. "\t" .. found[k].n .. "\t" .. tostring(pages[kind]) .. "\t" .. table.concat(found[k].ids, ","))
end
err(string.format("%d places over %d page kinds", #keys, (function() local n = 0 for _ in pairs(pages) do n = n + 1 end return n end)()))
