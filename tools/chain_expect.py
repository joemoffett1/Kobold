"""Write tests/lua/chainline_expect.lua: the HTML prototype's chain for every quest of its index (ticket M1-056), for
tests/lua/chainline_test.lua to compare Candle's quest-page chain (Chains.line, Box.chainBlocks) against.

    python tools/chain_expect.py [prototype data folder]

The prototype (docs/work/kobolds-compendium/prototype/compendium.html, `chain(id)`, approved by the owner) builds a
quest's chain from its quest index (idx_quest.js, written by its tools/export_db.py from a Kobold DB snapshot): back
along `pre` (the first of the quest's preAll then preAny), forward along `next`, each quest once. The same is done here
on the same file, for every quest id (STRIDE 1: the whole set, as the review of M1-056 asked; it was every 6th).
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT = os.path.join(ROOT, "..", "docs", "work", "kobolds-compendium", "prototype", "data")
OUT = os.path.join(ROOT, "tests", "lua", "chainline_expect.lua")
NAMED = [5096, 5093, 5098, 5228, 838, 5511, 105, 9122, 9033, 7, 2, 33, 7562]
STRIDE = 1


def load(path):
    with open(path, encoding="utf-8") as f:
        s = f.read()
    i = s.index("=", s.index("]")) + 1
    return json.loads(s[i:].strip().rstrip(";"))


def chain(m, qid):
    """compendium.html's chain(id), as written there."""
    q = m.get(qid)
    if not q:
        return None
    seen, back, c = {qid}, [], q
    while c and c["pre"] is not None and c["pre"] in m and c["pre"] not in seen:
        c = m[c["pre"]]
        seen.add(c["id"])
        back.insert(0, c["id"])
    fwd, c = [], q
    while c and c["next"] is not None and c["next"] in m and c["next"] not in seen:
        c = m[c["next"]]
        seen.add(c["id"])
        fwd.append(c["id"])
    return back + [qid] + fwd


def main(argv):
    data = argv[1] if len(argv) > 1 else DEFAULT
    idx = load(os.path.join(data, "idx_quest.js"))
    cols = idx["cols"]
    m = {}
    for r in idx["rows"]:
        rec = dict(zip(cols, r))
        m[rec["id"]] = rec
    ids = sorted(m)
    pick = sorted(set(ids[::STRIDE]) | {x for x in NAMED if x in m})
    lines = ["-- Written by tools/chain_expect.py from the HTML prototype's quest index (M1-056). Do not edit by hand.",
             "-- [quest id] = the prototype's chain through it (quest ids in order); quests in no chain are left out.",
             "return {"]
    n = 0
    for qid in pick:
        c = chain(m, qid)
        if c and len(c) > 1:
            lines.append("  [%d] = { %s }," % (qid, ", ".join(str(x) for x in c)))
            n += 1
    lines.append("}")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print("chain_expect: %d quests sampled, %d with a chain -> %s" % (len(pick), n, OUT))


if __name__ == "__main__":
    main(sys.argv)
