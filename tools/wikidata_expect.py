"""tools/wikidata_expect.py: the 20 creature and 20 item spot checks of tests/lua/wikidata_test.lua (ticket M1-037),
read from a Kobold DB snapshot (read-only) and written as tests/lua/wikidata_expect.lua.

    python tools/wikidata_expect.py [snapshot.sqlite]

Default snapshot: the newest file in ../kobold-db/out/snap by name. Standard library only. The ids are picked by rule
(the biggest droppers, vendors, trainers, quest givers, ...), so the same snapshot gives the same file. The test pins
them loosely (names and levels exactly; counts within a quarter; at least 80 % of the sampled members present), so a
data refresh of Kobold DB does not break it; the exact check is the test's own, against the shipped files. Six drop
lines an id are pinned with their rate and mark (C counted, F seen in Forever, G read in game, ~ the original game's),
and for an item's droppers the name of what drops it, looked up by its kind.

Gathering lines (EG Link's, how = 'spell<id>') name a creature or an object by the spell. Worked out here from the
spell's NAME in SQLite (WikiData.lua does it by spell id, so the two do not share a mistake): Skinning and Pick Pocket
-> a creature; a name starting "Open" or "Unlock" -> an object; anything else (Mining, Herbalism, quest spells) -> an
object when the id is in the object table, else a creature when it is in the npc table, else an object.
"""
import json
import os
import sqlite3
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SNAP = os.path.join(ROOT, "..", "kobold-db", "out", "snap")


def newest_snapshot():
    names = sorted(n for n in os.listdir(SNAP) if n.endswith(".sqlite"))
    if not names:
        sys.exit("wikidata_expect: no snapshot in " + SNAP)
    return os.path.join(SNAP, names[-1])

OUT = os.path.join(ROOT, "tests", "lua", "wikidata_expect.lua")
SAMPLE = 6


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
        return "{ " + ", ".join("%s = %s" % (k, lua(x)) for k, x in v.items()) + " }"
    raise TypeError(type(v))


def first(c, sql, args=()):
    r = c.execute(sql, args).fetchone()
    return r[0] if r else None


def quest_links(c):
    """npc / item -> [(quest, role)] from the quest table (the Alliance view)."""
    npc, item = {}, {}
    for qid, starts, ends, objs, need, src, reward in c.execute(
            "select id, starts, ends, objectives, need_items, source_item, reward from quest"):
        def put(t, i, role):
            if i is None:
                return
            lst = t.setdefault(i, [])
            if (qid, role) not in lst:
                lst.append((qid, role))
        s = json.loads(starts or "{}")
        e = json.loads(ends or "{}")
        for i in s.get("npc") or []:
            put(npc, i, "starts")
        for i in s.get("item") or []:
            put(item, i, "starts")
        for i in e.get("npc") or []:
            put(npc, i, "ends")
        for o in json.loads(objs or "[]"):
            if o.get("kind") in ("npc", "credit"):
                put(npc, o.get("id"), "objective")
            elif o.get("kind") == "item":
                put(item, o.get("id"), "objective")
        for i in json.loads(need or "[]"):
            put(item, i, "need")
        if src:
            put(item, src, "given")
        r = json.loads(reward or "null") or {}
        for x in r.get("items") or []:
            put(item, x[0] if isinstance(x, list) else x, "reward")
        for x in r.get("choices") or []:
            put(item, x[0] if isinstance(x, list) else x, "choice")
    return npc, item


def pick_creatures(c, qnpc):
    picks = []
    # a creature the database leaves out (not seen in Forever, junk) is never a spot check: the page does not show
    # it (re-pinned 2026-12-13 on snapshot kobold-2026-12-13h: Anachronos 15192 is left out)
    hidden = _hidden_npcs(c)

    def add(ids, why):
        for i in ids:
            if i is not None and i not in hidden and i not in [p[0] for p in picks] and first(c, "select 1 from npc where id=?", (i,)):
                picks.append((i, why))
                return

    def many(sql, n, why):
        for (i,) in c.execute(sql).fetchall()[: n * 3]:
            if len([p for p in picks if p[1] == why]) >= n:
                break
            add([i], why)

    many("select source_id from drops where how='kill' group by source_id order by count(*) desc, source_id", 3, "kill drops")
    many("select source_id from drops where how='skin' group by source_id order by count(*) desc, source_id", 1, "skinning")
    many("select source_id from drops where how='pick' group by source_id order by count(*) desc, source_id", 1, "pockets")
    add([113], "skinned in Forever, filed under the spell (Stonetusk Boar)")
    many("select npc from sells group by npc order by count(*) desc, npc", 2, "vendor")
    many("select npc from sells where label='game' group by npc order by count(*) desc, npc", 1, "vendor read in game")
    many("select npc from teaches where label!='open-old' group by npc order by count(*) desc, npc", 2, "trainer")
    many("select t.npc from teaches t join trainer r on r.npc=t.npc where r.kind='class' and t.label!='open-old' "
         "group by t.npc order by count(*) desc, t.npc", 1, "class trainer")
    givers = sorted(qnpc, key=lambda i: (-len([1 for q, r in qnpc[i] if r == "starts"]), i))
    for i in givers[:9]:
        if len([p for p in picks if p[1] == "quest giver"]) >= 2:
            break
        add([i], "quest giver")
    add([3143], "quest giver (Cutting Teeth)")
    add([823], "quest target (Garrick Padfoot)")
    objs = sorted([i for i in qnpc if any(r == "objective" for q, r in qnpc[i])],
                  key=lambda i: (-len(qnpc[i]), i))
    add(objs[:5], "quest objective")
    many("select cast(substr(key, 3) as integer) from npc_text where key like 'n:%' and says is not null and says != '' "
         "order by cast(substr(key, 3) as integer)", 1, "dialogue")
    many("select n.id from npc n where n.rank=3 and exists (select 1 from drops d where d.how='kill' and d.source_id=n.id) "
         "order by n.id", 1, "boss")
    many("select n.id from npc n where n.rank=4 and exists (select 1 from drops d where d.how='kill' and d.source_id=n.id) "
         "order by n.id", 1, "rare")
    many("select n.id from npc n where n.rank=1 order by n.id", 1, "elite")
    for i, why in [(4494, "prototype monster"), (10837, "prototype quest giver"), (12943, "prototype vendor"), (3098, "objective")]:
        if len(picks) < 20:
            add([i], why)
    return picks[:20]


def pick_items(c, qitem):
    picks = []
    hidden = _hidden_items(c)       # as the creatures: a left-out or junk item is never a spot check

    def add(i, why):
        if i is not None and i not in hidden and i not in [p[0] for p in picks] and first(c, "select 1 from item where id=?", (i,)):
            picks.append((i, why))

    for i, why in [(2589, "Linen Cloth"), (7909, "Aquamarine (most droppers)"), (117, "Tough Jerky (sold)"),
                   (2318, "Light Leather (skinned, used)"), (182, "Garrick's Head (quest item)"), (4306, "Silk Cloth"),
                   (159, "Refreshing Spring Water (most vendors)"), (2320, "Coarse Thread (reagent)")]:
        add(i, why)
    add(first(c, "select item from drops where how='item' group by item order by count(*) desc, item"), "from containers")
    add(first(c, "select item from drops where how='object' group by item order by count(*) desc, item"), "from objects")
    add(first(c, "select item from drops where how='fish' group by item order by count(*) desc, item"), "fished")
    add(first(c, "select item from drops where how like 'spell%' group by item order by count(*) desc, item"), "gathered")
    for (i,) in c.execute("select r.item from recipe_item r join sells s on s.item=r.item group by r.item "
                          "order by count(*) desc, r.item limit 2"):
        add(i, "recipe item sold")
    add(first(c, "select r.item from recipe_item r join drops d on d.item=r.item group by r.item "
                 "order by count(*) desc, r.item"), "recipe item dropped")
    add(first(c, "select item from recipe where item is not null group by item having count(*) > 1 order by item"),
        "made by two crafts")
    # the first n of each kind the page shows (left-out and junk items skipped before counting)
    rewards = sorted([i for i in qitem if i not in hidden and any(r in ("reward", "choice") for q, r in qitem[i])],
                     key=lambda i: (-len(qitem[i]), i))
    for i in rewards[:3]:
        add(i, "quest reward")
    starts = sorted([i for i in qitem if i not in hidden and any(r == "starts" for q, r in qitem[i])])
    for i in starts[:2]:
        add(i, "starts a quest")
    needs = sorted([i for i in qitem if i not in hidden and any(r == "need" for q, r in qitem[i])])
    for i in needs[:2]:
        add(i, "needed for a quest")
    return picks[:20]


GROUP = {"Skinning": "skin", "Pick Pocket": "pick", "Mining": "mine", "Herbalism": "herb", "Herb Gathering": "herb"}


class Kinds:
    """how a drop line is shown: the group (kill, skin, pick, mine, herb, open, spell, item, object, fish), the spell,
    and the holder kind of its id"""

    def __init__(self, c):
        self.c = c
        self.names = {}
        self.objects = {r[0]: r[1] for r in c.execute("select id, name from object")}
        self.npcs = {r[0]: r[1] for r in c.execute("select id, name from npc")}

    def spell_name(self, spell):
        if spell not in self.names:
            self.names[spell] = first(self.c, "select name from spell where id=?", (spell,)) or ""
        return self.names[spell]

    def of(self, how, source_id):
        if not how.startswith("spell"):
            holder = {"kill": "creature", "skin": "creature", "pick": "creature", "object": "object",
                      "item": "item", "fish": "zone"}.get(how)
            return how, None, holder
        spell = int(how[5:])
        name = self.spell_name(spell)
        group = GROUP.get(name)
        if name.startswith("Open") or name.startswith("Unlock"):
            group = "open"
        group = group or "spell"
        if group in ("skin", "pick"):
            holder = "creature"
        elif group == "open":
            holder = "object"
        elif source_id in self.objects:
            holder = "object"
        elif source_id in self.npcs:
            holder = "creature"
        else:
            holder = "object"
        return group, spell, holder

    def name(self, holder, i):
        if holder == "creature":
            return self.npcs.get(i)
        if holder == "object":
            return self.objects.get(i)
        return None


def mark(label, n):
    if label == "open-old":
        return "~"
    if label == "game":
        return "G"
    if label == "open":
        return "C" if n else "F"
    return None


def creature(c, i, why, qnpc, kinds):
    n = c.execute("select name, min_level, max_level, rank from npc where id=?", (i,)).fetchone()
    maps = sorted(r[0] for r in c.execute("select distinct map from spawn where kind='npc' and id=?", (i,)))
    drops = []
    for item_id, how, chance, label, count in c.execute(
            "select item, how, chance, label, n from drops where source_id=? and (how in ('kill','skin','pick') "
            "or how like 'spell%') order by chance is null, chance desc, item, how", (i,)):
        group, spell, holder = kinds.of(how, i)
        if holder == "creature":
            drops.append((item_id, group, spell, chance, mark(label, count)))
    sells = [r[0] for r in c.execute("select item from sells where npc=? order by item", (i,))]
    teach = [r[0] for r in c.execute("select spell from teaches where npc=? and label!='open-old' order by spell", (i,))]
    qs = qnpc.get(i, [])
    dlg = first(c, "select 1 from npc_text where key=?", ("n:%d" % i,)) is not None
    return {
        "id": i, "why": why, "name": n[0], "minLevel": n[1], "maxLevel": n[2], "rank": n[3], "maps": maps,
        "drops": len(drops), "dropItems": [d[0] for d in drops[:SAMPLE]],
        "dropRates": [{"item": d[0], "how": d[1], "spell": d[2], "chance": d[3], "mark": d[4]} for d in drops[:SAMPLE]],
        "gathered": len([d for d in drops if d[1] != "kill"]),
        "sells": len(sells), "sellItems": sells[:SAMPLE],
        "teaches": len(teach), "teachSpells": teach[:SAMPLE],
        "quests": len(qs), "questLinks": ["%d:%s" % q for q in qs[:8]],
        "dialogue": dlg,
    }


def item(c, i, why, qitem, kinds):
    r = c.execute("select name, quality, required_level, sell from item where id=?", (i,)).fetchone()
    dropped, inside = [], []
    for how, sid, chance, label, n in c.execute(
            "select how, source_id, chance, label, n from drops where item=? "
            "order by chance is null, chance desc, source_id, how", (i,)):
        group, spell, holder = kinds.of(how, sid)
        row = (group, sid, spell, chance, mark(label, n), holder, kinds.name(holder, sid))
        (inside if group in ("item", "object", "open") else dropped).append(row)
    sold = [x[0] for x in c.execute("select npc from sells where item=? order by npc", (i,))]
    made = [x[0] for x in c.execute("select spell from recipe where item=? order by spell", (i,))]
    used = [x[0] for x in c.execute("select spell from recipe_material where item=? order by spell", (i,))]
    teaches = first(c, "select spell from recipe_item where item=?", (i,))
    qs = qitem.get(i, [])
    return {
        "id": i, "why": why, "name": r[0], "quality": r[1], "reqLevel": r[2], "sell": r[3],
        "droppedBy": len(dropped), "dropSources": [d[1] for d in dropped[:SAMPLE]],
        "dropRates": [{"how": d[0], "id": d[1], "spell": d[2], "chance": d[3], "mark": d[4], "holder": d[5],
                       "name": d[6]} for d in dropped[:SAMPLE]],
        "containedIn": len(inside), "containers": [d[1] for d in inside[:SAMPLE]],
        "soldBy": len(sold), "sellers": sold[:SAMPLE],
        "madeBy": made, "usedIn": len(used), "usedSpells": used[:SAMPLE],
        "teaches": teaches,
        "rewardOf": sorted({q for q, role in qs if role in ("reward", "choice")}),
        "neededFor": sorted({q for q, role in qs if role in ("need", "objective")}),
        "startsQuests": sorted({q for q, role in qs if role == "starts"}),
    }


# ---- M1-053: the Compendium part's facts, 12 creatures and 12 items picked by rule (left-out and junk ids skipped)

def _hidden_npcs(c):
    return {r[0] for r in c.execute("select npc from left_out_npc")} | \
        {r[0] for r in c.execute("select id from junk where kind='npc'")}


def _hidden_items(c):
    return {r[0] for r in c.execute("select item from left_out_item")} | \
        {r[0] for r in c.execute("select id from junk where kind='item'")}


def _known_npcs(c):
    """what the part knows a creature by: the npc table, or a name of the search list's (the part's own rule)"""
    listed = {r[0] for r in c.execute("select id from search_row where kind='creature'")}
    return {r[0] for r in c.execute("select id from npc")} | \
        {r[0] for r in c.execute("select npc from npc_name")} & listed


def _bosses(c):
    """the part's bosses (no melee, no cast counts: owner, M1-019-D2): rank 3, or a fight's npcs seen by EG Link"""
    b = {r[0] for r in c.execute("select id from npc where rank = 3")}
    for (v,) in c.execute("select value from source_value where tbl = 'boss_seen' and col = 'npcs'"):
        b |= set(json.loads(v or "[]") or [])
    return b


def pick_compendium_creatures(c):
    hidden = _hidden_npcs(c)
    known = _known_npcs(c)
    picks = []

    def take(sql, n, why):
        got = 0
        for (i,) in c.execute(sql):
            if got >= n:
                break
            if i in hidden or i not in known or i in [p[0] for p in picks]:
                continue
            picks.append((i, why))
            got += 1

    take("select npc from npc_combat where level > 0 group by npc order by count(*) desc, npc", 2, "most levels seen")
    take("select npc from npc_casts group by npc order by count(*) desc, npc", 2, "most spells cast")
    take("select npc from npc_name where npc not in (select id from npc) and name is not null order by npc", 2,
         "name from the part")
    take("select npc from npc_kind where type is not null order by npc", 2, "type known")
    take("select npc from npc_kind where side_fix = 1 order by npc", 1, "side fixed")
    take("select npc from npc_original where armor_doubt is not null order by npc", 1, "armour doubted")
    take("select npc from npc_xp group by npc order by count(*) desc, npc", 1, "most XP rows")
    take("select id from nearest_place where kind='npc' order by dist, id", 1, "nearest place")
    return picks


def compendium_creature(c, i, why, bosses):
    name = first(c, "select name from npc where id=?", (i,)) or first(c, "select name from npc_name where npc=?", (i,))
    k = c.execute("select type, family, side, side_fix, lv_lo, lv_hi, lv_n from npc_kind where npc=?", (i,)).fetchone()
    near = c.execute("select p.name, n.dist from nearest_place n join place p on p.id = n.place "
                     "where n.kind='npc' and n.id=?", (i,)).fetchone()
    combat = {}
    boss = i in bosses
    for lv, health, lo, hi in c.execute("select level, health, melee_low, melee_high from npc_combat where npc=?", (i,)):
        hs = json.loads(health) if health else []
        if boss and not hs:
            continue                    # a boss: health only
        combat[lv] = {"level": lv, "healthMax": max(hs) if hs else None, "meleeLow": None if boss else lo,
                      "meleeHigh": None if boss else hi}
    xp = c.execute("select character_level, creature_level, xp from npc_xp where npc=? "
                   "order by character_level, creature_level limit 1", (i,)).fetchone()
    casts = sorted(r[0] for r in c.execute("select spell from npc_casts where npc=?", (i,)))
    o = c.execute("select armor, armor_doubt, respawn_min, res_fire from npc_original where npc=?", (i,)).fetchone()
    return {
        "id": i, "why": why, "name": name, "boss": boss,
        "type": k and k[0], "family": k and k[1], "sideFixed": bool(k and k[3] == 1),
        "lvLo": k and k[4], "lvHi": k and k[5], "lvN": k and k[6],
        "nearest": near and near[0],
        "combat": [combat[lv] for lv in sorted(combat)],
        "xpRows": first(c, "select count(*) from npc_xp where npc=?", (i,)),
        "xpFirst": xp and {"characterLevel": xp[0], "creatureLevel": xp[1], "xp": xp[2]},
        "casts": casts,
        "armor": None if (not o or o[1]) else o[0], "armorDoubt": bool(o and o[1]),
        "respawnMin": o and o[2], "resFire": o and o[3],
    }


def pick_compendium_items(c):
    hidden = _hidden_items(c)
    picks = []

    def take(sql, n, why):
        got = 0
        for (i,) in c.execute(sql):
            if got >= n:
                break
            if i in hidden or i in [p[0] for p in picks]:
                continue
            picks.append((i, why))
            got += 1

    take("select id from item_tooltip where dps is not null order by dps desc, id", 4, "highest DPS")
    take("select id from item_tooltip where armor is not null order by armor desc, id", 4, "most armour")
    take("select item from item_durability order by players desc, item", 4, "durability seen most")
    return picks


def compendium_item(c, i, why):
    t = c.execute("select armor, dps from item_tooltip where id=?", (i,)).fetchone()
    d = c.execute("select durability, players from item_durability where item=?", (i,)).fetchone()
    return {"id": i, "why": why, "name": first(c, "select name from item where id=?", (i,)),
            "armor": t and t[0], "dps": t and t[1], "durability": d and d[0], "players": d and d[1]}


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else newest_snapshot()
    c = sqlite3.connect("file:%s?mode=ro" % os.path.abspath(path).replace("\\", "/"), uri=True)
    qnpc, qitem = quest_links(c)
    kinds = Kinds(c)
    cs = [creature(c, i, why, qnpc, kinds) for i, why in pick_creatures(c, qnpc)]
    its = [item(c, i, why, qitem, kinds) for i, why in pick_items(c, qitem)]
    lines = ["-- tests/lua/wikidata_expect.lua: generated by tools/wikidata_expect.py from",
             "-- " + os.path.basename(path) + ". Never edit by hand: run the script again.",
             "return {", "  snapshot = %s," % lua(os.path.basename(path)), "  creatures = {"]
    lines += ["    " + lua(x) + "," for x in cs]
    lines += ["  },", "  items = {"]
    lines += ["    " + lua(x) + "," for x in its]
    lines += ["  },", "  -- M1-053: the Compendium part's facts (left-out and junk ids skipped)", "  compendium = {",
              "    creatures = {"]
    bosses = _bosses(c)
    lines += ["      " + lua(compendium_creature(c, i, why, bosses)) + "," for i, why in pick_compendium_creatures(c)]
    lines += ["    },", "    items = {"]
    lines += ["      " + lua(compendium_item(c, i, why)) + "," for i, why in pick_compendium_items(c)]
    lines += ["    },", "  },", "}", ""]
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))
    print("wikidata_expect: %d creatures, %d items -> %s" % (len(cs), len(its), os.path.relpath(OUT, ROOT)))


if __name__ == "__main__":
    main()
