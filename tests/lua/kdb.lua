-- tests/lua/kdb.lua: the shared data addon (Kobold DB) for Candle's Lua tests (2026-11-17, Kobold DB step 1).
-- Candle's data is no longer in KoboldsCandle/: the game loads the folders KoboldDB and KoboldDB_Quests first
-- (the .toc's `## Dependencies:` line), and DB.lua reads the global table `KoboldDB` they make.
--
--   local kdb = dofile(<tests/lua>/kdb.lua)
--   kdb.dir                 the kobold-db folder: the environment variable KOBOLD_DB, else ../kobold-db beside this repo
--   kdb.load([fresh])       load KoboldDB, then KoboldDB_Quests, each .toc's files in order, as the game would; the
--                           second call reuses what is loaded unless `fresh`. Returns true, or false and why.
--   kdb.ensure(tocPath)     load the folders named by that .toc's `## Dependencies:` line (once; see kdb.load)
--   kdb.MOVED[name]         the data files Candle had before the move (DataQuests.lua ... DataChains.lua)
--   kdb.exists()            true when both folders are there

local kdb = {}

local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local env = os.getenv("KOBOLD_DB")
kdb.dir = (env and env ~= "") and env:gsub("[/\\]$", "") or (here .. "../../../kobold-db")
kdb.PARTS = { "KoboldDB", "KoboldDB_Quests" }
-- loaded after them when the folder is there (the addon's `## OptionalDeps:`): the map part, since P2-030.
-- kdb.noMaps = true before kdb.load(true) leaves it out (a player who has not installed it)
kdb.OPTIONAL = { "KoboldDB_Maps" }
kdb.MOVED = { ["DataQuests.lua"] = true, ["DataNpcs.lua"] = true, ["DataObjects.lua"] = true, ["DataItems.lua"] = true,
  ["DataZones.lua"] = true, ["DataMaps.lua"] = true, ["DataChains.lua"] = true }

local function tocFiles(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local files, deps = {}, {}
  for line in f:lines() do
    line = line:gsub("\r", "")
    local d = line:match("^##%s*Dependencies:%s*(.-)%s*$") or line:match("^##%s*RequiredDeps:%s*(.-)%s*$")
    if d then for name in d:gmatch("[^,%s]+") do deps[#deps + 1] = name end end
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
  return files, deps
end
kdb.tocFiles = tocFiles

function kdb.exists()
  for _, part in ipairs(kdb.PARTS) do
    local f = io.open(kdb.dir .. "/" .. part .. "/" .. part .. ".toc", "r")
    if not f then return false end
    f:close()
  end
  return true
end

local loaded   -- the KoboldDB table this helper made last
local function loadPart(part)
  local files = tocFiles(kdb.dir .. "/" .. part .. "/" .. part .. ".toc")
  if not files then return false, "no " .. part .. ".toc in " .. kdb.dir .. " (set KOBOLD_DB)" end
  for _, name in ipairs(files) do
    local chunk, err = loadfile(kdb.dir .. "/" .. part .. "/" .. name)
    if not chunk then return false, part .. "/" .. name .. ": " .. tostring(err) end
    local ok, e = pcall(chunk, part, {})
    if not ok then return false, part .. "/" .. name .. ": " .. tostring(e) end
  end
  return true
end

function kdb.load(fresh)
  if not fresh and loaded ~= nil and _G.KoboldDB == loaded then return true end
  _G.KoboldDB = nil
  for _, part in ipairs(kdb.PARTS) do
    local ok, why = loadPart(part)
    if not ok then loaded = nil return false, why end
  end
  for _, part in ipairs(kdb.noMaps and {} or kdb.OPTIONAL) do
    local f = io.open(kdb.dir .. "/" .. part .. "/" .. part .. ".toc", "r")
    if f then
      f:close()
      local ok, why = loadPart(part)
      if not ok then loaded = nil return false, why end
    end
  end
  loaded = _G.KoboldDB
  return true
end

-- kdb.part(name): load one more part folder (e.g. "KoboldDB_Compendium", which Candle carries but a player may not
-- have installed yet) into the KoboldDB kdb.load made, by its .toc. true, or false and why. kdb.load(true) drops it.
function kdb.part(name)
  if _G.KoboldDB == nil then return false, "kdb.load() first" end
  return loadPart(name)
end

---Load what the addon's .toc names as dependencies (only the Kobold DB folders are known here).
function kdb.ensure(tocPath)
  local _, deps = tocFiles(tocPath)
  if not deps or #deps == 0 then return true end
  return kdb.load()
end

return kdb
