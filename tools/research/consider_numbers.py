"""Numbers for notes/quests-to-consider.md: how many "consider" entries each rule would give per zone.

    python tools/research/consider_numbers.py [zone key ...]     # default examples: m1436 (Westfall), m1413 (The Barrens)

Reads the kobold-db workshop's live out/quests/shipped.json (what the data build packed; the workshop is the
environment variable KOBOLD_DB, else ../kobold-db). Research only: nothing is written, nothing is shipped.
"""
import io
import json
import os
import statistics
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
NEAR = 5.0        # map units (percent of the zone map): "the same spot"
FAR = 15.0        # map units: "a walk"


def load():
    kobold_db = os.path.abspath(os.environ.get('KOBOLD_DB') or os.path.join(os.path.dirname(ROOT), 'kobold-db'))
    path = os.path.join(kobold_db, 'out', 'quests', 'shipped.json')
    if not os.path.exists(path):
        sys.exit('consider_numbers: %s not found: set KOBOLD_DB or build the data in kobold-db' % path)
    with io.open(path, encoding='utf-8') as f:
        return json.load(f)


def first_place(rec):
    """(map, x, y) of the first spawn of an NPC or object record, or None."""
    if not rec:
        return None
    for m, pts in sorted((rec.get('spawns') or {}).items(), key=lambda kv: -len(kv[1])):
        if pts:
            return int(m), pts[0][0], pts[0][1]
    return None


def place_of(ids, D, side):
    for kind in ('npc', 'object'):
        for i in (ids or {}).get(kind) or []:
            p = first_place(D[kind + 's'][side].get(str(i)))
            if p:
                return p
    return None


def work(q, D, side):
    """{map: (x, y, n)}: where the quest's objectives are, the middle of the known spots per map."""
    pts = {}

    def add(rec):
        for m, ps in ((rec or {}).get('spawns') or {}).items():
            pts.setdefault(int(m), []).extend(ps)

    for o in q.get('objectives') or []:
        k, i = o.get('kind'), str(o.get('id'))
        if k == 'npc':
            add(D['npcs'][side].get(i))
        elif k == 'object':
            add(D['objects'][side].get(i))
        elif k == 'item':
            it = D['items'][side].get(i) or {}
            for n in it.get('drops') or []:
                add(D['npcs'][side].get(str(n if not isinstance(n, list) else n[0])))
            for n in it.get('objects') or []:
                add(D['objects'][side].get(str(n)))
    total = sum(len(v) for v in pts.values())
    out = {}
    for m, ps in pts.items():
        if len(ps) * 10 >= total * 3:          # a map with at least 30% of the spots
            out[m] = (statistics.median(p[0] for p in ps), statistics.median(p[1] for p in ps), len(ps))
    return out


def dist(a, b):
    return ((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2) ** 0.5


def chain_root(q, Q, seen=None):
    seen = seen or set()
    while True:
        pre = (q.get('preAll') or []) + (q.get('preAny') or []) + ([q['parent']] if q.get('parent') else [])
        pre = [p for p in pre if str(p) in Q and p not in seen]
        if not pre:
            return q['id']
        seen.add(q['id'])
        q = Q[str(pre[0])]


def analyse(D, side):
    Q = D['quests'][side]
    zmap = {z['key']: z.get('map') for z in D['zones'].values()}
    res = {}
    info = {}
    for q in Q.values():
        info[q['id']] = {'giver': place_of(q.get('starts'), D, side), 'ender': place_of(q.get('ends'), D, side),
                         'work': work(q, D, side), 'root': chain_root(q, Q)}

    def bucket(z):
        return res.setdefault(z, {'before': [], 'bring': [], 'spot': [], 'back': [], 'crumb': [], 'leaves': []})

    # 1. "before": a quest of this zone needs a quest whose home is another zone
    for q in Q.values():
        for p in (q.get('preAll') or []) + (q.get('preAny') or []):
            pq = Q.get(str(p))
            if pq and pq.get('home') != q.get('home') and (pq.get('home') or '').startswith('m') \
                    and (q.get('home') or '').startswith('m'):
                bucket(q['home'])['before'].append((q['id'], p))
    # 2. "bring": started on another map, done on this zone's map
    by_map = {}
    for q in Q.values():
        g = info[q['id']]['giver']
        for m, w in info[q['id']]['work'].items():
            by_map.setdefault(m, []).append((q, w))
            if g and g[0] != m and len(info[q['id']]['work']) == 1:
                bucket('m%d' % m)['bring'].append((q['id'], g[0]))
    # 3. "spot": quests done within NEAR of each other, from different givers or chains, none needing another
    # 4. "back": B needs A, both done at the same spot, and A is turned in a walk away
    for m, lst in by_map.items():
        lst = [x for x in lst if not (x[0].get('special') or 0) % 2 == 1]        # repeatables out
        groups = []
        for q, w in lst:
            hit = [g for g in groups if any(dist(w, w2) <= NEAR for _, w2 in g)]
            new = [(q, w)]
            for g in hit:
                new.extend(g)
                groups.remove(g)
            groups.append(new)
        for g in groups:
            roots = {info[q['id']]['root'] for q, _ in g}
            givers = {info[q['id']]['giver'] and (round(info[q['id']]['giver'][1]), round(info[q['id']]['giver'][2]))
                      for q, _ in g}
            if len(g) >= 2 and len(roots) >= 2:
                bucket('m%d' % m)['spot'].append(([q['id'] for q, _ in g], len(givers)))
            ids = {q['id']: w for q, w in g}
            for q, w in g:
                for p in (q.get('preAll') or []) + (q.get('preAny') or []):
                    if p in ids:
                        e = info[p]['ender']
                        if e and e[0] == m and dist((e[1], e[2]), w) >= FAR:
                            bucket('m%d' % m)['back'].append((p, q['id'], round(dist((e[1], e[2]), w))))
    # 5. "crumb": a quest of this zone has a lead-in quest that starts on another map (lost once the quest is taken)
    for q in Q.values():
        for b in q.get('breadcrumbs') or []:
            bq = Q.get(str(b))
            if bq and (q.get('home') or '').startswith('m'):
                g = info[b]['giver']
                if g and 'm%d' % g[0] != q['home']:
                    bucket(q['home'])['crumb'].append((q['id'], b))
    # 6. "leaves": turned in on another map than the zone's
    for q in Q.values():
        e, h = info[q['id']]['ender'], q.get('home') or ''
        if e and h.startswith('m') and zmap.get(h) and e[0] != zmap[h]:
            bucket(h)['leaves'].append((q['id'], e[0]))
    return res, info


def main(argv):
    D = load()
    names = {z['key']: z['name'] for z in D['zones'].values()}
    show = argv or ['m1436', 'm1413']
    for side in ('A', 'H'):
        res, info = analyse(D, side)
        Q = D['quests'][side]
        zones = [z for z in res if z.startswith('m') and D['zones'].get(z, {}).get('kind') == 'zone']
        known = sum(1 for i in info.values() if i['work'])
        print('== %s view: %d quests, %d with a known objective place (%d%%), %d zones with an entry'
              % (side, len(Q), known, 100 * known // len(Q), len(zones)))
        for k, label in (('before', 'needs a quest from another zone first'), ('bring', 'started elsewhere, done here'),
                         ('spot', 'done at the same spot (groups)'), ('back', 'sent back to the same spot'),
                         ('crumb', 'has a lead-in quest elsewhere'), ('leaves', 'turned in outside the zone')):
            per = sorted(len(res[z][k]) for z in zones)
            if per:
                print('   %-42s total %5d   per zone: median %d, most %d' % (label, sum(per), per[len(per) // 2], per[-1]))
        for z in show:
            if z not in res:
                continue
            r = res[z]
            print('   -- %s (%s)' % (names.get(z, z), z))
            nm = lambda i: '%s [%d]' % (Q[str(i)]['name'], Q[str(i)]['level'] or 0) if str(i) in Q else str(i)
            for a, b in r['before'][:6]:
                print('      before: %s needs %s (%s)' % (nm(a), nm(b), names.get(Q[str(b)].get('home'), '?')))
            for a, m in r['bring'][:6]:
                print('      bring:  %s starts in %s' % (nm(a), names.get('m%d' % m, m)))
            for ids, givers in sorted(r['spot'], key=lambda x: -len(x[0]))[:4]:
                print('      spot:   %d quests, %d givers: %s' % (len(ids), givers, '; '.join(nm(i) for i in ids[:6])))
            for a, b, d in r['back'][:6]:
                print('      back:   %s then %s (turn-in %d units away)' % (nm(a), nm(b), d))
            for a, b in r['crumb'][:4]:
                print('      crumb:  %s <- %s' % (nm(a), nm(b)))
            print('      leaves: %d quests' % len(r['leaves']))


# ---------------------------------------------------------------- the owner's rule (2026-11-17): exceptions only
# "say a quest hub has a lot of do x here stuff and then theres another quest giver in another location that also
#  gives quests in that area you'd want to put that quest as a quest to consider before starting to complete the
#  others". So: an AREA is where one hub's quests are done (2 or more of them within NEAR); the hub with the most
#  quests there owns it; a quest done there that is picked up anywhere else is the exception.
HUB = 6.0         # map units: givers this close are one hub (Model.HUB_RANGE)
LEVELS = 5        # an exception is within this many levels of the area's quests


def exceptions(D, side):
    Q = D['quests'][side]
    info = {}
    for q in Q.values():
        if q.get('side') and q['side'] != side:
            continue
        if (q.get('special') or 0) % 2 == 1:
            continue
        w = work(q, D, side)
        if len(w) != 1:
            continue
        m, pt = next(iter(w.items()))
        info[q['id']] = {'q': q, 'map': m, 'w': pt, 'giver': place_of(q.get('starts'), D, side)}
    out = {}
    by_map = {}
    for i in info.values():
        by_map.setdefault(i['map'], []).append(i)
    for m, lst in by_map.items():
        # hubs: givers on this map, single-link within HUB
        hubs = []
        for i in lst:
            g = i['giver']
            if not g or g[0] != m:
                i['hub'] = None
                continue
            hit = [h for h in hubs if any(dist((g[1], g[2]), p) <= HUB for p in h['pts'])]
            h = {'pts': [(g[1], g[2])], 'quests': []}
            for o in hit:
                h['pts'] += o['pts']
                h['quests'] += o['quests']
                hubs.remove(o)
            h['quests'].append(i)
            hubs.append(h)
        for n, h in enumerate(hubs):
            for i in h['quests']:
                i['hub'] = n
        # areas: quests done within NEAR of each other (single-link over every quest done on this map)
        areas = []
        for i in lst:
            hit = [a for a in areas if any(dist(i['w'], o['w']) <= NEAR for o in a)]
            a = [i]
            for o in hit:
                a += o
                areas.remove(o)
            areas.append(a)
        rows = []
        for a in areas:
            per = {}
            for i in a:
                if i['hub'] is not None:
                    per.setdefault(i['hub'], []).append(i)
            if not per:
                continue
            owner, mine = max(per.items(), key=lambda kv: len(kv[1]))
            if len(mine) < 2:
                continue
            ids = {i['q']['id'] for i in a}
            lv = sorted(i['q']['level'] or 0 for i in mine)[len(mine) // 2]
            for i in a:
                if i['hub'] == owner:
                    continue
                q = i['q']
                pre = set((q.get('preAll') or []) + (q.get('preAny') or []))
                if pre & ids or abs((q['level'] or 0) - lv) > LEVELS:
                    continue                      # a follow-up of the area's own quests, or far off in level
                rows.append({'quest': q['id'], 'with': [x['q']['id'] for x in mine], 'giver': i['giver'],
                             'elsewhere': i['hub'] is None})
        if rows:
            out['m%d' % m] = rows
    return out


def main2(argv):
    D = load()
    names = {z['key']: z['name'] for z in D['zones'].values()}
    show = argv or ['m1436', 'm1413']
    for side in ('A', 'H'):
        ex = exceptions(D, side)
        Q = D['quests'][side]
        zones = [z for z in ex if D['zones'].get(z, {}).get('kind') == 'zone']
        per = sorted(len(ex[z]) for z in zones)
        print('== %s: exceptions in %d zones, total %d, per zone median %d, most %d; picked up in another zone: %d'
              % (side, len(zones), sum(per), per[len(per) // 2] if per else 0, per[-1] if per else 0,
                 sum(1 for z in zones for r in ex[z] if r['elsewhere'])))
        nm = lambda i: '%s [%d]' % (Q[str(i)]['name'], Q[str(i)]['level'] or 0)
        for z in show:
            for r in ex.get(z, []):
                g = r['giver']
                where = ('%s' % names.get('m%d' % g[0], g[0])) if g and r['elsewhere'] else ('%.0f, %.0f' % (g[1], g[2]) if g else 'giver not placed')
                print('   %s: %s (picked up: %s) is done where %d quests of one hub are: %s'
                      % (names.get(z, z), nm(r['quest']), where, len(r['with']), '; '.join(nm(i) for i in r['with'][:4])))


if __name__ == '__main__':
    if '--exceptions' in sys.argv:
        main2([a for a in sys.argv[1:] if a != '--exceptions'])
        sys.exit(0)
    main(sys.argv[1:])
