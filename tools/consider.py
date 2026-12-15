#!/usr/bin/env python3
"""Quests to consider (work item C1, notes/quests-to-consider.md "Decided by the owner", notes/consider.md).

    python tools/consider.py [shipped.json] [--out DIR] [--zones m1436,m1413]

Reads the records the data build packed (default: the kobold-db workshop's live out/quests/shipped.json; the
workshop is the environment variable KOBOLD_DB, else ../kobold-db) and writes, into DIR (default tools/out/):
    consider.json        per faction view, per zone: the rows (the table Consider.lua reads)
    consider-report.md   the rules with their thresholds, counts per kind and zone, the example zones in full,
                         and the example zones as the first measurement (tools/research/consider_numbers.py) saw them

A row states a fact about one zone; it never says what to do. Kinds:
    also    a quest done in an AREA (where two or more quests of one hub are done) but picked up elsewhere
    before  a quest of this zone needs a quest that belongs to another zone (a prerequisite, not a lead-in)
    back    B needs A, both are done at the same place, A is turned in at least BACK_FAR map units away
    crumb   a lead-in quest that starts on another map and is lost once this zone's quest is taken
The hand-written table tools/consider_notes.py adds rows the rules cannot find and silences derived ones; the
script fails with a clear message on an id that does not exist.

Python standard library only. Nothing is shipped by this script (PLAN: another work item packs the data).
"""
import io
import json
import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KOBOLD_DB = os.path.abspath(os.environ.get("KOBOLD_DB") or os.path.join(os.path.dirname(ROOT), "kobold-db"))
SHIPPED = os.path.join(KOBOLD_DB, "out", "quests", "shipped.json")     # the live one (not tools/out/shipped.json)
OUT = os.path.join(ROOT, "tools", "out")
EXAMPLES = ["m1436", "m1413"]          # Westfall, The Barrens

# ---------------------------------------------------------------------------------------------------------------
# Thresholds (map units = percent of the zone map, 0 to 100 on each axis)
# ---------------------------------------------------------------------------------------------------------------
LINK = 3.0          # two spawn points of one objective this close belong to the same cluster (single link)
PLACE_R = 8.0       # a cluster is a place only when every point is within this of its middle (16 across at most)
PLACE_SHARE = 0.15  # ... and it holds at least this share of the objective's spawn points on that map
PLACE_CHANCE = 2.0  # a drop source whose recorded chance is below this (percent) does not place an item objective
DROP_MAX = 20       # an item that drops from more NPCs than this is a drop from anywhere: it has no place
HUB = 6.0           # givers this close are one hub (Model.HUB_RANGE, single link over each giver's first spawn)
NEAR = 5.0          # two quests' places this close (middle to middle) are done at the same place
AREA_W = 12.0       # an area never grows wider than this (largest distance between two of its places)
LEVELS = 5          # an exception is within this many levels of the median level of the area's quests
BACK_FAR = 15.0     # "back": the first quest is turned in at least this far from the shared place

RULES = dict(LINK=LINK, PLACE_R=PLACE_R, PLACE_SHARE=PLACE_SHARE, PLACE_CHANCE=PLACE_CHANCE, DROP_MAX=DROP_MAX, HUB=HUB, NEAR=NEAR,
             AREA_W=AREA_W, LEVELS=LEVELS, BACK_FAR=BACK_FAR)


class ConsiderError(Exception):
    pass


def load(path):
    with io.open(path, encoding="utf-8") as f:
        return json.load(f)


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def rnd(v):
    return round(v, 1)


# ---------------------------------------------------------------------------------------------------------------
# Places: an objective's clusters of spawn points
# ---------------------------------------------------------------------------------------------------------------
def clusters(pts, link=LINK):
    """Single-link clusters of points (grid hashed). Returns lists of points, deterministic order."""
    n = len(pts)
    parent = list(range(n))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    cell = {}
    for i, p in enumerate(pts):
        cell.setdefault((int(p[0] // link), int(p[1] // link)), []).append(i)
    for (cx, cy), members in cell.items():
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for j in cell.get((cx + dx, cy + dy), ()):
                    for i in members:
                        if i < j and dist(pts[i], pts[j]) <= link:
                            a, b = find(i), find(j)
                            if a != b:
                                parent[max(a, b)] = min(a, b)
    groups = {}
    for i in range(n):
        groups.setdefault(find(i), []).append(pts[i])
    return [groups[k] for k in sorted(groups)]


def places_of_points(pts):
    """[(x, y, r, n)]: the clusters of one objective's points on one map that count as places."""
    out = []
    total = len(pts)
    if not total:
        return out
    for c in clusters(pts):
        x = sum(p[0] for p in c) / len(c)
        y = sum(p[1] for p in c) / len(c)
        r = max(dist((x, y), p) for p in c)
        if r <= PLACE_R and len(c) >= PLACE_SHARE * total:
            out.append((x, y, r, len(c)))
    return out


class Data(object):
    """The shipped records of one faction view, with the lookups the rules need."""

    def __init__(self, D, side):
        self.D, self.side = D, side
        self.Q = D["quests"][side]
        self.N = D["npcs"][side]
        self.O = D["objects"][side]
        self.I = D["items"][side]
        self.zones = D["zones"]
        self._place = {}

    def quest(self, qid):
        return self.Q.get(str(qid))

    def takeable(self, q):
        return q is not None and (not q.get("side") or q["side"] == self.side)

    def rec(self, kind, i):
        return (self.N if kind == "npc" else self.O).get(str(i))

    def objective_points(self, o):
        """{map: [points]} for one objective: its NPC, object, or the NPCs and objects an item comes from."""
        pts = {}

        def add(r):
            for m, ps in ((r or {}).get("spawns") or {}).items():
                # instance maps carry (-1, -1) for "somewhere inside": not a place
                pts.setdefault(int(m), []).extend(tuple(p[:2]) for p in ps if p[0] >= 0 and p[1] >= 0)

        k, i = o.get("kind"), o.get("id")
        if k == "npc":
            add(self.rec("npc", i))
        elif k == "object":
            add(self.rec("object", i))
        elif k == "item":
            it = self.I.get(str(i)) or {}
            chance = it.get("chance") or {}
            if len(it.get("drops") or []) > DROP_MAX:
                return {}                     # a drop from anywhere (pages, cloth): no place
            for n in it.get("drops") or []:
                n = n[0] if isinstance(n, list) else n
                c = chance.get(str(n))
                if c is not None and c < PLACE_CHANCE:
                    continue
                add(self.rec("npc", n))
            for n in it.get("objects") or []:
                add(self.rec("object", n))
        return pts

    def places(self, q):
        """[{map, x, y, r, n, obj}]: every place of the quest's objectives (several allowed); [] = no place."""
        key = q["id"]
        if key in self._place:
            return self._place[key]
        out = []
        for oi, o in enumerate(q.get("objectives") or []):
            for m, pts in sorted(self.objective_points(o).items()):
                for x, y, r, n in places_of_points(pts):
                    out.append({"map": m, "x": x, "y": y, "r": r, "n": n, "obj": oi})
        if len({p["map"] for p in out}) > 1:
            # only the quest's main map: its home zone's map when it has a place there, else the map holding the
            # most spawn points of its places
            home = (self.zones.get(q.get("home") or "") or {}).get("map")
            per = {}
            for p in out:
                per[p["map"]] = per.get(p["map"], 0) + p["n"]
            main = home if home in per else min(per, key=lambda m: (-per[m], m))
            out = [p for p in out if p["map"] == main]
        self._place[key] = out
        return out

    def has_points(self, q):
        return any(self.objective_points(o) for o in q.get("objectives") or [])

    def first_spawn(self, kind, i, on_map=None):
        r = self.rec(kind, i)
        sp = (r or {}).get("spawns") or {}
        if on_map is not None:
            ps = sp.get(str(on_map))
            return (on_map, ps[0][0], ps[0][1]) if ps else None
        for m, ps in sorted(sp.items(), key=lambda kv: (-len(kv[1]), int(kv[0]))):
            if ps:
                return int(m), ps[0][0], ps[0][1]
        return None

    def givers(self, q):
        """[(kind, id)] of the quest's NPC and object starters (item starters are not placed)."""
        st = q.get("starts") or {}
        return [("npc", i) for i in st.get("npc") or []] + [("object", i) for i in st.get("object") or []]

    def giver_place(self, q):
        """(kind, id, map, x, y) of the first placed starter (the map holding most of its spawns), or None."""
        for kind, i in self.givers(q):
            p = self.first_spawn(kind, i)
            if p:
                return (kind, i) + p
        return None

    def ender_place(self, q):
        en = q.get("ends") or {}
        for kind in ("npc", "object"):
            for i in en.get(kind) or []:
                p = self.first_spawn(kind, i)
                if p:
                    return (kind, i) + p
        return None

    def name_of(self, kind, i):
        r = self.rec(kind, i)
        return (r or {}).get("name") or "%s %s" % (kind, i)

    def zone_of_map(self, m):
        z = self.zones.get("m%d" % m)
        return z if z else None


# ---------------------------------------------------------------------------------------------------------------
# Kinds of quest (class, profession, seasonal, dungeon) and other helpers
# ---------------------------------------------------------------------------------------------------------------
def kind_of(q, zones):
    z = zones.get(q.get("home") or "") or {}
    if q.get("classes") or z.get("group") == "class":
        return "class"
    if q.get("skill") or z.get("group") == "profession":
        return "profession"
    if z.get("group") == "seasonal" or q.get("tag") == "world event":
        return "seasonal"
    if z.get("kind") in ("dungeon", "raid") or q.get("tag") in ("dungeon", "raid"):
        return "dungeon"
    return "normal"


def kind_key(q, zones):
    """'normal', or the kind with what makes two such quests the same (class set, skill, dungeon)."""
    k = kind_of(q, zones)
    if k == "class":
        return "class:" + ",".join(sorted(str(c) for c in (q.get("classes") or {}))) if q.get("classes") else "class:" + (q.get("home") or "")
    if k == "profession":
        return "profession:%s" % ((q.get("skill") or [q.get("home")])[0])
    if k == "dungeon":
        return "dungeon:%s" % (q.get("home") or "")
    return k


def repeatable(q):
    return (q.get("special") or 0) % 2 == 1


def needs(q):
    return list(q.get("preAll") or []) + list(q.get("preAny") or []) + ([q["parent"]] if q.get("parent") else [])


def ancestors(q, data):
    """Every quest needed before q (preAll, preAny, parent), transitively."""
    seen, todo = set(), list(needs(q))
    while todo:
        p = todo.pop()
        if p in seen:
            continue
        seen.add(p)
        pq = data.quest(p)
        if pq:
            todo.extend(needs(pq))
    return seen


def median_level(qs):
    lv = sorted(q.get("level") or 0 for q in qs)
    return lv[len(lv) // 2] if lv else 0


# ---------------------------------------------------------------------------------------------------------------
# Hubs and areas, per map
# ---------------------------------------------------------------------------------------------------------------
def hubs_on_map(data, m, quests):
    """giver key -> hub number on map m; hub number -> {x, y, quests, top}. Single link within HUB, as Model.hubs."""
    givers = {}
    for q in quests:
        for kind, i in data.givers(q):
            key = (kind, i)
            if key in givers:
                givers[key]["quests"].append(q["id"])
                continue
            p = data.first_spawn(kind, i, on_map=m)
            if p:
                givers[key] = {"x": p[1], "y": p[2], "quests": [q["id"]]}
    keys = sorted(givers, key=lambda k: (k[0] != "npc", k[1]))
    parent = list(range(len(keys)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for a in range(len(keys)):
        for b in range(a + 1, len(keys)):
            ga, gb = givers[keys[a]], givers[keys[b]]
            if dist((ga["x"], ga["y"]), (gb["x"], gb["y"])) <= HUB:
                ra, rb = find(a), find(b)
                if ra != rb:
                    parent[max(ra, rb)] = min(ra, rb)
    of, hubs = {}, {}
    for idx, k in enumerate(keys):
        h = find(idx)
        of[k] = h
        hb = hubs.setdefault(h, {"givers": [], "quests": set()})
        hb["givers"].append(k)
        hb["quests"].update(givers[k]["quests"])
    for h, hb in hubs.items():
        g = [givers[k] for k in hb["givers"]]
        hb["x"] = sum(v["x"] for v in g) / len(g)
        hb["y"] = sum(v["y"] for v in g) / len(g)
        top = max(hb["givers"], key=lambda k: (len(givers[k]["quests"]), -(k[0] != "npc"), -k[1]))
        hb["top"] = top
        hb["name"] = "near " + data.name_of(top[0], top[1])
    return of, hubs


def areas_on_map(places):
    """Group places [(qid, place)] into areas: links within NEAR, an area never wider than AREA_W.

    Greedy single link over the pairs in order of distance, refusing a merge that would make the area wider than
    AREA_W (complete width check), so a chain of places cannot run across a zone. Deterministic."""
    n = len(places)
    pts = [(p["x"], p["y"]) for _, p in places]
    pairs = []
    for a in range(n):
        for b in range(a + 1, n):
            d = dist(pts[a], pts[b])
            if d <= NEAR:
                pairs.append((round(d, 6), a, b))
    pairs.sort()
    group = list(range(n))
    members = {i: [i] for i in range(n)}
    for d, a, b in pairs:
        ga, gb = group[a], group[b]
        if ga == gb:
            continue
        ok = all(dist(pts[i], pts[j]) <= AREA_W for i in members[ga] for j in members[gb])
        if not ok:
            continue
        keep, gone = min(ga, gb), max(ga, gb)
        for i in members[gone]:
            group[i] = keep
        members[keep].extend(members.pop(gone))
    return [[places[i] for i in sorted(members[g])] for g in sorted(members)]


# ---------------------------------------------------------------------------------------------------------------
# The kinds of row
# ---------------------------------------------------------------------------------------------------------------
def view_quests(data):
    return [q for q in data.Q.values() if data.takeable(q)]


def where_from(data, q, m):
    """Where the quest is picked up, as a row field: {zone, name} for another map, {map, x, y, npc} on this map."""
    g = data.giver_place(q)
    if g is None:
        return {"unplaced": True}
    kind, i, gm, x, y = g
    if gm != m:
        z = data.zone_of_map(gm)
        return {"zone": "m%d" % gm, "name": (z or {}).get("name") or "map %d" % gm, "who": data.name_of(kind, i)}
    return {"map": gm, "x": rnd(x), "y": rnd(y), "who": data.name_of(kind, i)}


def rows_also(data):
    zones = data.zones
    qs = [q for q in view_quests(data) if not repeatable(q)]
    by_map = {}
    for q in qs:
        for p in data.places(q):
            by_map.setdefault(p["map"], []).append((q["id"], p))
    rows, merged = [], {}
    for m in sorted(by_map):
        zkey = "m%d" % m
        if (zones.get(zkey) or {}).get("kind") != "zone":
            continue                          # dungeons, raids and continents: no areas in this step
        hub_of, hubs = hubs_on_map(data, m, qs)

        def hubs_of_quest(q):
            return {hub_of[k] for k in data.givers(q) if k in hub_of}

        for area in areas_on_map(by_map[m]):
            ids = sorted({qid for qid, _ in area})
            if len(ids) < 2:
                continue
            per = {}                          # (hub, kind key) -> the hub's quests of that kind in the area
            for qid in ids:
                q = data.quest(qid)
                for h in hubs_of_quest(q):
                    per.setdefault((h, kind_key(q, zones)), set()).add(qid)
            groups = [g for g in per if len(per[g]) >= 2]
            if not groups:
                continue
            # The hub with the most quests there owns the area (every hub with that many, on a tie). Its ordinary
            # quests count first; a class, profession, seasonal or dungeon group of one hub only where no hub has
            # two ordinary quests there.
            normal = [g for g in groups if g[1] == "normal"]
            pool = normal or groups
            if not normal:
                best_kind = min(pool, key=lambda g: (-len(per[g]), g[1]))[1]
                pool = [g for g in pool if g[1] == best_kind]
            most = max(len(per[g]) for g in pool)
            owners = sorted(g for g in pool if len(per[g]) == most)
            xs = [p["x"] for _, p in area]
            ys = [p["y"] for _, p in area]
            cx, cy = sum(xs) / len(xs), sum(ys) / len(ys)
            place = {"map": m, "x": rnd(cx), "y": rnd(cy),
                     "r": rnd(max(dist((cx, cy), (x, y)) for x, y in zip(xs, ys)))}
            for hub_n, key in owners:
                mine = sorted(per[(hub_n, key)])
                lv = median_level([data.quest(i) for i in mine])
                for qid in ids:
                    q = data.quest(qid)
                    if hub_n in hubs_of_quest(q):
                        continue              # the owner's own quest (of any kind)
                    if kind_key(q, zones) != key:
                        continue              # a class, profession, seasonal or dungeon quest beside other kinds
                    if data.giver_place(q) is None:
                        continue              # started from an item, or no placed giver: not "picked up elsewhere"
                    if abs((q.get("level") or 0) - lv) > LEVELS:
                        continue
                    if ancestors(q, data) & set(mine):
                        continue              # a follow-up of the area's own quests
                    hb = hubs[hub_n]
                    rkey = (zkey, qid, hub_n)
                    r = merged.get(rkey)
                    if r is None:
                        r = {"id": "%s:also:%d:%d" % (zkey, qid, min(hb["quests"])), "kind": "also", "zone": zkey,
                             "quests": [qid], "other": [], "places": [],
                             "hub": {"x": rnd(hb["x"]), "y": rnd(hb["y"])}, "hubGivers": hb["givers"],
                             "from": where_from(data, q, m), "level": q.get("level"), "origin": "derived"}
                        merged[rkey] = r
                        rows.append(r)
                    r["places"].append(place)
                    r["other"] = sorted(set(r["other"]) | set(mine))
    for r in rows:
        r["place"] = r["places"][0]
        r["areaLevel"] = median_level([data.quest(i) for i in r["other"]])
        # the hub is named after its giver of the most of these quests (lowest id on a tie)
        givers = r.pop("hubGivers")
        cnt = lambda g: sum(1 for i in r["other"] if g in data.givers(data.quest(i)))
        best = min(givers, key=lambda g: (cnt(g) == 0, g[0] != "npc", -cnt(g), g[1]))
        r["hub"]["name"] = "near " + data.name_of(best[0], best[1])
        r["hub"]["who"] = data.name_of(best[0], best[1])
    return rows


def home_zone(data, q):
    h = q.get("home") or ""
    return h if (data.zones.get(h) or {}).get("kind") == "zone" else None


def rows_before(data):
    rows = []
    for q in sorted(view_quests(data), key=lambda q: q["id"]):
        z = home_zone(data, q)
        if not z:
            continue

        def foreign(p):
            pq = data.quest(p)
            if not pq or not data.takeable(pq):
                return None
            if pq.get("breadcrumbFor") == q["id"] or p in (q.get("breadcrumbs") or []):
                return None                   # a lead-in, not a prerequisite
            ph = pq.get("home")
            return pq if ph and ph != z else None

        for p in q.get("preAll") or []:
            pq = foreign(p)
            if pq:
                rows.append(before_row(data, z, q, [p]))
        alts = [p for p in q.get("preAny") or [] if data.quest(p) and data.takeable(data.quest(p))]
        if alts and all(foreign(p) for p in alts):
            rows.append(before_row(data, z, q, sorted(alts)))
    return rows


def before_row(data, z, q, pre):
    homes = []
    for p in pre:
        h = data.quest(p).get("home")
        zz = data.zones.get(h) or {}
        homes.append({"zone": h, "name": zz.get("name") or h})
    return {"id": "%s:before:%d:%s" % (z, q["id"], "-".join(str(p) for p in pre)), "kind": "before", "zone": z,
            "quests": [q["id"]], "other": list(pre), "any": len(pre) > 1, "from": homes[0], "froms": homes,
            "level": q.get("level"), "origin": "derived"}


def rows_back(data):
    rows = []
    for b in sorted(view_quests(data), key=lambda q: q["id"]):
        if repeatable(b):
            continue
        # B needs A for sure: every quest of preAll, or the only quest of preAny (with alternatives, which one the
        # player did is a way of playing, not a fact)
        pre = list(b.get("preAll") or []) + (list(b["preAny"]) if len(b.get("preAny") or []) == 1 else [])
        for a_id in sorted(set(pre)):
            a = data.quest(a_id)
            if not a or not data.takeable(a) or repeatable(a):
                continue
            if kind_key(a, data.zones) != kind_key(b, data.zones):
                continue                      # a class, profession, seasonal or dungeon step beside another kind
            best = None
            for pb in data.places(b):
                for pa in data.places(a):
                    if pa["map"] == pb["map"] and dist((pa["x"], pa["y"]), (pb["x"], pb["y"])) <= NEAR:
                        cand = (dist((pa["x"], pa["y"]), (pb["x"], pb["y"])), pa, pb)
                        if best is None or cand[0] < best[0]:
                            best = cand
            if not best:
                continue
            _, pa, pb = best
            m = pb["map"]
            spot = ((pa["x"] + pb["x"]) / 2, (pa["y"] + pb["y"]) / 2)
            e = data.ender_place(a)
            if not e:
                continue
            ekind, eid, em, ex, ey = e
            if em == m:
                far = dist((ex, ey), spot)
                if far < BACK_FAR:
                    continue
                ender = {"map": em, "x": rnd(ex), "y": rnd(ey), "who": data.name_of(ekind, eid), "far": round(far)}
            else:
                z = data.zone_of_map(em)
                ender = {"zone": "m%d" % em, "name": (z or {}).get("name") or "map %d" % em,
                         "who": data.name_of(ekind, eid)}
            zkey = "m%d" % m
            if (data.zones.get(zkey) or {}).get("kind") != "zone":
                continue
            rows.append({"id": "%s:back:%d:%d" % (zkey, a_id, b["id"]), "kind": "back", "zone": zkey,
                         "quests": [a_id, b["id"]], "other": [], "place": {"map": m, "x": rnd(spot[0]),
                                                                            "y": rnd(spot[1])},
                         "ender": ender, "level": b.get("level"), "origin": "derived"})
    return rows


def rows_crumb(data):
    rows = []
    for q in sorted(view_quests(data), key=lambda q: q["id"]):
        z = home_zone(data, q)
        if not z:
            continue
        zm = data.zones[z].get("map")
        for b in sorted(q.get("breadcrumbs") or []):
            bq = data.quest(b)
            if not bq or not data.takeable(bq):
                continue
            g = data.giver_place(bq)
            if not g or g[2] == zm:
                continue
            zz = data.zone_of_map(g[2])
            rows.append({"id": "%s:crumb:%d:%d" % (z, q["id"], b), "kind": "crumb", "zone": z, "quests": [q["id"]],
                         "other": [b], "from": {"zone": "m%d" % g[2], "name": (zz or {}).get("name") or
                                                "map %d" % g[2], "who": data.name_of(g[0], g[1])},
                         "level": q.get("level"), "origin": "derived"})
    return rows


# ---------------------------------------------------------------------------------------------------------------
# The hand-written table
# ---------------------------------------------------------------------------------------------------------------
def apply_notes(D, view_rows, notes):
    """view_rows: {side: [rows]}. notes: module or dict with ADD and DROP. Raises ConsiderError on a bad id."""
    add = getattr(notes, "ADD", None) if not isinstance(notes, dict) else notes.get("ADD")
    drop = getattr(notes, "DROP", None) if not isinstance(notes, dict) else notes.get("DROP")
    add, drop = add or {}, drop or {}
    allq = set(D["quests"]["A"]) | set(D["quests"]["H"])
    problems = []
    dropped = []
    for qid, d in sorted(drop.items()):
        if str(qid) not in allq:
            problems.append("consider_notes.DROP: quest %s does not exist in the data" % qid)
            continue
        if not d.get("why"):
            problems.append("consider_notes.DROP[%s]: give a reason (why)" % qid)
        row = d.get("row")
        hit = 0
        for side, rows in view_rows.items():
            keep = []
            for r in rows:
                named = qid in r["quests"] or qid in (r.get("other") or [])
                if (row and r["id"] == row) or (not row and named):
                    hit += 1
                    dropped.append((side, r["id"], d.get("why")))
                else:
                    keep.append(r)
            view_rows[side] = keep
        if row and not hit:
            problems.append("consider_notes.DROP[%s]: row %r does not exist (in either view)" % (qid, row))
        if row and str(qid) not in row.split(":"):
            problems.append("consider_notes.DROP[%s]: row %r does not name quest %s" % (qid, row, qid))
    for qid, a in sorted(add.items()):
        if str(qid) not in allq:
            problems.append("consider_notes.ADD: quest %s does not exist in the data" % qid)
            continue
        z = a.get("zone")
        if z not in D["zones"]:
            problems.append("consider_notes.ADD[%s]: zone %r does not exist" % (qid, z))
            continue
        if not a.get("text"):
            problems.append("consider_notes.ADD[%s]: a row needs its text" % qid)
            continue
        other = list(a.get("other") or [])
        for o in other:
            if str(o) not in allq:
                problems.append("consider_notes.ADD[%s]: other quest %s does not exist" % (qid, o))
        sides = [a["side"]] if a.get("side") in ("A", "H") else ["A", "H"]
        for side in sides:
            q = D["quests"][side].get(str(qid))
            if q.get("side") and q["side"] != side:
                continue
            view_rows[side].append({"id": "%s:note:%d" % (z, qid), "kind": "note", "zone": z, "quests": [qid],
                                    "other": other, "text": a["text"], "level": q.get("level"),
                                    "origin": "owner"})
    if problems:
        raise ConsiderError("\n".join(problems))
    return dropped


# ---------------------------------------------------------------------------------------------------------------
# Building it all
# ---------------------------------------------------------------------------------------------------------------
KINDS = ("also", "before", "back", "crumb", "note")


def derive(D, side):
    data = Data(D, side)
    return data, rows_also(data) + rows_before(data) + rows_back(data) + rows_crumb(data)


def quest_facts(D, side, ids):
    out = {}
    for i in sorted(ids):
        q = D["quests"][side].get(str(i))
        if not q:
            continue
        cl = q.get("classes")
        ra = q.get("races")
        out[str(i)] = {"name": q.get("name"), "level": q.get("level"), "minLevel": q.get("minLevel"),
                       "side": q.get("side"), "classes": sorted(int(k) for k in cl) if cl else None,
                       "races": sorted(int(k) for k in ra) if ra else None}
    return out


def build(D, notes=None):
    """-> (result dict as written to consider.json, {side: Data})"""
    view_rows, datas = {}, {}
    for side in ("A", "H"):
        datas[side], view_rows[side] = derive(D, side)
    dropped = apply_notes(D, view_rows, notes) if notes is not None else []
    res = {"meta": {"built": D.get("meta", {}).get("built"), "rules": RULES, "dropped": dropped}}
    for side in ("A", "H"):
        per = {}
        ids = set()
        for r in sorted(view_rows[side], key=lambda r: (r["zone"], KINDS.index(r["kind"]), r["id"])):
            per.setdefault(r["zone"], []).append(r)
            ids.update(r["quests"])
            ids.update(r.get("other") or [])
        res[side] = per
        res.setdefault("quests", {})[side] = quest_facts(D, side, ids)
    return res, datas


def coverage(data):
    """(quests in the view, with objective spawn points, with a place)"""
    qs = view_quests(data)
    pts = sum(1 for q in qs if data.has_points(q))
    pl = sum(1 for q in qs if data.places(q))
    return len(qs), pts, pl


# ---------------------------------------------------------------------------------------------------------------
# The report
# ---------------------------------------------------------------------------------------------------------------
def qn(D, side, i):
    q = D["quests"][side].get(str(i))
    return "%s [%s] (%s)" % (q["name"], q.get("level"), i) if q else str(i)


def describe(D, side, r):
    n = lambda i: qn(D, side, i)
    k = r["kind"]
    if k == "also":
        f = r["from"]
        where = ("in %s (%s)" % (f["name"], f["who"]) if "zone" in f else
                 "from %s (%.0f, %.0f)" % (f["who"], f["x"], f["y"]) if "x" in f else "giver not placed")
        return ("also: %s, picked up %s, is done where %d quests of the hub %s are (%.0f, %.0f): %s"
                % (n(r["quests"][0]), where, len(r["other"]), r["hub"]["name"], r["place"]["x"], r["place"]["y"],
                   "; ".join(n(i) for i in r["other"])))
    if k == "before":
        return "before: %s needs %s%s" % (n(r["quests"][0]), " or ".join(
            "%s (%s)" % (n(p), f["name"]) for p, f in zip(r["other"], r["froms"])), "")
    if k == "back":
        e = r["ender"]
        far = ("%d map units away" % e["far"]) if "far" in e else ("in %s" % e["name"])
        return "back: %s then %s, both done at (%.0f, %.0f); the first is turned in %s (%s)" % (
            n(r["quests"][0]), n(r["quests"][1]), r["place"]["x"], r["place"]["y"], far, e["who"])
    if k == "crumb":
        return "crumb: %s is led to by %s from %s (%s)" % (n(r["quests"][0]), n(r["other"][0]), r["from"]["name"],
                                                           r["from"]["who"])
    return "note: %s: %s" % (n(r["quests"][0]), r.get("text"))


def old_measurement(D, side):
    """The first measurement's exception rows (tools/research/consider_numbers.py), for the before/after."""
    sys.path.insert(0, os.path.join(ROOT, "tools", "research"))
    try:
        import consider_numbers as CN
    except Exception:            # pragma: no cover - the research file is in the repo
        return None
    return CN.exceptions(D, side)


def report(D, res, datas, zones_shown):
    names = {k: z["name"] for k, z in D["zones"].items()}
    L = ["# Quests to consider: build report", "",
         "Built from the kobold-db workshop's `out/quests/shipped.json` (data built %s) by `tools/consider.py`. Rules and thresholds: "
         "see `notes/consider.md`." % D.get("meta", {}).get("built"), "",
         "Thresholds: " + ", ".join("%s %s" % kv for kv in sorted(RULES.items())), ""]
    for side in ("A", "H"):
        per = res[side]
        tot, pts, pl = coverage(datas[side])
        L.append("## %s view" % ("Alliance" if side == "A" else "Horde"))
        L.append("")
        L.append("Quests takeable: %d; with objective spawn points: %d (%d%%); with a place: %d (%d%%)."
                 % (tot, pts, 100 * pts // tot, pl, 100 * pl // tot))
        L.append("")
        counts = {k: sum(1 for z in per for r in per[z] if r["kind"] == k) for k in KINDS}
        L.append("| kind | rows |")
        L.append("|---|---|")
        for k in KINDS:
            L.append("| %s | %d |" % (k, counts[k]))
        sizes = sorted(len(v) for v in per.values())
        L.append("")
        L.append("Zones with a row: %d; rows per zone: median %d, most %d (%s)." % (
            len(sizes), sizes[len(sizes) // 2] if sizes else 0, sizes[-1] if sizes else 0,
            max(per, key=lambda z: len(per[z])) if per else "-"))
        L.append("")
        L.append("| zone | also | before | back | crumb | note |")
        L.append("|---|---|---|---|---|---|")
        for z in sorted(per, key=lambda z: names.get(z, z)):
            c = {k: sum(1 for r in per[z] if r["kind"] == k) for k in KINDS}
            L.append("| %s (%s) | %d | %d | %d | %d | %d |" % (names.get(z, z), z, c["also"], c["before"], c["back"],
                                                              c["crumb"], c["note"]))
        L.append("")
        old = old_measurement(D, side)
        for z in zones_shown:
            L.append("### %s (%s), %s" % (names.get(z, z), z, side))
            L.append("")
            for r in per.get(z, []):
                L.append("- " + describe(D, side, r))
            if not per.get(z):
                L.append("- (no rows)")
            if old is not None:
                L.append("")
                L.append("First measurement (`consider_numbers.py --exceptions`), `also` rows only:")
                L.append("")
                for r in old.get(z, []):
                    L.append("- %s, with %s" % (qn(D, side, r["quest"]), "; ".join(qn(D, side, i) for i in r["with"])))
                if not old.get(z):
                    L.append("- (no rows)")
            L.append("")
    if res["meta"]["dropped"]:
        L.append("## Silenced by tools/consider_notes.py")
        L.append("")
        for side, rid, why in res["meta"]["dropped"]:
            L.append("- %s %s: %s" % (side, rid, why))
        L.append("")
    return "\n".join(L) + "\n"


def main(argv):
    args = list(argv)
    out = OUT
    zones_shown = EXAMPLES
    if "--out" in args:
        i = args.index("--out")
        out = args[i + 1]
        del args[i:i + 2]
    if "--zones" in args:
        i = args.index("--zones")
        zones_shown = args[i + 1].split(",")
        del args[i:i + 2]
    path = args[0] if args else SHIPPED
    if not os.path.exists(path):
        sys.exit("consider: %s not found. It is the quest records the kobold-db workshop writes: put that folder "
                 "beside this one or set KOBOLD_DB to it, then run `python build.py` there (or name another "
                 "shipped.json as the first argument)." % path)
    D = load(path)
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    import consider_notes
    try:
        res, datas = build(D, consider_notes)
    except ConsiderError as e:
        sys.exit("consider: the hand-written table tools/consider_notes.py names something that does not exist:\n"
                 + str(e))
    os.makedirs(out, exist_ok=True)
    with io.open(os.path.join(out, "consider.json"), "w", encoding="utf-8") as f:
        json.dump(res, f, ensure_ascii=False, indent=0, sort_keys=True)
    with io.open(os.path.join(out, "consider-report.md"), "w", encoding="utf-8") as f:
        f.write(report(D, res, datas, zones_shown))
    for side in ("A", "H"):
        per = res[side]
        c = {k: sum(1 for z in per for r in per[z] if r["kind"] == k) for k in KINDS}
        sizes = sorted(len(v) for v in per.values())
        print("%s: %s; %d zones, median %d, most %d" % (side, ", ".join("%s %d" % kv for kv in c.items()),
                                                        len(sizes), sizes[len(sizes) // 2], sizes[-1]))
    print("wrote %s and %s" % (os.path.join(out, "consider.json"), os.path.join(out, "consider-report.md")))


if __name__ == "__main__":
    main(sys.argv[1:])
