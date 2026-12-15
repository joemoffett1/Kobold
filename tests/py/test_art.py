"""Tests for tools/make_art.py and the shipped KoboldsCandle/Art/*.tga (the map pins' pictures).

    python tests/py/test_art.py

Prints one summary line, exits non-zero on a failure. Split from test_reveal.py on 2026-11-17 (Kobold DB step 1):
the map reveal table and its tests moved to the kobold-db workshop (tests/test_kdb_quests_reveal.py); the pictures
are Candle's own and stayed.
"""
import math
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, 'tools'))
import make_art      # noqa: E402

ADDON = os.path.join(ROOT, 'KoboldsCandle')


class Art(unittest.TestCase):
    def check(self, data, covered_min):
        w, h, bpp, desc, itype, rows = make_art.read_tga(data)
        self.assertEqual(data[0], 0)                       # no image id
        self.assertEqual(data[1], 0)                       # no colour map
        self.assertEqual((itype, w, h, bpp, desc & 0x0f), (2, 64, 64, 32, 8))
        self.assertEqual(len(data), 18 + 64 * 64 * 4)
        px = data[18:]
        self.assertTrue(all(px[i] == 255 and px[i + 1] == 255 and px[i + 2] == 255 for i in range(0, len(px), 4)))
        a = [x for r in rows for x in r]
        self.assertEqual(min(a), 0)
        self.assertEqual(max(a), 255)
        self.assertGreater(sum(a) / 255.0, covered_min)
        self.assertTrue(any(0 < x < 255 for x in a))       # anti-aliased edge
        return rows

    def test_written_files(self):
        for name, cover in (('pin', 600), ('pin_ring', 500), ('dot', 1800), ('sign_kill', 500), ('sign_loot', 700),
                            ('sign_object', 700), ('sign_talk', 800), ('sign_go', 400), ('tomb', 900)):
            p = os.path.join(ADDON, 'Art', name + '.tga')
            self.assertTrue(os.path.exists(p), p)
            with open(p, 'rb') as f:
                data = f.read()
            rows = self.check(data, cover)
            self.assertEqual(rows, make_art.render(make_art.ART_FILES[name]), name + ' is out of date')

    def test_flame_body_and_tip(self):
        rows = make_art.render(make_art.flame)
        self.assertEqual(rows[40][32], 255)               # the body's centre, where the spot is
        self.assertEqual(rows[0][32], 0)
        self.assertEqual(rows[63][32], 0)
        self.assertEqual(rows[32][0], 0)
        top = min(y for y in range(64) if any(rows[y]))
        self.assertLessEqual(top, 6)

    def test_ring_hollow(self):
        rows = make_art.render(make_art.ring)
        self.assertEqual(rows[32][32], 0)
        self.assertEqual(rows[32][4], 255)

    def test_dot_filled_and_round(self):
        rows = make_art.render(make_art.dot)
        self.assertEqual(rows[32][32], 255)               # the centre, where the giver stands
        self.assertEqual(rows[32][4], 0)                  # radius 26: nothing at the edge
        self.assertEqual(rows[0][0], 0)
        self.assertEqual(rows[32][8], 255)

    def test_signs_fit_on_the_disc(self):
        # MARKS2: every sign is centred and clear of the corners (drawn smaller than the disc, it stays on it)
        for name in make_art.SIGNS + ('tomb',):
            rows = make_art.render(make_art.ART_FILES[name])
            ys = [y for y in range(64) if any(rows[y])]
            xs = [x for x in range(64) if any(rows[y][x] for y in range(64))]
            self.assertLessEqual(abs((min(xs) + max(xs)) / 2.0 - 32), 3.5, name + ' is off centre')
            self.assertLessEqual(abs((min(ys) + max(ys)) / 2.0 - 32), 3.5, name + ' is off centre')
            for y in range(64):
                for x in range(64):
                    if rows[y][x] and name != 'tomb':
                        self.assertLessEqual(math.hypot(x + 0.5 - 32, y + 0.5 - 32), 30.5, name + " reaches the corner")

    def test_signs_differ(self):
        seen = set()
        for name in make_art.SIGNS:
            key = tuple(tuple(r) for r in make_art.render(make_art.ART_FILES[name]))
            self.assertNotIn(key, seen, name)
            seen.add(key)

    def test_bottom_left_origin_round_trip(self):
        rows = [[0] * 64 for _ in range(64)]
        rows[0][0] = 200                                   # top left
        w, h, bpp, desc, itype, back = make_art.read_tga(make_art.tga_bytes(rows))
        self.assertEqual(desc & 0x20, 0)
        self.assertEqual(back[0][0], 200)
        self.assertEqual(make_art.tga_bytes(rows)[18 + (63 * 64) * 4 + 3], 200)   # stored in the last row



def main():
    suite = unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__])
    res = unittest.TextTestRunner(verbosity=0, stream=open(os.devnull, 'w', encoding='utf-8')).run(suite)
    for t, why in res.skipped:
        print('SKIPPED %s: %s' % (t.id().split('.', 1)[1], why))
    for t, tb in res.failures + res.errors:
        print('FAILED %s\n%s' % (t.id(), tb))
    bad = len(res.failures) + len(res.errors)
    print('test_art: %d run, %d passed, %d failed, %d skipped' %
          (res.testsRun, res.testsRun - bad - len(res.skipped), bad, len(res.skipped)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
