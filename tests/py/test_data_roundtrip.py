#!/usr/bin/env python3
# needs: kobold-db
"""Every record DB.lua decodes equals its record in what Kobold DB ships today (PLAN.md M0 tests).

    python tests/py/test_data_roundtrip.py

Since Kobold DB step 1 (2026-11-17) the data is in the data addon (KoboldDB + KoboldDB_Quests, in the folder
$KOBOLD_DB, else ../kobold-db beside this repo) and DB.lua is a thin layer over it. This test loads the two folders
as the game would (each .toc in order), then DB.lua, dumps every decoded record (both faction views) as JSON and
compares with the workshop's own list of what ships, <kobold-db>/out/quests/shipped.json (owner, 2026-11-22,
P3-018-D2; until then the frozen copy tools/out/shipped.json from before the move, which went stale with every
data change; $CANDLE_SHIPPED names another file). It also checks the map reveal table and the named chains DB.lua hands on
(NS.DataMaps, NS.DataChains) against the workshop's staged Candle-format files when they exist, faction names,
and the shipped hub names. The meta's build day is compared only when the snapshot is from the same day.
"""
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ADDON = os.path.join(ROOT, "KoboldsCandle")
KDB = (os.environ.get("KOBOLD_DB") or os.path.join(os.path.dirname(ROOT), "kobold-db")).rstrip("/\\")
# Owner, 2026-11-22 (P3-018-D2): compare with what Kobold DB ships today, not with the frozen pre-move copy.
SHIPPED = os.environ.get("CANDLE_SHIPPED") or os.path.join(KDB, "out", "quests", "shipped.json")

LUA = r"""
local ADDON, KDB, STAGE = arg[1], arg[3], arg[4]
KoboldDB = nil
for _, part in ipairs({ "KoboldDB", "KoboldDB_Quests" }) do      -- as the game loads the dependencies: each .toc in order
  for line in io.lines(KDB .. "/" .. part .. "/" .. part .. ".toc") do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then assert(loadfile(KDB .. "/" .. part .. "/" .. line))(part, {}) end
  end
end
KoboldsCandleNS = {}
dofile(ADDON .. "/DB.lua")
local DB = KoboldsCandleNS.DB
local NS = KoboldsCandleNS
local function esc(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return "\\n" end
    return string.format("\\u%04x", c:byte())
  end) .. '"'
end
local function enc(v, b)
  local t = type(v)
  if v == nil then b[#b + 1] = "null"
  elseif t == "boolean" then b[#b + 1] = tostring(v)
  elseif t == "number" then
    if v == math.floor(v) and math.abs(v) < 2^53 then b[#b + 1] = string.format("%d", v)
    else b[#b + 1] = string.format("%.17g", v) end
  elseif t == "string" then b[#b + 1] = esc(v)
  else
    local n, max, allInt = 0, 0, true
    for k in pairs(v) do
      n = n + 1
      if type(k) == "number" and k >= 1 and k == math.floor(k) then if k > max then max = k end else allInt = false end
    end
    if allInt and max == n then
      b[#b + 1] = "["
      for i = 1, n do if i > 1 then b[#b + 1] = "," end enc(v[i], b) end
      b[#b + 1] = "]"
    else
      b[#b + 1] = "{"
      local first = true
      for k, x in pairs(v) do
        if not first then b[#b + 1] = "," end
        first = false
        b[#b + 1] = esc(tostring(k)) b[#b + 1] = ":"
        enc(x, b)
      end
      b[#b + 1] = "}"
    end
  end
  return b
end
local out = io.open(arg[2], "wb")
local function emit(kind, side, id, rec) out:write(table.concat(enc({ kind, side, id, rec }, {})), "\n") end
for _, id in ipairs(DB.questIds()) do
  emit("quest", "A", id, DB.quest(id, "A"))
  emit("quest", "H", id, DB.quest(id, "H"))
end
local D = KoboldDB.raw.quests
for _, spec in ipairs({ { "npc", "npcs" }, { "object", "objects" }, { "item", "items" } }) do
  local ids = {}
  for id in pairs(D[spec[2]]) do ids[id] = true end
  for id in pairs(D[spec[2] .. "H"] or {}) do ids[id] = true end
  for id in pairs(ids) do
    emit(spec[1], "A", id, DB[spec[1]](id, "A"))
    emit(spec[1], "H", id, DB[spec[1]](id, "H"))
  end
end
for _, k in ipairs(DB.zones()) do emit("zone", "", k, DB.zone(k)) end
emit("zoneKeys", "", 0, DB.zones())
emit("cuts", "", 0, DB.cuts)
emit("meta", "", 0, DB.meta)
emit("source", "", 0, DB.source)
emit("factions", "", 0, DB.faction and { DB.faction(81), DB.faction(76), DB.faction(72) } or nil)
-- the hub names shipped: every point answers its own text (or one at the very same spot)
local hubs = KoboldDB.hubs()
local hubOk, hubN = 0, 0
for map, pts in pairs(hubs) do
  for _, p in ipairs(pts) do
    hubN = hubN + 1
    local got = DB.hubName(map, p[1], p[2])
    local same = got == p[3]
    if not same then for _, o in ipairs(pts) do if o[1] == p[1] and o[2] == p[2] and o[3] == got then same = true end end end
    if same then hubOk = hubOk + 1 end
  end
end
emit("hubs", "", 0, { hubOk, hubN })
-- NS.DataMaps / NS.DataChains: equal to what Candle's own files set (the workshop's staged Candle-format copies)
local function deepEq(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not deepEq(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local staged = {}
for _, name in ipairs({ "DataMaps", "DataChains" }) do
  local f = STAGE and loadfile(STAGE .. "/" .. name .. ".lua")
  if f then
    local saveNS = KoboldsCandleNS
    KoboldsCandleNS = {}
    f()
    staged[name] = KoboldsCandleNS
    KoboldsCandleNS = saveNS
  end
end
emit("maps", "", 0, staged.DataMaps and { deepEq(NS.DataMaps, staged.DataMaps.DataMaps), deepEq(NS.DataMapsMeta, staged.DataMaps.DataMapsMeta) } or "no staged file")
emit("chains", "", 0, staged.DataChains and { deepEq(NS.DataChains, staged.DataChains.DataChains) } or "no staged file")
out:close()
"""


def luajit():
    exe = os.environ.get("LUAJIT") or os.path.join(os.environ.get("LOCALAPPDATA", ""), "Programs", "LuaJIT", "bin", "luajit.exe")
    return exe if os.path.exists(exe) else "luajit"


def norm(v):
    """Lua cannot tell [] from {} nor keep a nil in a map: compare in one canonical form."""
    if isinstance(v, dict):
        d = {str(k): norm(x) for k, x in v.items() if x is not None}
        if d and all(k.isdigit() for k in d) and sorted(int(k) for k in d) == list(range(1, len(d) + 1)):
            return [d[str(i)] for i in range(1, len(d) + 1)]
        return d if d else []
    if isinstance(v, (list, tuple)):
        return [norm(x) for x in v]
    if isinstance(v, float) and v == int(v):
        return int(v)
    return v


def main():
    if not os.path.exists(SHIPPED):
        # Review fix 2026-11-24: the list lives in a git-ignored folder of the workshop. With the data addon there
        # and the list missing, this test (the one guard of the data layer) used to print "skipped" and pass
        # without checking anything. Now that is a failure; only "no workshop at all" is a skip.
        if os.path.exists(os.path.join(KDB, "KoboldDB_Quests", "KoboldDB_Quests.toc")):
            print("test_data_roundtrip: FAIL, the data addon is in %s but the list it is compared with is missing: %s"
                  " (run `python build.py` in kobold-db, or set CANDLE_SHIPPED)" % (KDB, SHIPPED))
            return 1
        print("test_data_roundtrip: skipped (no data addon in %s and no snapshot %s)" % (KDB, SHIPPED))
        return 0
    if not os.path.exists(os.path.join(KDB, "KoboldDB_Quests", "KoboldDB_Quests.toc")):
        print("test_data_roundtrip: FAIL, no data addon in %s (set KOBOLD_DB)" % KDB)
        return 1
    with open(SHIPPED, encoding="utf-8") as f:
        shipped = json.load(f)
    with tempfile.TemporaryDirectory() as tmp:
        script = os.path.join(tmp, "dump.lua")
        out = os.path.join(tmp, "decoded.jsonl")
        with open(script, "w", encoding="utf-8") as f:
            f.write(LUA)
        r = subprocess.run([luajit(), script, ADDON, out, KDB, os.path.join(KDB, "out", "quests", "candle")],
                           capture_output=True, text=True, encoding="utf-8")
        if r.returncode != 0:
            print("test_data_roundtrip: FAIL, LuaJIT:", r.stderr.strip()[:500])
            return 1
        decoded = []
        with open(out, encoding="utf-8") as f:
            for line in f:
                decoded.append(json.loads(line))
    checks, fails, shown = 0, 0, 0
    kinds = {"quest": "quests", "npc": "npcs", "object": "objects", "item": "items"}
    seen = {k: {"A": set(), "H": set()} for k in kinds}
    for kind, side, rid, rec in decoded:
        checks += 1
        if kind in kinds:
            want = shipped[kinds[kind]][side].get(str(rid))
            seen[kind][side].add(str(rid))
        elif kind == "zone":
            want = shipped["zones"].get(rid)
        elif kind == "zoneKeys":
            want = shipped["zoneKeys"]
        elif kind == "cuts":
            want = [{"from": c["from"], "to": c["to"], "1": c["from"], "2": c["to"]} for c in shipped["cuts"]]
        elif kind == "meta":
            want = dict(shipped["meta"])
            if isinstance(rec, dict) and rec.get("built") != want.get("built"):
                rec = dict(rec)
                print(f"  note: the data was built on {rec.get('built')}, the snapshot on {want.get('built')}: build day not compared")
                rec["built"] = want.get("built")
        elif kind == "source":
            want = "KoboldDB"
        elif kind == "factions":
            want = [shipped["factions"].get("81"), shipped["factions"].get("76"), shipped["factions"].get("72")]
        elif kind == "hubs":
            n = sum(len(v) for v in shipped.get("hubs", {}).values())
            want = [n, n]
        elif kind == "maps":
            want = [True, True] if rec != "no staged file" else rec
        else:
            want = [True] if rec != "no staged file" else rec
        if norm(rec) != norm(want):
            fails += 1
            if shown < 8:
                shown += 1
                a, b = norm(rec), norm(want)
                diff = sorted(k for k in set(a) | set(b) if a.get(k) != b.get(k)) if isinstance(a, dict) and isinstance(b, dict) else "value"
                print(f"  FAIL {kind} {side} {rid}: fields {diff}")
    # negative control: the comparison must notice a changed value
    for kind, side, rid, rec in decoded:
        if kind == "quest" and side == "A" and isinstance(rec, dict):
            changed = dict(rec)
            changed["level"] = (rec.get("level") or 0) + 1
            checks += 1
            if norm(changed) == norm(shipped["quests"]["A"][str(rid)]):
                fails += 1
                print("  FAIL negative control: a changed level compared equal")
            break
    for kind, name in kinds.items():
        for side in ("A", "H"):
            missing = set(shipped[name][side]) - seen[kind][side]
            checks += 1
            if missing:
                fails += 1
                print(f"  FAIL {kind} {side}: {len(missing)} shipped records never decoded, e.g. {sorted(missing)[:5]}")
    print(f"test_data_roundtrip: {checks} checks, {fails} failed")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
