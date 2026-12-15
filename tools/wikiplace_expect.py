"""Write tests/lua/wikiplace_expect.lua: what the HTML prototype's data files show for a dozen places (ticket M1-043),
for tests/lua/wikiplace_test.lua to compare the in-game place pages' models against.

    python tools/wikiplace_expect.py [prototype data folder]

The prototype's data (docs/work/kobolds-compendium/prototype/data, written by its tools/export_db.py from a Kobold DB
snapshot) is read as it is: core.js (the zones: kind, continent, quests, creatures, the worked-out level range, the
door), idx_quest.js (the quest levels a zone's range is worked out from when its creatures give none: the page's
rule, places.js levels()), world.js (flight points, routes and their measured times, the quest hub texts) and nodes.js (gathering nodes and
the zones they stand in).
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT = os.path.join(ROOT, "..", "docs", "work", "kobolds-compendium", "prototype", "data")
OUT = os.path.join(ROOT, "tests", "lua", "wikiplace_expect.lua")

# picked by kind: zones of both continents and sides, cities, a zone with no map of its own, dungeons, a raid with no
# door, a battleground, a closed raid (left out)
ZONES = [
    ("m1422", "a zone with a dungeon door (Western Plaguelands)"),
    ("m1413", "a big zone with towns (The Barrens)"),
    ("m1454", "a Horde city (Orgrimmar)"),
    ("m1453", "an Alliance city (Stormwind City)"),
    ("m1429", "a starting zone (Elwynn Forest)"),
    ("m1411", "a Horde starting zone (Durotar)"),
    ("m1446", "a desert zone with a dungeon door (Tanaris)"),
    ("m1451", "a zone with closed raid doors (Silithus)"),
    ("d2257", "a zone with no map of its own (Deeprun Tram)"),
    ("m306", "a dungeon (Scholomance)"),
    ("d16597", "a raid with no door (Hyjal Summit)"),
    ("m232", "a closed raid (Molten Core): left out"),
]
# towns: (zone key, town name)
TOWNS = [("m1413", "The Crossroads"), ("m1422", "Chillwind Camp"), ("m1413", "Ratchet")]


def load(path):
    with open(path, encoding="utf-8") as f:
        s = f.read()
    i = s.index("=", s.index("]")) + 1
    return json.loads(s[i:].strip().rstrip(";"))


def rows(t):
    return [dict(zip(t["cols"], r)) for r in t["rows"]]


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
            key = k if k.isidentifier() else "[" + lua(k) + "]"
            parts.append(key + " = " + lua(x))
        return "{ " + ", ".join(parts) + " }"
    raise TypeError(type(v))


def main():
    data = sys.argv[1] if len(sys.argv) > 1 else DEFAULT
    core = load(os.path.join(data, "core.js"))
    world = load(os.path.join(data, "world.js"))
    nodes = rows(load(os.path.join(data, "nodes.js")))
    zones = {z["key"]: z for z in rows(core["zones"])}
    quests = rows(load(os.path.join(data, "idx_quest.js")))

    def quest_levels(zid):
        # the prototype's page (sections/places.js levels()): a zone with no range from its hostile creatures (a city,
        # a small zone, a zone with no map) gets the 15th to 85th percentile of its quests' levels, marked "~". Its
        # quests are DB.list('quest', {zone}): the index rows of that zone, "not in the game yet" and junk left out.
        q = sorted(r["level"] for r in quests if r["zone"] == zid and not r["notInGame"] and not r["junk"]
                   and (r["level"] or 0) > 0)
        if not q:
            return None
        def p(f):
            return q[min(len(q) - 1, int(f * len(q)))]
        return p(0.15), p(0.85), len(q)
    flight = rows(world["flight"])
    routes = rows(world["routes"])
    hubs = rows(world["hubs"])
    fp_by_id = {f["id"]: f for f in flight}

    def fpname(f):
        return str(f["name"]).split(",")[0]

    out_z = []
    for key, why in ZONES:
        z = zones.get(key)
        e = {"key": key, "why": why, "hidden": z is None}
        if z:
            mp = z["id"] if key.startswith("m") else None
            e.update({"name": z["name"], "kind": z["kind"], "continent": z["continent"], "quests": z["quests"],
                      "creatures": z["creatures"], "lo": z["levelLow"], "hi": z["levelHigh"]})
            if z["levelLow"] is None:
                ql = quest_levels(z["id"])
                if ql:
                    e.update({"lo": ql[0], "hi": ql[1], "fromQuests": ql[2]})
            if mp:
                e["flights"] = sorted({fpname(f) for f in flight if f["map"] == mp and not str(f["name"]).startswith("Quest Path")})
                e["doors"] = sorted(d["name"] for d in zones.values() if d["kind"] != "zone" and d["entrance"] and d["entrance"][0] == mp)
                e["hubs"] = sorted({h["text"] for h in hubs if h["map"] == mp})
                e["herbs"] = sorted(n["name"] for n in nodes if n["kind"] == "herb" and any(x[0] == mp for x in n["zones"]))
                e["ore"] = sorted(n["name"] for n in nodes if n["kind"] == "ore" and any(x[0] == mp for x in n["zones"]))
        out_z.append(e)
    out_t = []
    for key, name in TOWNS:
        mp = int(key[1:])
        fps = [f for f in flight if f["map"] == mp and (fpname(f) == name or "The " + fpname(f) == name)]
        rt = []
        for f in fps:
            for r in routes:
                if r["from"] == f["id"] and r["to"] in fp_by_id:
                    rt.append({"to": fpname(fp_by_id[r["to"]]), "cost": r["cost"], "yards": round(r["length"] or 0),
                               "seconds": r["seconds"], "flights": r["flights"]})
        out_t.append({"key": key, "name": name, "flight": len(fps) > 0, "routes": rt})
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- tests/lua/wikiplace_expect.lua: written by tools/wikiplace_expect.py from the prototype's data. Do not edit.\n")
        f.write("return {\n  zones = {\n")
        for e in out_z:
            f.write("    " + lua(e) + ",\n")
        f.write("  },\n  towns = {\n")
        for e in out_t:
            f.write("    " + lua(e) + ",\n")
        f.write("  },\n}\n")
    print("wrote %s: %d zones, %d towns" % (OUT, len(out_z), len(out_t)))
    for e in out_z:
        print("  %s %s: q %s cre %s lv %s-%s%s fp %s doors %s" % (e["key"], e.get("name"), e.get("quests"), e.get("creatures"),
                                                                   e.get("lo"), e.get("hi"),
                                                                   " (from %s quests)" % e["fromQuests"] if e.get("fromQuests") else "",
                                                                   e.get("flights"), e.get("doors")))


if __name__ == "__main__":
    main()
