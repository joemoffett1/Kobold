#!/usr/bin/env python3
"""tools/consider.py (work item C1, notes/consider.md): every kind and rule edge on made-up zones, the hand-written
table's checks, then the real data (the kobold-db workshop's live out/quests/shipped.json, consider.SHIPPED) with its
counts pinned so a rule change or a data change shows.

    python tests/py/test_consider.py

Every name, id and coordinate in the made-up data is invented for the test; none is a game fact.
"""
import copy
import io
import json
import os
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import consider as C  # noqa: E402

checks, fails = 0, 0


def ok(cond, name):
    global checks, fails
    checks += 1
    if not cond:
        fails += 1
        print("  FAIL " + name)
    return cond


def eq(a, b, name):
    if not ok(a == b, name):
        print("       got %r, want %r" % (a, b))


# ------------------------------------------------------------------------------------------------- made-up world
def blob(x, y, n=6, step=0.8):
    """n spawn points in a small knot around (x, y)."""
    return [[x + (i % 3) * step, y + (i // 3) * step] for i in range(n)]


def spread(n=60):
    """points across the whole map, about 9 apart: a target with no place"""
    return [[5 + (i % 10) * 9.5, 5 + (i // 10) * 9.5 + (i % 2) * 3] for i in range(n)]


def quest(qid, name, giver, level=10, **kw):
    q = {"id": qid, "name": name, "level": level, "minLevel": level - 2, "side": None, "races": None, "classes": None,
         "starts": {"npc": [giver] if giver else [], "object": [], "item": []}, "ends": {"npc": [giver] if giver else [],
                                                                                   "object": []},
         "home": "m1", "zone": 1, "objectives": [], "preAll": [], "preAny": [], "parent": None, "breadcrumbs": [],
         "breadcrumbFor": None, "special": None, "skill": None, "tag": None}
    q.update(kw)
    return q


def kill(npc):
    return [{"kind": "npc", "id": npc, "n": 5, "text": None}]


def world():
    npcs = {
        # givers: hub A at (50, 50) (101, 102 within 6), a lone giver at (80, 20), another zone's giver on map 2
        101: {"m1": [[50, 50]]}, 102: {"m1": [[53, 51]]}, 103: {"m1": [[80, 20]]}, 104: {"m2": [[40, 40]]},
        105: {"m1": [[20, 80]]}, 106: {"m1": [[10, 10]]},
        # targets
        201: {"m1": blob(30, 30)}, 202: {"m1": blob(31, 31)}, 203: {"m1": blob(32, 29)},     # the area at (30, 30)
        204: {"m1": spread()},                                                               # roams the zone
        205: {"m1": blob(70, 70)}, 206: {"m1": blob(71, 70)},                                 # "back" place
        207: {"m1": blob(30, 30) + blob(75, 40)},                                            # two camps
        208: {"m1": blob(42, 30)},                                                           # 12 from the area
        209: {"m1": blob(70, 30)}, 210: {"m1": blob(71, 30)},                                 # a second "back" pair
        # one lone giver per edge-case quest, each more than 6 from every other giver
        110: {"m1": [[80, 20]]}, 111: {"m1": [[85, 40]]}, 112: {"m1": [[85, 60]]}, 113: {"m1": [[85, 80]]},
        114: {"m1": [[60, 92]]}, 115: {"m1": [[40, 92]]}, 116: {"m1": [[5, 40]]}, 117: {"m1": [[5, 60]]},
        118: {"m1": [[95, 5]]}, 119: {"m1": [[33, 34]]},
    }
    N = {}
    for i, sp in npcs.items():
        N[str(i)] = {"id": i, "name": "npc %d" % i, "spawns": {k[1:]: v for k, v in sp.items()}}
    Q = {}
    for q in [
        quest(1, "Area One", 101, 10, objectives=kill(201), ends={"npc": [119], "object": []}),
        quest(2, "Area Two", 102, 11, objectives=kill(202)),
        quest(3, "Area Three", 101, 12, objectives=kill(203)),
        quest(10, "Exception Lone", 110, 11, objectives=kill(202)),                 # also: from the lone giver
        quest(11, "Exception Away", 104, 12, home="m2", objectives=kill(201)),     # also: from another zone
        quest(12, "Too High", 111, 20, objectives=kill(201)),                      # more than 5 levels off
        quest(13, "Follow-up", 112, 12, preAll=[1], objectives=kill(201)),         # needs an area quest
        quest(14, "Repeatable", 113, 11, special=1, objectives=kill(201)),         # repeatable
        quest(15, "Horde Only", 114, 11, side="H", objectives=kill(201)),          # other faction
        quest(16, "Class Quest", 115, 11, classes={"8": True}, objectives=kill(201)),  # class beside ordinary
        quest(17, "Roamer", 116, 11, objectives=kill(204)),                        # target spread: no place
        quest(18, "From Item", None, 11, starts={"npc": [], "object": [], "item": [900]}, objectives=kill(201)),
        quest(19, "Two Camps", 117, 11, objectives=kill(207)),                     # one of its camps is the area
        quest(20, "Just Outside", 118, 11, objectives=kill(208)),                  # 12 map units away
        # before
        quest(30, "Needs Away", 101, 15, preAll=[31]),
        quest(31, "Away First", 104, 14, home="m2"),
        quest(32, "Lead-in Away", 104, 14, home="m2", breadcrumbFor=33),
        quest(33, "Has Lead-in", 101, 15, preAll=[32], breadcrumbs=[32]),           # lead-in: not "before"
        quest(34, "Any Of", 101, 15, preAny=[31, 35]),
        quest(35, "Same Zone Alt", 101, 14),                                        # one alternative here: no row
        quest(36, "Any Away", 101, 15, preAny=[31, 37]),
        quest(37, "Away Two", 104, 14, home="m2"),
        # back: 41 needs 40, both at (70, 70); 40 is turned in at (50, 50) (about 28 away); 43 turned in close
        quest(40, "Go Out", 101, 20, objectives=kill(205)),
        quest(41, "Go Back", 101, 21, preAll=[40], objectives=kill(206)),
        quest(42, "Near Turn-in", 105, 20, objectives=kill(209), ends={"npc": [106], "object": []}),
        quest(43, "Near Back", 105, 21, preAll=[42], objectives=kill(210),
              ends={"npc": [105], "object": []}),
        quest(44, "Alt Pre", 101, 21, preAny=[40, 2], objectives=kill(206)),       # any-of with alternatives: no back
        # crumb: 51 has a lead-in 50 that starts on map 2
        quest(50, "Crumb Away", 104, 14, home="m2", breadcrumbFor=51),
        quest(51, "Crumb Target", 101, 15, breadcrumbs=[50, 52]),
        quest(52, "Crumb Here", 102, 14, breadcrumbFor=51),                        # starts on this map: no row
    ]:
        Q[str(q["id"])] = q
    # 42 is turned in by 106 next to its place (70, 30): not a "back"
    N["106"]["spawns"] = {"1": [[66, 33]]}
    zones = {"m1": {"key": "m1", "name": "Made-up Vale", "map": 1, "kind": "zone"},
             "m2": {"key": "m2", "name": "Other Vale", "map": 2, "kind": "zone"}}
    D = {"quests": {"A": Q, "H": copy.deepcopy(Q)}, "npcs": {"A": N, "H": N}, "objects": {"A": {}, "H": {}},
         "items": {"A": {}, "H": {}}, "zones": zones, "meta": {"built": "test"}}
    return D


def rows_of(res, side, zone, kind):
    return [r for r in res[side].get(zone, []) if r["kind"] == kind]


def made_up():
    D = world()
    res, _ = C.build(D)
    also = {r["quests"][0]: r for r in rows_of(res, "A", "m1", "also")}
    eq(sorted(also), [10, 11, 19], "also: the lone giver's, the other zone's and the two-camp quest; nothing else")
    r = also.get(10, {})
    eq(r.get("other"), [1, 2, 3], "also: the area's quests are the hub's three")
    eq(r.get("from", {}).get("who"), "npc 110", "also: where it is picked up (this map)")
    eq((r.get("from", {}).get("x"), r.get("from", {}).get("y")), (80, 20), "also: giver coordinates")
    eq(also.get(11, {}).get("from", {}).get("name"), "Other Vale", "also: picked up in another zone")
    ok(abs(r.get("place", {}).get("x", 0) - 31) < 2, "also: the area is placed at the knots, not the zone's middle")
    ok(12 not in also, "also: more than 5 levels from the area's median is left out")
    ok(13 not in also, "also: a follow-up of the area's quests is left out")
    ok(14 not in also, "also: repeatable left out")
    ok(16 not in also, "also: a class quest beside ordinary ones is left out")
    ok(17 not in also, "also: a target spread over the zone has no place")
    ok(18 not in also, "also: a quest started from an item is left out")
    ok(20 not in also, "also: 12 map units from the area is not in it")
    eq(rows_of(res, "A", "m1", "also")[0]["hub"]["who"], "npc 101", "hub named after its giver of most of the quests")
    eq(sorted(r["quests"][0] for r in rows_of(res, "H", "m1", "also")), [10, 11, 15, 19],
       "Horde view: the Horde-only quest is an exception there, and only there")

    before = {r["id"]: r for r in rows_of(res, "A", "m1", "before")}
    eq(sorted(before), ["m1:before:30:31", "m1:before:36:31-37"], "before: a prerequisite and an any-of all away")
    eq(before["m1:before:36:31-37"]["any"], True, "before: any-of flagged")
    eq(before["m1:before:30:31"]["from"]["name"], "Other Vale", "before: names the other zone")

    back = {r["id"] for r in rows_of(res, "A", "m1", "back")}
    eq(back, {"m1:back:40:41"}, "back: turned in about 28 away; a near turn-in and an any-of give no row")

    crumb = {r["id"] for r in rows_of(res, "A", "m1", "crumb")}
    eq(crumb, {"m1:crumb:51:50", "m1:crumb:33:32"}, "crumb: only the lead-ins that start on another map")

    facts = res["quests"]["A"]
    ok("10" in facts and facts["10"]["name"] == "Exception Lone", "quest facts carried for every quest a row names")
    eq(res["quests"]["H"]["15"]["side"], "H", "quest facts keep the side")
    eq(res["quests"]["A"].get("16"), None, "quests no row names are not carried")

    # the ownership tie: two hubs with two quests each in one area own it together
    D2 = world()
    Q = D2["quests"]["A"]
    for i in list(Q):
        if 10 <= int(Q[i]["id"]) <= 20:
            del Q[i]
    Q["3"]["starts"] = {"npc": [110], "object": [], "item": []}
    Q["4"] = quest(4, "Area Four", 110, 11, objectives=kill(202))
    res2, _ = C.build(D2)
    al = sorted((r["quests"][0], tuple(r["other"]), r["hub"]["who"]) for r in rows_of(res2, "A", "m1", "also"))
    eq(al, [(1, (3, 4), "npc 110"), (2, (3, 4), "npc 110"), (3, (1, 2), "npc 101"), (4, (1, 2), "npc 101")],
       "tie: each tied hub owns the area and the other's quests are its exceptions")

    # a single quest of a hub makes no area
    D3 = world()
    for i in ("2", "3"):
        D3["quests"]["A"][i]["objectives"] = kill(204)
    res3, _ = C.build(D3)
    eq(rows_of(res3, "A", "m1", "also"), [], "one hub quest in a place: no area, no row")


def places():
    pts = blob(10, 10, 9)
    eq(len(C.places_of_points(pts)), 1, "one knot is one place")
    eq(C.places_of_points(spread()), [], "a spread target has no place")
    two = blob(10, 10, 9) + blob(60, 60, 9)
    eq(len(C.places_of_points(two)), 2, "two camps are two places")
    small = blob(10, 10, 20) + [[80, 80]]
    eq(len(C.places_of_points(small)), 1, "a stray point is not a place (under the share)")
    eq(len(C.places_of_points([[5, 5]])), 1, "a single spawn (a named NPC, an object) is a place")
    wide = [[10 + i * 2.5, 50] for i in range(10)]
    eq(C.places_of_points(wide), [], "a line wider than 16 is not a place")
    near = [{"x": 10 + i * 4.0, "y": 10} for i in range(6)]
    areas = C.areas_on_map([(i, p) for i, p in enumerate(near)])
    ok(all(max(p["x"] for _, p in a) - min(p["x"] for _, p in a) <= C.AREA_W for a in areas),
       "an area never grows wider than AREA_W (chains are cut)")
    ok(len(areas) >= 2, "a chain of places 4 apart is cut into several areas")


def notes():
    D = world()
    res, _ = C.build(D, {"ADD": {}, "DROP": {}})
    ok(res["A"]["m1"], "empty notes change nothing")
    res, _ = C.build(D, {"DROP": {10: dict(why="test")}})
    ok(all(10 not in r["quests"] and 10 not in r["other"] for z in res["A"].values() for r in z),
       "DROP without row silences the quest everywhere")
    res, _ = C.build(D, {"DROP": {11: dict(why="test", row="m1:also:11:1")}})
    ok(not any(r["id"] == "m1:also:11:1" for r in res["A"]["m1"]), "DROP with a row silences that row")
    ok(any(r["id"] == "m1:also:10:1" for r in res["A"]["m1"]), "... and only that row")
    ok(res["meta"]["dropped"], "dropped rows are listed for the report")
    res, _ = C.build(D, {"ADD": {35: dict(zone="m1", text="A written fact.", side="A")}})
    n = [r for r in res["A"]["m1"] if r["kind"] == "note"]
    eq([(r["id"], r["text"], r["origin"]) for r in n], [("m1:note:35", "A written fact.", "owner")], "ADD makes a note")
    ok(not [r for r in res["H"]["m1"] if r["kind"] == "note"], "ADD for one side only")
    for bad, label in [({"DROP": {999: dict(why="x")}}, "unknown quest in DROP"),
                       ({"DROP": {10: dict(why="x", row="m1:also:10:999")}}, "unknown row in DROP"),
                       ({"DROP": {10: dict()}}, "DROP without a reason"),
                       ({"ADD": {999: dict(zone="m1", text="x")}}, "unknown quest in ADD"),
                       ({"ADD": {10: dict(zone="m9", text="x")}}, "unknown zone in ADD"),
                       ({"ADD": {10: dict(zone="m1", text="x", other=[998])}}, "unknown other quest in ADD"),
                       ({"ADD": {10: dict(zone="m1")}}, "ADD without text")]:
        try:
            C.build(world(), bad)
            ok(False, "fails: " + label)
        except C.ConsiderError as e:
            ok(str(e).startswith("consider_notes."), "fails with a clear message: " + label)
    import consider_notes
    eq(sorted(consider_notes.ADD), [], "the shipped table adds nothing yet")
    eq(sorted(consider_notes.DROP), [], "the shipped table silences nothing yet")


# ------------------------------------------------------------------------------------------------- the real data
# 2026-11-21: 48 quests filed under the new Forever dungeons (kobold-db seed/instances.txt) took their "before"
# rows out of the zones (A 148 -> 144, Darnassus left with none: 43 -> 42 zones; H 146 -> 145, one row gained in
# Stranglethorn: 96078 now needs The Drowned City's 95775, which sits in the dungeon).
# 2026-11-22 (P2-040): 66 quests the data filed under the zone outside a dungeon's door (Gnomeregan, Uldaman,
# Zul'Farrak, Razorfen Kraul) are now that dungeon's, and rows are made for zones only. Rows about them went,
# and a few came (Badlands quests that now need a quest of another place first; one "also").
# The numbers, per side (corrected 2026-11-24 after the wave 2 review: the first note said "12 rows went (8
# lead-ins, 4 before), 5 came", which mixed the two sides and did not add up to PINNED):
#   A  before 148 -> 144 (2026-11-21) -> 143 (P2-040, net -1)   lead-ins 37 -> 29 (-8)   also 123 -> 124 (+1)
#      zones 43 -> 42 (2026-11-21)
#   H  before 146 -> 145 (2026-11-21) -> 146 (P2-040, net +1)   lead-ins 26 -> 24 (-2)   also 104 (no change)
# So 10 lead-in rows went in all (8 Alliance, 2 Horde), and "before" moved by -1 and +1. The lead-in change is
# booked to P2-040 because the 2026-11-21 note records none. Which single rows make up each net change was not
# written down at the time and cannot be recounted without the data of those two days: the nets above are
# the measured numbers, the row-by-row story is not.
# 2026-11-30 (kobold-db ticket P3-055): QuestieDB's data of 2026-11-29 came in. Measured on the data of the day
# before and of that day with this same script, so the data alone moved the numbers:
#   A  also 124 -> 142   before 143 -> 148   lead-ins 29 -> 31   zones 42 -> 43   most in a zone 23 -> 21
#   H  also 104 -> 135   before 146 -> 142   back 36 -> 35   most in a zone 29 -> 31
# The Barrens, Horde: 17 -> 20 "also" rows. What changed underneath: Questie thinned the spawn points of 195
# NPCs on purpose (80,181 points to 70,517), so more objectives now have one tight place and more areas form;
# 232 quests got objectives they did not have, 85 another next quest, 45 another "one of these first". Which
# single rows make up each net change was not recounted.
# 2026-12-13: the kobold-db refreshes of 2026-12-11 to 12-13 (QuestieDB's data updated, the game's records of build
# 71346, the "not in the game yet" marks redone, the unconfirmed instances left out) moved them again; measured with
# this script on today's data, the rows behind each net change not recounted:
#   A  also 142 -> 160   before 148 -> 155   back 23 -> 21   zones 43 -> 42   median 6 -> 8
#   H  also 135 -> 145   before 142 -> 151   back 35 -> 34
# 2026-12-13, Kobold DB's fifth round (data 2026121308): 936 "Assisting Arch Druid Runetotem" ships (Horde, Orgrimmar),
# a breadcrumb to 3761:
#   H  crumb 24 -> 25
PINNED = {
    "A": {"also": 160, "before": 155, "back": 21, "crumb": 31, "zones": 42, "median": 8, "most": 21},
    "H": {"also": 145, "before": 151, "back": 34, "crumb": 25, "zones": 40, "median": 6, "most": 31},
}
WESTFALL_A = [  # also rows of Westfall, Alliance view: (exception, owning hub's giver)
    (9, "Gryan Stoutmantle"), (13, "Farmer Saldean"), (64, "Gryan Stoutmantle"), (103, "Farmer Saldean"),
    (152, "Alba Fairmoon"), (399, "Farmer Saldean"), (78142, "Gryan Stoutmantle"), (92909, "Gryan Stoutmantle"),
]


def real():
    path = C.SHIPPED
    if not os.path.exists(path):
        # Review fix 2026-11-24: with the workshop's data addon there and its list missing, the real-data checks
        # used to be skipped and the test passed; that is a failure now. No workshop at all is still a skip.
        kdb = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(path))))
        if os.path.exists(os.path.join(kdb, "KoboldDB_Quests", "KoboldDB_Quests.toc")):
            ok(False, "the data addon is in %s but its list is missing: %s (run `python build.py` in kobold-db)" % (kdb, path))
        else:
            print("  (%s missing and no data addon beside it: real-data checks skipped)" % path)
        return
    with io.open(path, encoding="utf-8") as f:
        D = json.load(f)
    import consider_notes
    res, datas = C.build(D, consider_notes)
    for side in ("A", "H"):
        per = res[side]
        got = {k: sum(1 for z in per for r in per[z] if r["kind"] == k) for k in ("also", "before", "back", "crumb")}
        sizes = sorted(len(v) for v in per.values())
        got.update(zones=len(per), median=sizes[len(sizes) // 2], most=sizes[-1])
        eq(got, PINNED[side], "real data, %s: counts per kind and per zone (change PINNED on purpose)" % side)
        ok(all(D["zones"][z]["kind"] == "zone" for z in per), "%s: rows only in zones (no dungeon, no raid)" % side)
        ok(all(r["quests"] for z in per.values() for r in z), "%s: every row names its quest" % side)
        ids = [r["id"] for z in per.values() for r in z]
        eq(len(ids), len(set(ids)), "%s: row ids are unique" % side)
        for z in per.values():
            for r in z:
                for i in r["quests"] + r.get("other", []):
                    q = D["quests"][side][str(i)]
                    if q.get("side") and q["side"] != side:
                        ok(False, "%s: %s names quest %s of the other faction" % (side, r["id"], i))
    # the Barrens: no Crossroads area of a dozen quests (the first measurement's false area of 13)
    bar = res["H"]["m1413"]
    also = [r for r in bar if r["kind"] == "also"]
    eq(len(also), 20, "the Barrens, Horde: 20 also rows (17 until QuestieDB's data of 2026-11-29)")
    ok(max(len(r["other"]) for r in also) <= 6, "the Barrens: no area holds more than six quests of one hub")
    ok(not any(r["quests"][0] in (962, 959, 1491, 866) for r in also),
       "the Barrens: Serpentbloom, Trouble at the Docks, Smart Drinks, Root Samples no longer hang on a false area")
    for qid in (867, 878, 899):
        ok(any(r["quests"][0] == qid for r in also), "the Barrens keeps quest %d" % qid)
    eq(len([r for r in res["A"].get("m1413", []) if r["kind"] == "also"]), 0, "the Barrens, Alliance: no also row")
    # Westfall
    wf = sorted((r["quests"][0], r["hub"]["who"]) for r in res["A"]["m1436"] if r["kind"] == "also")
    eq(wf, sorted(WESTFALL_A), "Westfall, Alliance: the also rows and their hubs")
    ok("m1436:back:13:14" in {r["id"] for r in res["A"]["m1436"]}, "Westfall: the People's Militia back row")
    # coverage: a share of quests has a place
    tot, pts, pl = C.coverage(datas["A"])
    ok(0.25 < pl / tot < 0.40, "Alliance: between a quarter and two fifths of quests have a place (%d of %d)"
       % (pl, tot))
    # the script writes both files
    d = tempfile.mkdtemp()
    C.main([path, "--out", d])
    ok(os.path.exists(os.path.join(d, "consider.json")) and os.path.exists(os.path.join(d, "consider-report.md")),
       "the script writes consider.json and the report")
    with io.open(os.path.join(d, "consider.json"), encoding="utf-8") as f:
        back = json.load(f)
    eq(sorted(back), ["A", "H", "meta", "quests"], "consider.json top keys")


def main():
    places()
    made_up()
    notes()
    real()
    print("test_consider: %d checks, %d failed" % (checks, fails))
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
