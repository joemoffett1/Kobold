"""Write tests/lua/wikiclass_expect.lua: what the HTML prototype's data shows for the classes and races (ticket M1-049),
for tests/lua/wikiclass_test.lua to compare the in-game pages' models against.

    python tools/wikiclass_expect.py [prototype data folder]

The prototype's data (docs/work/kobolds-compendium/prototype/data: classes.js, classtext.js, byclass.js, written by its
tools/export_db.py from a Kobold DB snapshot) is read as it is. Also written: the spell names the prototype carried (its
spell table), which the test hands to a stand-in of the game's spell names (in game the client names them).
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT = os.path.join(ROOT, "..", "docs", "work", "kobolds-compendium", "prototype", "data")
OUT = os.path.join(ROOT, "tests", "lua", "wikiclass_expect.lua")


def load(path):
    with open(path, encoding="utf-8") as f:
        s = f.read()
    i = s.index("=", s.index("]")) + 1
    return json.loads(s[i:].strip().rstrip(";"))


def lua(v):
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
    if isinstance(v, list):
        return "{ " + ", ".join(lua(x) for x in v) + " }"
    if isinstance(v, dict):
        parts = []
        for k, x in v.items():
            if x is None:
                continue
            key = k if isinstance(k, str) and k.isidentifier() else "[" + lua(k) + "]"
            parts.append(key + " = " + lua(x))
        return "{ " + ", ".join(parts) + " }"
    raise TypeError(type(v))


def rows(t):
    return [dict(zip(t["cols"], r)) for r in t["rows"]]


def main():
    data = sys.argv[1] if len(sys.argv) > 1 else DEFAULT
    cl = load(os.path.join(data, "classes.js"))
    ct = load(os.path.join(data, "classtext.js"))
    bc = load(os.path.join(data, "byclass.js"))
    names = {}
    classes = []
    talents = rows(cl["talents"])
    for c in rows(cl["classes"]):
        cid = c["id"]
        spells = rows({"cols": cl["spells"][str(cid)]["cols"], "rows": cl["spells"][str(cid)]["rows"]}) \
            if str(cid) in cl["spells"] else []
        for s in spells:
            if s["name"]:
                names[s["spell"]] = s["name"]
        tal = [t for t in talents if t["class"] == cid]
        for t in tal:
            if t["spells"] and t["name"]:
                names[t["spells"][0]] = t["name"]
        trees = []
        for t in sorted(tal, key=lambda t: t["tree"]):
            if t["treeName"] not in trees:
                trees.append(t["treeName"])
        weapons = sorted({s["name"] for s in rows(cl["skills"])
                          if s["kind"] == "weapon" and (not s["classes"] or cid in s["classes"])})
        b = bc.get(str(cid), {"quests": [], "items": []})
        classes.append({"id": cid, "name": c["name"], "power": c["power"], "trainers": len(cl["trainers"].get(str(cid), [])),
                        "lessons": len(spells), "spells": len({s["name"] for s in spells}), "talents": len(tal),
                        "trees": trees, "weapons": weapons, "quests": len(b["quests"]), "items": len(b["items"]),
                        "trainerIds": cl["trainers"].get(str(cid), [])[:5]})
    start = {}
    for s in rows(cl["start"]):
        start.setdefault(s["race"], [])
        if s["areaName"] not in start[s["race"]]:
            start[s["race"]].append(s["areaName"])
    racials = rows(ct["racials"])
    races = []
    for r in rows(cl["races"]):
        if not r["seen"]:
            races.append({"id": r["id"], "name": r["name"], "playable": False})
            continue
        rt = [x for x in racials if r["id"] in (x["races"] or [])]
        for x in rt:
            names[x["spell"]] = x["name"]
        races.append({"id": r["id"], "name": r["name"], "playable": True, "side": r["side"], "level": r["startLevel"],
                      "classes": r["classes"], "start": start.get(r["id"], []),
                      "traits": sorted({x["name"] for x in rt})})
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- tests/lua/wikiclass_expect.lua: written by tools/wikiclass_expect.py from the HTML prototype's data.\n")
        f.write("-- Do not edit by hand.\nreturn {\n")
        f.write("  classes = {\n")
        for c in classes:
            f.write("    " + lua(c) + ",\n")
        f.write("  },\n  races = {\n")
        for r in races:
            f.write("    " + lua(r) + ",\n")
        f.write("  },\n  names = {\n")
        for k in sorted(names):
            f.write("    [" + str(k) + "] = " + lua(names[k]) + ",\n")
        f.write("  },\n}\n")
    print("wrote", OUT, len(classes), "classes,", len(races), "races,", len(names), "spell names")


if __name__ == "__main__":
    main()
