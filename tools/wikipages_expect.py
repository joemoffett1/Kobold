"""Write tests/lua/wikipages_expect.lua: what the HTML prototype's data files show for 12 creatures and 12 items
(ticket M1-039), for tests/lua/wikipages_test.lua to compare the in-game pages' models against.

    python tools/wikipages_expect.py [prototype data folder]

The prototype's data (docs/work/kobolds-compendium/prototype/data, written by its tools/export_db.py from a Kobold DB
snapshot) is read as it is: the index rows and the per-id detail files (cre/NN.js, item/NN.js, item_quests.js). Each
line's source mark is worked out the way WikiData does (WD.markOf): game -> G, open with a count -> C, open -> F,
open-old -> ~; lines of other labels (qa, last) are left out of the samples (the game does not ship them).
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT = os.path.join(ROOT, "..", "docs", "work", "kobolds-compendium", "prototype", "data")
OUT = os.path.join(ROOT, "tests", "lua", "wikipages_expect.lua")

# picked by kind (the ticket's list): a monster, a quest giver, a vendor, a trainer, a dungeon boss, a skinnable beast,
# a flight master with no drop line (absent from the World part), a rare elite, a pickpocket target, others
CREATURES = [
    (4494, "monster (Scarlet Spellbinder)"),
    (10837, "quest giver (High Executor Derrington)"),
    (12943, "vendor (Werg Thickblade)"),
    (3399, "trainer (Zamja, a cooking trainer)"),
    (639, "dungeon boss (Edwin VanCleef)"),
    (113, "skinnable beast (Stonetusk Boar)"),
    (352, "flight master, no drop line in the World part (Dungar Longdrink)"),
    (448, "rare elite (Hogger)"),
    (116, "pickpocket target (Defias Bandit)"),
    (3715, "many drops (Wrathtail Sea Witch)"),
    (6, "a low monster (Kobold Vermin)"),
    (295, "innkeeper: vendor and quest person (Innkeeper Farley)"),
]
ITEMS = [
    (12784, "weapon (Arcanite Reaper)"),
    (14152, "armour, crafted (Robe of the Archmage)"),
    (16252, "recipe (Formula: Enchant Weapon - Crusader)"),
    (14047, "trade good (Runecloth)"),
    (2318, "trade good, skinned (Light Leather)"),
    (2589, "trade good, dropped (Linen Cloth)"),
    (4496, "container sold by vendors (Small Brown Pouch)"),
    (858, "consumable (Lesser Healing Potion)"),
    (7909, "gem from mining (Aquamarine)"),
    (13482, "reputation item (Recipe: Transmute Air to Fire, Thorium Brotherhood)"),
    (4632, "lockbox (Ornate Bronze Lockbox)"),
    (884, "quest item (Ghoul Rib)"),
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
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
    if isinstance(v, list):
        return "{ " + ", ".join(lua(x, ind) for x in v) + " }"
    if isinstance(v, dict):
        parts = []
        for k, x in v.items():
            if x is None:
                continue
            parts.append(k + " = " + lua(x, ind + "  "))
        return "{ " + ", ".join(parts) + " }"
    raise TypeError(type(v))


def main():
    data = sys.argv[1] if len(sys.argv) > 1 else DEFAULT
    core = load(os.path.join(data, "core.js"))
    labels = core["labels"]
    meta = core.get("meta", {})
    shards = meta.get("shards", {}) if isinstance(meta, dict) else {}
    n_cre, n_item = shards.get("cre", 32), shards.get("item", 32)

    def mark(label, n):
        word = labels[label] if isinstance(label, int) and 0 <= label < len(labels) else None
        if word == "game":
            return "G"
        if word == "open":
            return "C" if n else "F"
        if word == "open-old":
            return "~"
        return None

    def index(name):
        t = load(os.path.join(data, name))
        cols = t["cols"]
        return {r[0]: dict(zip(cols, r)) for r in t["rows"]}

    icre, iitem = index("idx_creature.js"), index("idx_item.js")
    iq = load(os.path.join(data, "item_quests.js"))
    shard_cache = {}

    def detail(folder, n, id_):
        key = "%s/%02d" % (folder, id_ % n)
        if key not in shard_cache:
            shard_cache[key] = load(os.path.join(data, folder, "%02d.js" % (id_ % n)))
        return shard_cache[key].get(str(id_))

    out_c, out_i = [], []
    for cid, why in CREATURES:
        r = icre.get(cid)
        d = detail("cre", n_cre, cid) or {}
        if not r:
            print("creature %d not in the prototype's index: left out" % cid)
            continue
        e = {"id": cid, "why": why, "name": r["name"], "title": r.get("title"), "minLevel": r.get("minLevel"),
             "maxLevel": r.get("maxLevel"), "rank": r.get("rank"), "side": r.get("side")}
        drops = d.get("drops") or {}
        for how in ("kill", "skin", "pick"):
            rows = drops.get(how) or []
            e["n" + how.capitalize()] = len(rows)
            sample = []
            for x in rows:
                m = mark(x[5], x[4])
                if m is None:
                    continue
                sample.append({"item": x[0], "chance": x[3], "n": x[4], "mark": m})
                if len(sample) >= 12:
                    break
            e[how] = sample
        sells = d.get("sells") or []
        e["nSells"] = len(sells)
        e["sells"] = [{"item": x[0], "price": x[3], "stock": x[4], "mark": mark(x[5], None)} for x in sells[:12]
                      if mark(x[5], None)]
        e["nTeaches"] = len(d.get("teaches") or [])
        q = d.get("quests") or {}
        for role in ("starts", "ends", "objective"):
            e[role] = [x[0] for x in (q.get(role) or [])]
        e["dialogue"] = bool(d.get("text") and (d["text"].get("pages") or d["text"].get("says") or d["text"].get("options")))
        e["zones"] = len(d.get("where") or [])
        out_c.append(e)
    seen = set()
    for iid, why in ITEMS:
        if why is None or iid in seen:
            continue
        seen.add(iid)
        r = iitem.get(iid)
        d = detail("item", n_item, iid) or {}
        if not r:
            print("item %d not in the prototype's index: left out" % iid)
            continue
        e = {"id": iid, "why": why, "name": r["name"], "quality": r.get("quality"), "class": r.get("class"),
             "subclass": r.get("subclass"), "itemLevel": r.get("itemLevel"), "reqLevel": r.get("reqLevel"),
             "sell": d.get("sell"), "buy": d.get("buy"), "stack": d.get("stack"), "bind": d.get("bind")}
        db = d.get("droppedBy") or {}
        e["nDropped"] = db.get("n", 0)
        sample = []
        for x in db.get("rows") or []:
            m = mark(x[5], x[4])
            if m is None or x[0] not in ("kill", "skin", "pick"):
                continue
            sample.append({"how": x[0], "id": x[1], "chance": x[3], "n": x[4], "mark": m})
            if len(sample) >= 12:
                break
        e["drops"] = sample
        sb = d.get("soldBy") or {}
        e["nSold"] = sb.get("n", 0)
        e["sold"] = [{"npc": x[0], "stock": x[2], "mark": mark(x[3], None)} for x in (sb.get("rows") or [])[:12]
                     if mark(x[3], None)]
        e["made"] = [m[0] for m in (d.get("madeBy") or [])]
        ui = d.get("usedIn") or {}
        e["nUsed"] = ui.get("n", 0) if isinstance(ui, dict) else len(ui)
        qq = iq.get(str(iid)) if isinstance(iq, dict) else None
        if isinstance(qq, dict):
            e["reward"] = list(qq.get("reward") or [])
            e["need"] = list(qq.get("need") or [])
            e["starts"] = list(qq.get("starts") or [])
        rep = d.get("rep")
        if rep:
            e["repFaction"], e["repStanding"] = rep[0], rep[2]
        out_i.append(e)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- tests/lua/wikipages_expect.lua: written by tools/wikipages_expect.py from the HTML prototype's data\n")
        f.write("-- (docs/work/kobolds-compendium/prototype/data, %s). Do not edit: run the script again.\n" %
                (meta.get("snapshot") or meta.get("db") or "its snapshot") if isinstance(meta, dict) else "")
        f.write("return {\n  creatures = {\n")
        for e in out_c:
            f.write("    " + lua(e) + ",\n")
        f.write("  },\n  items = {\n")
        for e in out_i:
            f.write("    " + lua(e) + ",\n")
        f.write("  },\n}\n")
    print("wrote %s: %d creatures, %d items" % (OUT, len(out_c), len(out_i)))
    for e in out_c:
        print("  creature %d %s: kill %d skin %d pick %d sells %d teaches %d quests %d/%d/%d" % (
            e["id"], e["name"], e["nKill"], e["nSkin"], e["nPick"], e["nSells"], e["nTeaches"], len(e["starts"]),
            len(e["ends"]), len(e["objective"])))
    for e in out_i:
        print("  item %d %s: dropped %d sold %d made %d used %d" % (e["id"], e["name"], e["nDropped"], e["nSold"],
                                                                   len(e["made"]), e["nUsed"]))


if __name__ == "__main__":
    main()
