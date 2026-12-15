"""Write Kobold's Candle's own art (PLAN.md M5; MARKS2): KoboldsCandle/Art/pin, pin_ring, dot, sign_*, tomb (.tga).

    python tools/make_art.py                    write every texture
    python tools/make_art.py --preview <dir>    also write enlarged PNG previews (on a dark backdrop) into <dir>

64 x 64, 32-bit uncompressed true-colour TGA (image type 2, 8 alpha bits, bottom-left origin), white on
transparent, so the addon tints them with SetVertexColor. Every pixel's colour is white, also where alpha is 0, so
filtering never pulls a dark fringe into the edge. Edges are anti-aliased by 4 x 4 supersampling.

pin.tga      a candle flame: a round body (centre 32, 40 from the top left, radius 16) rising to a point near the
             top (39, 4), bent to the right like a flame. The spot it marks is the body's centre, 8/64 of the texture's height below the
             texture's centre. The letter goes on the body.
pin_ring.tga a ring centred in the texture (outer radius 30, 5 wide), to tint by kind or to highlight a pin.
dot.tga      a filled round dot centred in the texture (radius 26), for the quest giver markers on Candle's own map
             (tinted by the giver's best quest state; pin_ring.tga drawn around a hub). The spot is the texture's centre.

The signs of the objective badges (MARKS2, 2026-11-19, notes/worldmarks.md 11): what the player does at a place,
drawn dark on a disc in the quest's colour, at about 3/4 of the disc's size. Each is centred and clear of the
texture's corners. Used when the game's own small icon for that kind is missing, and always in the glyph marks mode.
sign_kill.tga   two crossed swords (blades, crossguards, grips)            kill a creature
sign_loot.tga   a sack tied at the neck                                     loot an item a creature drops
sign_object.tga a cog with a hole                                           use or open an object
sign_talk.tga   a speech bubble with its tail at the lower left             talk to someone (or buy from them)
sign_go.tga     a pennant on a pole                                         go to a place
tomb.tga        a rounded headstone on a base, for the character's body on the map

Standard library only.
"""
import argparse
import math
import os
import struct
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, 'KoboldsCandle', 'Art')
SIZE = 64
SS = 4

FLAME_CX, FLAME_CY, FLAME_R, FLAME_TIP, FLAME_LEAN = 32.0, 40.0, 16.0, 4.0, 7.0
RING_C, RING_OUT, RING_W = 32.0, 30.0, 5.0
DOT_R = 26.0


def flame(x, y):
    """True when (x, y) (pixel space, y down) is inside the flame."""
    dx = x - FLAME_CX
    if y >= FLAME_CY:
        return dx * dx + (y - FLAME_CY) ** 2 <= FLAME_R * FLAME_R
    if y < FLAME_TIP:
        return False
    t = (y - FLAME_TIP) / (FLAME_CY - FLAME_TIP)
    half = FLAME_R * math.sin(t * math.pi / 2) ** 1.9
    lean = FLAME_LEAN * (1.0 - t) ** 2          # the tip bends to the right, as a flame does
    return abs(dx - lean) <= half


def ring(x, y):
    d = math.hypot(x - RING_C, y - RING_C)
    return RING_OUT - RING_W <= d <= RING_OUT


def dot(x, y):
    return math.hypot(x - RING_C, y - RING_C) <= DOT_R


def seg_dist(x, y, ax, ay, bx, by):
    """Distance from (x, y) to the segment a-b."""
    vx, vy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((x - ax) * vx + (y - ay) * vy) / (vx * vx + vy * vy)))
    return math.hypot(x - (ax + t * vx), y - (ay + t * vy))


def sign_kill(x, y):
    for (ax, ay, bx, by) in ((13, 51, 51, 13), (51, 51, 13, 13)):     # grip end (low) to point (high)
        ln = math.hypot(bx - ax, by - ay)
        ux, uy = (bx - ax) / ln, (by - ay) / ln
        along = (x - ax) * ux + (y - ay) * uy
        d = seg_dist(x, y, ax, ay, bx, by)
        if along <= 11 and d <= 3.0:                       # the grip and its pommel
            return True
        if 11 < along and d <= 3.4 * min(1.0, (ln - along) / 9.0):   # the blade, pointed at its end
            return True
        gx, gy = ax + ux * 12, ay + uy * 12                # the crossguard, across the blade
        px, py = -uy * 8.0, ux * 8.0
        if seg_dist(x, y, gx - px, gy - py, gx + px, gy + py) <= 2.6:
            return True
    return False


def sign_loot(x, y):
    if math.hypot(x - 32, (y - 40) * 1.05) <= 16.5:        # the sack's body
        return True
    if 26 <= x <= 38 and 18 <= y <= 28:                    # its neck
        return True
    if seg_dist(x, y, 32, 21, 22, 13) <= 3.2 or seg_dist(x, y, 32, 21, 42, 13) <= 3.2:   # the tied top
        return True
    return 24 <= x <= 40 and 22 <= y <= 25.5               # the cord


def sign_object(x, y):
    d = math.hypot(x - 32, y - 32)
    if d <= 7.5:                                           # the hole
        return False
    if d <= 17:
        return True
    if d <= 24:                                            # eight teeth
        a = math.atan2(y - 32, x - 32)
        k = (a / (2 * math.pi) * 8) % 1.0
        return 0.28 <= k <= 0.72
    return False


def sign_talk(x, y):
    if ((x - 32) / 23.0) ** 2 + ((y - 28) / 16.5) ** 2 <= 1.0:
        return True
    # the tail: a triangle from the bubble's lower left down to (13, 55)
    def side(ax, ay, bx, by):
        return (bx - ax) * (y - ay) - (by - ay) * (x - ax)
    a, b, c = (19, 38), (31, 42), (13, 55)
    s1, s2, s3 = side(*a, *b), side(*b, *c), side(*c, *a)
    return (s1 >= 0 and s2 >= 0 and s3 >= 0) or (s1 <= 0 and s2 <= 0 and s3 <= 0)


def sign_go(x, y):
    if 17 <= x <= 22.5 and 9 <= y <= 56:                   # the pole
        return True
    if 14 <= x <= 28 and 52 <= y <= 57:                    # its foot
        return True
    if x >= 22 and y >= 10:                                # the pennant: wide at the pole, a point at the right
        top, bottom = 10.0, 34.0
        if x > 51:
            return False
        t = (x - 22) / 29.0
        half = (bottom - top) / 2 * (1 - t)
        return abs(y - (top + bottom) / 2) <= half
    return False


def tomb(x, y):
    if 18 <= x <= 46 and 24 <= y <= 50:                    # the stone
        return True
    if math.hypot(x - 32, y - 24) <= 14 and y <= 24:       # its rounded top
        return True
    return 12 <= x <= 52 and 50 <= y <= 57                 # the base


def render(inside, size=SIZE, ss=SS):
    """Alpha rows, top row first, each a list of 0..255."""
    rows = []
    for py in range(size):
        row = []
        for px in range(size):
            hit = 0
            for sy in range(ss):
                for sx in range(ss):
                    if inside(px + (sx + 0.5) / ss, py + (sy + 0.5) / ss):
                        hit += 1
            row.append(int(round(255.0 * hit / (ss * ss))))
        rows.append(row)
    return rows


def tga_bytes(alpha_rows):
    h = len(alpha_rows)
    w = len(alpha_rows[0])
    head = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 0x08)
    body = bytearray()
    for row in reversed(alpha_rows):          # bottom-left origin: last row first
        for a in row:
            body += bytes((255, 255, 255, a))  # B, G, R, A
    return head + bytes(body)


def read_tga(data):
    """(width, height, bpp, descriptor, image type, alpha rows top first) of an uncompressed 32-bit TGA."""
    idlen, cmt, itype, _, _, _, _, _, w, h, bpp, desc = struct.unpack('<BBBHHBHHHHBB', data[:18])
    px = data[18 + idlen:]
    rows = []
    for y in range(h):
        rows.append([px[(y * w + x) * 4 + 3] for x in range(w)])
    if not desc & 0x20:
        rows.reverse()
    return w, h, bpp, desc, itype, rows


def png_bytes(alpha_rows, scale=4, back=(30, 24, 20)):
    """An enlarged RGB preview: white over a dark backdrop."""
    h = len(alpha_rows) * scale
    w = len(alpha_rows[0]) * scale
    raw = bytearray()
    for row in alpha_rows:
        line = bytearray([0])
        for a in row:
            c = [int(b + (255 - b) * a / 255.0) for b in back]
            line += bytes(c) * scale
        for _ in range(scale):
            raw += line

    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(bytes(raw), 9)) + chunk(b'IEND', b''))


ART_FILES = {'pin': flame, 'pin_ring': ring, 'dot': dot, 'sign_kill': sign_kill, 'sign_loot': sign_loot,
             'sign_object': sign_object, 'sign_talk': sign_talk, 'sign_go': sign_go, 'tomb': tomb}
SIGNS = ('sign_kill', 'sign_loot', 'sign_object', 'sign_talk', 'sign_go')


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--out', default=ART)
    ap.add_argument('--preview')
    a = ap.parse_args(argv)
    os.makedirs(a.out, exist_ok=True)
    for name, fn in ART_FILES.items():
        rows = render(fn)
        data = tga_bytes(rows)
        p = os.path.join(a.out, name + '.tga')
        with open(p, 'wb') as f:
            f.write(data)
        cover = sum(sum(r) for r in rows) / 255.0
        print('%s: %d bytes, %d x %d, %.0f pixels covered' % (os.path.relpath(p, ROOT), len(data), SIZE, SIZE, cover))
        if a.preview:
            os.makedirs(a.preview, exist_ok=True)
            with open(os.path.join(a.preview, name + '.png'), 'wb') as f:
                f.write(png_bytes(rows))
    return 0


if __name__ == '__main__':
    sys.exit(main())
