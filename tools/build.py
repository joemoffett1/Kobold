#!/usr/bin/env python3
"""Run Kobold's Candle's tests (PLAN.md M0 step 7) and check that its data addon is there.

    python tools/build.py            find the data addon and print what it is (built, counts)
    python tools/build.py --test     the same, then every test
    python tools/build.py --test --no-build    only the tests (kept for the agents' habit; there is no build here)

Since 2026-11-17 (Kobold DB step 1) Candle has no data build of its own. The data is in the shared database addon:
the folders KoboldDB and KoboldDB_Quests, built by the kobold-db workshop (`python build.py` there; it also holds
the dump, Wowhead's facts, the game's collected readings, chain names and the map reveal table, and their tests).
Candle's .toc names both folders as dependencies. Where the workshop is: the environment variable KOBOLD_DB, else
../kobold-db beside this repo. The tests are run with
KOBOLD_DB set to that folder, so every Lua test that loads the data finds it.

Tests are discovered, never listed here: tests/lua/*_test.lua and *_mock.lua run with LuaJIT and take the addon
folder as their first argument; tests/py/test_*.py run with plain python. Each prints one summary line and exits
non-zero on a failure. A test whose first five lines say `needs: kobold-db` (or the old `needs: sources`) is
skipped by name when the data addon is not found.
"""
import glob
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.path.join(ROOT, "tools")
ADDON = os.path.join(ROOT, "KoboldsCandle")
KOBOLD_DB = os.path.abspath(os.environ.get("KOBOLD_DB") or os.path.join(os.path.dirname(ROOT), "kobold-db"))
PARTS = ("KoboldDB", "KoboldDB_Quests")


def luajit():
    exe = os.environ.get("LUAJIT") or os.path.join(os.environ.get("LOCALAPPDATA", ""), "Programs", "LuaJIT", "bin",
                                                   "luajit.exe")
    return exe if os.path.exists(exe) else "luajit"


def run(cmd, cwd=ROOT, env=None):
    t0 = time.time()
    r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, encoding="utf-8", errors="replace", env=env)
    out = (r.stdout or "") + (r.stderr or "")
    return r.returncode, out, time.time() - t0


def have_data():
    return all(os.path.exists(os.path.join(KOBOLD_DB, p, p + ".toc")) for p in PARTS)


def describe():
    """One line per folder: its files' size; and the quest data's stamp read from its meta string."""
    import re
    total = 0
    for p in PARTS:
        files = sorted(glob.glob(os.path.join(KOBOLD_DB, p, "*.lua")))
        n = sum(os.path.getsize(f) for f in files)
        total += n
        print(f"    {p}: {len(files)} files, {n:,} bytes")
    zq = os.path.join(KOBOLD_DB, "KoboldDB_Quests", "DataQuestZones.lua")
    if os.path.exists(zq):
        with open(zq, encoding="utf-8") as f:
            head = f.read(400)
        m = re.search(r"^-- (QuestieDB .*)$", head, re.M)
        if m:
            print("    quest data: " + m.group(1))
    return total


def needs_sources(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        head = [next(f, "") for _ in range(5)]
    return any("needs: sources" in line or "needs: kobold-db" in line for line in head)


def tests(src_ok):
    found = sorted(glob.glob(os.path.join(ROOT, "tests", "lua", "*_test.lua")) +
                   glob.glob(os.path.join(ROOT, "tests", "lua", "*_mock.lua"))) + \
        sorted(glob.glob(os.path.join(ROOT, "tests", "py", "test_*.py")))
    passed, failed, skipped = [], [], []
    for path in found:
        rel = os.path.relpath(path, ROOT).replace("\\", "/")
        if not src_ok and needs_sources(path):
            skipped.append(rel)
            print(f"  SKIP {rel} (needs the data addon in {KOBOLD_DB})")
            continue
        cmd = [luajit(), rel, "KoboldsCandle"] if path.endswith(".lua") else [sys.executable, rel]
        code, out, secs = run(cmd, env=dict(os.environ, KOBOLD_DB=KOBOLD_DB))
        lines = [l for l in out.strip().splitlines() if l.strip()]
        summary = lines[-1] if lines else ""
        if code == 0:
            passed.append(rel)
            print(f"  ok   {rel} ({secs:.1f} s): {summary}")
        else:
            failed.append(rel)
            print(f"  FAIL {rel} ({secs:.1f} s)")
            # the failing checks' own lines first (they may sit far above the tail), then the tail
            fails = [l for l in lines[:-25] if l.lstrip().startswith("FAIL")]
            for line in fails[:20] + lines[-25:]:
                print("       " + line)
    print(f"tests: {len(passed)} passed, {len(failed)} failed, {len(skipped)} skipped"
          + (": " + ", ".join(skipped) if skipped else ""))
    return not failed


def main():
    args = sys.argv[1:]
    do_test = "--test" in args
    src_ok = have_data()
    print("[data] " + ("found in " if src_ok else "NOT found in ") + KOBOLD_DB)
    if src_ok:
        describe()
    else:
        print("       (the folders KoboldDB and KoboldDB_Quests; set KOBOLD_DB, or build them: python build.py in kobold-db)")
    if "--data" in args:
        print("[data] Candle builds no data any more: run `python build.py` in " + KOBOLD_DB)
    if do_test:
        print("[tests]")
        if not tests(src_ok):
            sys.exit(1)


if __name__ == "__main__":
    main()
