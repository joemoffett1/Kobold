"""Write tests/lua/wikiquest_expect.lua: what the HTML prototype's data files show for 12 quests (ticket M1-044), for
tests/lua/wikiquest_test.lua to compare the Compendium's quest page models against.

    python tools/wikiquest_expect.py [prototype data folder]

The prototype's data (docs/work/kobolds-compendium/prototype/data, written by its tools/export_db.py from a Kobold DB
snapshot) is read as it is: the quest index (idx_quest.js) and the per-id detail files (quest/NN.js).
"""
import json
import glob
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT = os.path.join(ROOT, "..", "docs", "work", "kobolds-compendium", "prototype", "data")
OUT = os.path.join(ROOT, "tests", "lua", "wikiquest_expect.lua")

# picked by kind: the prototype's sample (a chain with a quest item), choices, a kill quest, a class quest, a quest an
# item starts, a reputation objective with a reputation needed, one marked not in the game yet, both sides, an elite
# quest, a dungeon quest, a kill quest with choices, an endgame chain step
QUESTS = [
    (5096, "the prototype's sample, a chain step with a quest item (Scarlet Diversions)"),
    (33, "reward choices and an item objective with a count (Wolves Across the Border)"),
    (7, "a kill objective (Kobold Camp Cleanup)"),
    (26, "a class quest (A Lesson to Learn)"),
    (2, "started by an item (Sharptalon's Claw)"),
    (1036, "a reputation objective and a reputation needed (Avast Ye, Scallywag)"),
    (3506, "marked not in the game yet (Betrayed)"),
    (10, "for both sides (The Scrimshank Redemption)"),
    (19, "an elite quest (Tharil'zun)"),
    (17, "a dungeon quest (Uldaman Reagent Run)"),
    (9, "kill objectives and choices (The Killing Fields)"),
    (7562, "an endgame chain step (the prototype's Gear and mounts)"),
]


def load(path):
    with open(path, encoding="utf-8") as f:
        s = f.read()
    i = s.index("=", s.index("]")) + 1
    return json.loads(s[i:].strip().rstrip(";"))


def lua(v, ind=""):
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        return "{ " + ", ".join(lua(x, ind) for x in v) + " }"
    if isinstance(v, dict):
        inner = ind + "  "
        parts = [inner + k + " = " + lua(x, inner) for k, x in v.items()]
        return "{\n" + ",\n".join(parts) + "\n" + ind + "}"
    raise TypeError(type(v))


def main():
    data = sys.argv[1] if len(sys.argv) > 1 else DEFAULT
    idx = load(os.path.join(data, "idx_quest.js"))
    rows = {r[0]: dict(zip(idx["cols"], r)) for r in idx["rows"]}
    det = {}
    for f in glob.glob(os.path.join(data, "quest", "*.js")):
        det.update(load(f))
    out = []
    for qid, why in QUESTS:
        r, d = rows[qid], det[str(qid)]
        rew = d.get("reward") or {}
        e = {
            "id": qid, "why": why, "name": r["name"], "level": r["level"], "minLevel": r["minLevel"],
            "side": r["side"], "tag": r["tag"], "notInGame": bool(r["notInGame"]),
            "givers": [n[0] for n in (d.get("starts") or {}).get("npc", [])],
            "giverItems": [n[0] for n in (d.get("starts") or {}).get("item", [])],
            "enders": [n[0] for n in (d.get("ends") or {}).get("npc", [])],
            "objectives": [{"kind": o[0], "id": o[1], "count": o[3] if len(o) > 3 else None}
                           for o in d.get("objectives", [])],
            "items": [x[0] for x in rew.get("items", [])],
            "choices": [x[0] for x in rew.get("choices", [])],
            "money": rew.get("money"),
            "xp": d.get("xp"),
            "rep": [x[0] for x in d.get("rep", [])],
            "classes": r["classes"] or [],
            "minRep": d.get("minRep"),
            "sourceItem": d.get("sourceItem"),
        }
        out.append(e)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- Written by tools/wikiquest_expect.py from the HTML prototype's data (M1-044). Do not edit by hand.\n")
        f.write("return " + lua({"quests": out}) + "\n")
    print("wrote", OUT, len(out), "quests")


if __name__ == "__main__":
    main()
