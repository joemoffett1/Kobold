#!/usr/bin/env python3
"""Draw a Candle window off-game as a picture (notes/picture.md).

    python tools/picture.py <scene> [--size WxH] [--scale S] [--win WxH] [--saved file] [--at X,Y]
                            [--under real.png [--opacity 0.5]] [--out file.png] [--no-png]
    python tools/picture.py --all [--no-png]
    python tools/picture.py --list

A scene (tests/lua/picture_scenes.lua) opens a window in the stand-in client with real geometry
(tests/lua/picture_client.lua); LuaJIT writes its display list as JSON; this script writes a standalone HTML file
(one absolutely positioned element per item, clip rectangles honoured) and screenshots it to PNG with Playwright
and the Edge already installed (channel "msedge"). Output: tools/out/pictures/<scene>.png, .html and .json.
It also prints the layout report: unresolved regions, calls the stand-in does not implement, text that does not
fit its box, regions outside their parent or the window, zero-size regions with content.

--size is the screen in pixels, --scale the UI scale (UIParent is size/scale units). The defaults, 1417x874 at
1.2, match the owner's screenshot of look test 3 (_agents/shots/17.webp): the scale was worked out from that
picture (the map's 676 units cover about 812 pixels, the list's 410 about 491), it is NOT read from the game.

Everything drawn is a stand-in: the game's art cannot be read off-game, so a texture or atlas is a flat colour
chosen by its name (STANDINS below; hover an element in the HTML to see its name), and the fonts are the ones
the mockup uses for the game's faces (FONTS below). Positions and sizes are what the picture is for.
"""
import argparse
import base64
import html
import json
import os
import re
import struct
import subprocess
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "KoboldsCandle")
OUT = os.path.join(ROOT, "tools", "out", "pictures")
SCENES = os.path.join("tests", "lua", "picture_scenes.lua")
KOBOLD_DB = os.path.abspath(os.environ.get("KOBOLD_DB") or os.path.join(os.path.dirname(ROOT), "kobold-db"))


def luajit():
    exe = os.environ.get("LUAJIT") or os.path.join(os.environ.get("LOCALAPPDATA", ""), "Programs", "LuaJIT", "bin",
                                                   "luajit.exe")
    return exe if os.path.exists(exe) else "luajit"


def run_scene(scene, json_path, size=None, scale=None, win=None, saved=None, at=None):
    """Runs the scene in LuaJIT; -> (return code, the report text it printed)."""
    cmd = [luajit(), SCENES, "KoboldsCandle", scene, "--json", json_path]
    if size:
        cmd += ["--size", size]
    if scale:
        cmd += ["--scale", str(scale)]
    if win:
        cmd += ["--win", win]
    if saved:
        cmd += ["--saved", os.path.abspath(saved)]
    if at:
        cmd += ["--at", at]
    r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
                       env=dict(os.environ, KOBOLD_DB=KOBOLD_DB))
    return r.returncode, (r.stdout or "") + (r.stderr or "")


def scene_names():
    r = subprocess.run([luajit(), SCENES, "KoboldsCandle", "--list"], cwd=ROOT, capture_output=True, text=True,
                       encoding="utf-8", errors="replace")
    return [line.split("\t") for line in r.stdout.splitlines() if line.strip()]


# ---- stand-ins ----------------------------------------------------------------------------------------------------

# The game's font files -> the faces the mockup (notes/ui-mockups-v2.html) uses for them. Letter shapes are
# stand-ins; Google Fonts first, local faces after, so the picture still renders offline.
FONTS = {
    "FRIZQT": "'Marcellus', 'Friz Quadrata TT', Georgia, serif",
    "ARIALN": "'Archivo Narrow', 'Arial Narrow', Arial, sans-serif",
    "MORPHEUS": "'Metamorphous', 'Marcellus', Georgia, serif",
    "SKURRI": "'Metamorphous', Georgia, serif",
}
FONT_DEFAULT = FONTS["FRIZQT"]
FONT_LINK = ("https://fonts.googleapis.com/css2?family=Archivo+Narrow:wght@400;500;600"
             "&family=Marcellus&family=Metamorphous&display=swap")


def font_family(file):
    base = re.split(r"[\\/]", str(file or ""))[-1].upper()
    for k, v in FONTS.items():
        if k in base:
            return v
    return FONT_DEFAULT


# The addon's own art: the real picture when a .tga of it is in KoboldsCandle/Art (used as a mask tinted by the
# texture's vertex colour), else a stand-in shape.
_art_cache = {}


def read_tga_rgba(path):
    with open(path, "rb") as f:
        data = f.read()
    idlen, _, itype, _, _, _, _, _, w, h, bpp, desc = struct.unpack("<BBBHHBHHHHBB", data[:18])
    if itype != 2 or bpp != 32:
        return None
    px = data[18 + idlen:]
    rows = []
    for y in range(h):
        row = bytearray()
        for x in range(w):
            b, g, r, a = px[(y * w + x) * 4:(y * w + x) * 4 + 4]
            row += bytes((r, g, b, a))
        rows.append(bytes(row))
    if not desc & 0x20:
        rows.reverse()
    return w, h, rows


def png_rgba(w, h, rows):
    raw = b"".join(b"\x00" + r for r in rows)

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def own_art(name):
    """data: URI of KoboldsCandle/Art/<name>.tga as PNG, or None."""
    if name in _art_cache:
        return _art_cache[name]
    uri = None
    path = os.path.join(ADDON, "Art", name + ".tga")
    if os.path.exists(path):
        got = read_tga_rgba(path)
        if got:
            uri = "data:image/png;base64," + base64.b64encode(png_rgba(*got)).decode("ascii")
    _art_cache[name] = uri
    return uri


def rgba_css(c, mul=None):
    c = list(c or [1, 1, 1, 1]) + [1] * 4
    r, g, b, a = c[:4]
    if mul:
        r, g, b = r * mul[0], g * mul[1], b * mul[2]
    clamp = lambda v: max(0, min(255, int(round(v * 255))))  # noqa: E731
    return "rgba(%d,%d,%d,%.3f)" % (clamp(r), clamp(g), clamp(b), max(0.0, min(1.0, a)))


def hex_rgb(s):
    s = s.lstrip("#")
    return [int(s[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]


def flat(colour):
    """A stand-in drawn as one colour, multiplied by the texture's vertex colour."""
    rgb = hex_rgb(colour)
    return lambda it: ("background:" + rgba_css(it.get("rgba"), rgb) + ";", "")


def css(style, inner="", tint=False):
    return lambda it: (style + (("background-color:" + rgba_css(it.get("rgba")) + ";") if tint else ""), inner)


def icon(it):
    round_ = "border-radius:50%;" if "Portrait" in str(it.get("owner")) else ""   # a portrait is drawn round
    return ("background:linear-gradient(135deg,#4a4038,#141414);box-shadow:inset 0 0 0 1px #8a7a5a;opacity:%.3f;%s"
            % ((it.get("rgba") or [1, 1, 1, 1])[3], round_), "")


def map_art(it):
    # map art (tiles and revealed pieces): one tan, each piece's edge faintly drawn so the tiling can be seen
    return ("background:" + rgba_css(it.get("rgba"), hex_rgb("#b9a16a")) + ";box-shadow:inset 0 0 0 1px rgba(60,40,10,.12);",
            "")


def quest_mark(mark, colour):
    def draw(it):
        s = max(8, int(it["h"] * 0.95))
        return ("display:flex;align-items:center;justify-content:center;",
                '<span style="font:700 %dpx/1 Georgia,serif;color:%s;text-shadow:0 0 2px #000,1px 1px 0 #000">%s</span>'
                % (s, colour, mark))
    return draw


def tga_art(name, shape_css):
    def draw(it):
        uri = own_art(name)
        tint = rgba_css(it.get("rgba"))
        if not uri:
            return (shape_css + "background:" + tint + ";", "")
        tc = it.get("texcoord") or [0, 1, 0, 1]
        l, r, t, b = (tc + [0, 1, 0, 1])[:4]
        dw, dh = max(1e-6, r - l), max(1e-6, b - t)
        mw, mh = it["w"] / dw, it["h"] / dh
        mx, my = -l * mw, -t * mh
        m = ("url(%s) %.2fpx %.2fpx / %.2fpx %.2fpx no-repeat" % (uri, mx, my, mw, mh))
        return ("background:%s;-webkit-mask:%s;mask:%s;" % (tint, m, m), "")
    return draw


def hatch(it):
    return ("background:repeating-linear-gradient(45deg,#6a5f70 0 4px,#4a4250 4px 8px);opacity:.8;", "")


def atlas_mark(char, base, hollow=False):
    """A quest mark atlas of the game ("!" / "?"), drawn as a glyph. The art is yellow; the window desaturates it and
    colours it by vertex colour for every other colour (it.desat), so the stand-in draws it in the vertex colour then,
    else yellow times the vertex colour. A stand-in shape, not the game's picture."""
    def draw(it):
        rgba = list(it.get("rgba") or [1, 1, 1, 1]) + [1] * 4
        if it.get("desat"):
            col = rgba_css(rgba)
        else:
            col = rgba_css(rgba, hex_rgb(base))
        s = max(8, int(it["h"] * 0.95))
        style = ("color:transparent;-webkit-text-stroke:2px %s;" % col) if hollow else ("color:%s;" % col)
        return ("display:flex;align-items:center;justify-content:center;",
                '<span style="font:700 %dpx/1 Georgia,serif;%stext-shadow:0 0 2px #000,1px 1px 0 #000">%s</span>'
                % (s, style, char))
    return draw


def atlas_lock(it):
    rgba = list(it.get("rgba") or [1, 1, 1, 1]) + [1] * 4
    col = rgba_css(rgba) if it.get("desat") else rgba_css(rgba, hex_rgb("#d8c48a"))
    w, h = it["w"], it["h"]
    bw, bh = w * 0.7, h * 0.45
    sw = w * 0.44
    return ("position:absolute;",
            '<span style="position:absolute;left:%.1fpx;bottom:%.1fpx;width:%.1fpx;height:%.1fpx;background:%s;'
            'border-radius:2px;box-shadow:0 0 1px #000"></span>'
            '<span style="position:absolute;left:%.1fpx;bottom:%.1fpx;width:%.1fpx;height:%.1fpx;border:%.1fpx solid %s;'
            'border-bottom:none;border-radius:%.1fpx %.1fpx 0 0;box-sizing:border-box"></span>'
            % ((w - bw) / 2, h * 0.08, bw, bh, col, (w - sw) / 2, h * 0.08 + bh, sw, h * 0.32, max(1.5, w / 9), col,
               sw / 2, sw / 2))


def atlas_symbol(char, colour, bg="#2a2118"):
    """A quest-type symbol of the game's quest log (dungeon, raid ...): a stand-in symbol on a small dark disc."""
    def draw(it):
        s = max(7, int(it["h"] * 0.78))
        return ("display:flex;align-items:center;justify-content:center;border-radius:50%%;background:%s;"
                "box-shadow:inset 0 0 0 1px #8a6a32;" % bg,
                '<span style="font:700 %dpx/1 Segoe UI Symbol,Georgia,serif;color:%s">%s</span>' % (s, colour, char))
    return draw


def player_arrow(it):
    """The game's player arrow (minimap arrow): a stand-in gold arrowhead pointing up; the texture's rotation is drawn."""
    w, h = it["w"], it["h"]
    return ("",
            '<svg width="%.1f" height="%.1f" viewBox="0 0 32 32" style="position:absolute;left:0;top:0">'
            '<path d="M16 2 L27 28 L16 21 L5 28 Z" fill="#ffd34a" stroke="#3a2a08" stroke-width="2" stroke-linejoin="round"/>'
            '</svg>' % (w, h))


CLASS_COLOUR = {"warrior": "#c69b6d", "paladin": "#f48cba", "hunter": "#aad372", "rogue": "#fff468", "priest": "#ffffff",
                "shaman": "#0070dd", "mage": "#3fc7eb", "warlock": "#8788ee", "druid": "#ff7c0a"}
CLASS_FILE = {"626008": "warrior", "626003": "paladin", "626000": "hunter", "626005": "rogue", "626004": "priest",
              "626006": "shaman", "626001": "mage", "626007": "warlock", "625999": "druid"}
SKILL_FILE = {"136241": "Bs", "136247": "Lw", "136240": "Al", "136246": "He", "133971": "Co", "136248": "Mi",
              "136249": "Ta", "136243": "En", "136244": "Ec", "136245": "Fi", "134366": "Sk", "135966": "FA"}


def class_icon(it):
    name = str(it.get("texture"))
    m = re.search(r"classicon-(\w+)", name, re.I)
    cls = m.group(1).lower() if m else CLASS_FILE.get(name, "")
    col = CLASS_COLOUR.get(cls, "#888")
    s = max(7, int(it["h"] * 0.62))
    round_ = "border-radius:50%;" if m else ""
    return ("display:flex;align-items:center;justify-content:center;background:radial-gradient(circle,%s,#1a1410 85%%);"
            "box-shadow:inset 0 0 0 1px #c8a45a;%s" % (col, round_),
            '<span style="font:700 %dpx/1 Georgia,serif;color:#1a1008">%s</span>' % (s, cls[:1].upper()))


def skill_icon(it):
    s = max(6, int(it["h"] * 0.5))
    return ("display:flex;align-items:center;justify-content:center;background:linear-gradient(135deg,#5a6a3a,#1c2410);"
            "box-shadow:inset 0 0 0 1px #9a8a5a;",
            '<span style="font:700 %dpx/1 Arial,sans-serif;color:#e8e0c0">%s</span>' % (s, SKILL_FILE.get(str(it.get("texture")), "?")))


# One place for every texture name -> how it is drawn. First match wins; patterns are case-insensitive regexes
# tried on the texture's file path or atlas name ("template:..." are the stand-in client's own template parts).
STANDINS = [
    (r"^template:Frame\.Bg$", flat("#25201b")),
    (r"^template:Frame\.TitleBg$", flat("#191613")),
    (r"^template:Frame\.Edge$", css("background:linear-gradient(#6d5a3a,#3e3220);")),
    (r"^template:Inset\.Bg$", flat("#16130f")),
    (r"^template:Inset\.Edge$", flat("#3b3226")),
    (r"^template:Portrait\.Empty$", css("background:#3a2f22;border-radius:50%;")),
    (r"^template:Portrait\.Ring$", css("border-radius:50%;box-shadow:inset 0 0 0 4px #7d6c4c,inset 0 0 0 5px #2a2117,0 0 0 1px #000;")),
    (r"^template:CloseButton$", css("background:linear-gradient(#a8261a,#5e0e08);border:1px solid #d8b25e;border-radius:3px;"
                                    "display:flex;align-items:center;justify-content:center;",
                                    '<span style="color:#f2d27a;font:700 15px/1 Arial,sans-serif">&#x2715;</span>')),
    (r"^template:PanelButton\.Up$", css("background:linear-gradient(#9a1f15,#5a0d08);border:1px solid #2b0904;"
                                        "border-radius:3px;box-shadow:inset 0 1px 0 #c7483a55;")),
    (r"^template:PanelButton\.Disabled$", css("background:linear-gradient(#4a4642,#2c2a28);border:1px solid #111;border-radius:3px;")),
    (r"^template:LargeItemButton\.NameFrame$", css("background:linear-gradient(90deg,#00000055,#00000000);")),
    (r"^template:Tooltip\.Bg$", flat("#0b0b12")),
    (r"^template:Tooltip\.Edge$", flat("#8a8a8a")),
    (r"^template:InputBox$", css("background:#0b0a09;border:1px solid #5a5040;")),
    (r"^template:CheckButton\.Up$", css("background:#1b1a18;border:2px solid #6f6550;border-radius:2px;")),
    (r"^template:CheckButton\.Check$", css("display:flex;align-items:center;justify-content:center;",
                                           '<span style="color:#ffd100;font:700 18px/1 Arial">&#x2713;</span>')),
    (r"^template:Tab$", css("background:linear-gradient(#3a2e22,#1f1912);border:1px solid #6d5a3a;border-radius:4px 4px 0 0;")),
    (r"^template:ScrollBar\.Track$", flat("#0e0c0a")),
    (r"^template:ScrollBar\.Thumb$", css("background:#6d5a3a;border-radius:3px;")),
    (r"^template:Slider\.Track$", css("background:#0e0c0a;border:1px solid #4a3d2b;border-radius:8px;")),
    (r"^template:Dropdown\.Bg$", css("background:linear-gradient(#2a2520,#16130f);border:1px solid #6d5a3a;border-radius:3px;")),
    (r"^QuestBG-Parchment$", css("background:radial-gradient(ellipse at 50% 40%,#e6d4ad,#dcc79d 60%,#c9b080);", tint=False)),
    (r"^QuestDetailsBackgrounds$", flat("#dcc79d")),
    (r"^questnormal$", atlas_mark("!", "#ffd100")),
    (r"^questturnin$", atlas_mark("?", "#ffd100")),
    (r"^quest-in-progress-icon-yellow$", atlas_mark("?", "#ffd100", hollow=True)),
    (r"^quest-repeatable-available$", atlas_mark("!", "#4aa3ff")),
    (r"^quest-repeatable-turnin$", atlas_mark("?", "#4aa3ff")),
    (r"^questlog-questtypeicon-lock$|^QuestSharing-Padlock$", atlas_lock),
    (r"^questlog-questtypeicon-dungeon$", atlas_symbol("▲", "#e8c870")),
    (r"^questlog-questtypeicon-raid$", atlas_symbol("☠", "#ff9a60")),
    (r"^questlog-questtypeicon-pvp$", atlas_symbol("⚔", "#f08a50")),
    (r"^questlog-questtypeicon-group$", atlas_symbol("☺", "#9ad0ff")),
    (r"^nameplates-icon-elite-gold$", atlas_symbol("♛", "#ffcc33", "transparent")),
    (r"^common-icon-checkmark$", atlas_mark("✓", "#40c040")),
    (r"^common-icon-redx$", atlas_mark("✗", "#e0453a")),
    (r"^minimaparrow$|^ui-hud-minimap-arrow-player$|MinimapArrow$", player_arrow),
    (r"^classicon-", class_icon),
    (r"^(626008|626003|626000|626005|626004|626006|626001|626007|625999)$", class_icon),
    (r"^(136241|136247|136240|136246|133971|136248|136249|136243|136244|136245|134366|135966)$", skill_icon),
    (r"INV_Misc_QuestionMark", icon),
    (r"AvailableQuestIcon", quest_mark("!", "#ffd100")),
    (r"ActiveQuestIcon", quest_mark("?", "#ffd100")),
    (r"UI-GoldIcon", css("background:radial-gradient(circle,#ffe27a,#c99a1c);border-radius:50%;")),
    (r"UI-SilverIcon", css("background:radial-gradient(circle,#f2f2f2,#9a9a9a);border-radius:50%;")),
    (r"UI-CopperIcon", css("background:radial-gradient(circle,#f0a868,#9a5a28);border-radius:50%;")),
    # MARKS2: the objective badges' signs and the body's headstone (any other .tga of ours by its own name)
    (r"KoboldsCandle\\Art\\(sign_\w+|tomb)", lambda it: tga_art(re.search(r"Art\\(\w+)", str(it.get("texture"))).group(1),
                                                                "border-radius:30%;")(it)),
    (r"KoboldsCandle\\Art\\dot", tga_art("dot", "border-radius:50%;")),
    (r"KoboldsCandle\\Art\\pin_ring", tga_art("pin_ring", "border-radius:50%;")),
    (r"KoboldsCandle\\Art\\pin", tga_art("pin", "border-radius:50% 50% 50% 50%/62% 62% 38% 38%;")),
    (r"WHITE8X8|Buttons\\WHITE", lambda it: ("background:" + rgba_css(it.get("rgba")) + ";", "")),
    (r"^134400$", icon),                         # the stand-in client's item icon id
    (r"^\d+$", map_art),                 # a file data id: map art (tiles, revealed pieces)
    (r"^Interface\\Icons\\", icon),
]
STANDINS = [(re.compile(p, re.I), fn) for p, fn in STANDINS]


def texture_style(it):
    name = str(it.get("texture"))
    for rx, fn in STANDINS:
        if rx.search(name):
            return fn(it) + (True,)
    s, inner = hatch(it)
    return s, inner, False


# ---- WoW text codes -> HTML ---------------------------------------------------------------------------------------

def inline_icon(path, size):
    item = {"texture": path, "w": size, "h": size, "rgba": [1, 1, 1, 1]}
    s, inner, _ = texture_style(item)
    return ('<span title="%s" style="display:inline-block;vertical-align:-0.15em;width:%dpx;height:%dpx;'
            'position:relative;margin:0 1px;%s">%s</span>' % (html.escape(path), size, size, s, inner))


def wow_text(text, size):
    out, depth, i = [], 0, 0
    t = str(text or "")
    while i < len(t):
        if t.startswith("||", i):
            out.append("|")
            i += 2
        elif re.match(r"\|c[0-9a-fA-F]{8}", t[i:i + 10]):
            out.append('<span style="color:#%s">' % t[i + 4:i + 10])
            depth += 1
            i += 10
        elif t.startswith("|r", i):
            if depth:
                out.append("</span>")
                depth -= 1
            i += 2
        elif t.startswith("|T", i):
            j = t.find("|t", i)
            spec = t[i + 2:j if j >= 0 else len(t)]
            out.append(inline_icon(spec.split(":")[0], int(size)))
            i = (j + 2) if j >= 0 else len(t)
        elif t.startswith("|H", i):
            j = t.find("|h", i)
            i = (j + 2) if j >= 0 else len(t)
        elif t.startswith("|h", i):
            i += 2
        elif t.startswith("|n", i) or t[i] == "\n":
            out.append("<br>")
            i += 2 if t[i] == "|" else 1
        else:
            out.append(html.escape(t[i]))
            i += 1
    out.append("</span>" * depth)
    return "".join(out)


# ---- the page ------------------------------------------------------------------------------------------------------

def item_html(it):
    # whole pixels, edges rounded rather than sizes, so neighbours meet without hairline gaps
    x0, y0 = round(it["x"]), round(it["y"])
    x, y, w, h = x0, y0, round(it["x"] + it["w"]) - x0, round(it["y"] + it["h"]) - y0
    style = ["left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx;z-index:%d;" % (x, y, w, h, it["z"])]
    clip = it.get("clip")
    if clip:
        cx, cy, cw, ch = clip
        t, l = max(0, cy - y), max(0, cx - x)
        r, b = max(0, (x + w) - (cx + cw)), max(0, (y + h) - (cy + ch))
        if t or l or r or b:
            style.append("clip-path:inset(%.2fpx %.2fpx %.2fpx %.2fpx);" % (t, r, b, l))
    if ((it.get("rgba") or [1, 1, 1, 1]) + [1] * 4)[3] <= 0.001:   # alpha 0 (or a parent at alpha 0): not seen
        style.append("display:none;")
    inner = ""
    title = it.get("owner", "")
    kind = it["kind"]
    # (2026-12-14, the fade) a texture or a text seen through a parent's alpha: drawn whole, then the whole element at
    # that opacity, as the game does. A drawer that makes a glyph with a black shadow, or the character's arrow, would
    # otherwise keep its shadow and outline at full however faint its colour
    a = ((it.get("rgba") or [1, 1, 1, 1]) + [1] * 4)[3]
    if kind != "rect" and 0.001 < a < 0.999:
        it = dict(it)
        it["rgba"] = list((it.get("rgba") or [1, 1, 1, 1]) + [1] * 4)[:4]
        it["rgba"][3] = 1
        style.append("opacity:%.3f;" % a)
    if kind == "rect":
        style.append("background:" + rgba_css(it.get("rgba")) + ";")
    elif kind == "texture":
        s, inner, known = texture_style(it)
        style.append(s)
        if it.get("rot"):
            # WoW turns counter-clockwise (radians); CSS turns clockwise
            style.append("transform:rotate(%.4frad);transform-origin:50%% 50%%;" % (-float(it["rot"])))
            title += " | rotation %.2f rad" % float(it["rot"])
        title += " | " + str(it.get("texture")) + ("" if known else " (no stand-in)")
    else:
        size = it.get("size") or 12
        fam = font_family(it.get("font"))
        jh = {"LEFT": "left", "RIGHT": "right"}.get(str(it.get("justifyH")).upper(), "center")
        jv = {"TOP": "flex-start", "BOTTOM": "flex-end"}.get(str(it.get("justifyV")).upper(), "center")
        flags = str(it.get("flags") or "")
        shadow = []
        if it.get("shadow"):
            shadow.append("1px 1px 0 #000")
        if "OUTLINE" in flags.upper():
            shadow += ["-1px 0 #000", "1px 0 #000", "0 -1px #000", "0 1px #000"]
        style.append("display:flex;flex-direction:column;justify-content:%s;text-align:%s;font-family:%s;"
                     "font-size:%.2fpx;line-height:%.2fpx;color:%s;%s" % (
                         jv, jh, fam, size, it.get("lineH") or size * 1.2, rgba_css(it.get("rgba")),
                         ("text-shadow:" + ",".join(shadow) + ";") if shadow else ""))
        body = wow_text(it.get("text"), size)
        if it.get("nat") is not None and not it.get("wrap"):
            # (2026-12-15) the scene asked for honest widths (PC.TEXT.fit): the page's script spaces this text's
            # letters until it is as wide as the stand-in measured it, so the PNG cuts only what the layout cut
            # white-space:pre: a leading space (" · 250 rep") is kept, as the game's font string keeps it
            # a text the layout keeps whole is fitted no wider than its box as drawn here (whole pixels), so the
            # page's rounding never cuts what the layout did not
            nat = float(it["nat"]) if (it.get("auto") or it.get("overflow")) else min(float(it["nat"]), w - 0.05)
            body = '<span class="fit" style="white-space:pre" data-nat="%.2f">%s</span>' % (nat, body)
        if it.get("auto"):          # sized by its own text in the game: never cut, grows from its anchor
            style.append("align-items:%s;overflow:visible;" % {"l": "flex-start", "r": "flex-end"}.get(it["auto"], "center"))
            inner = '<div style="white-space:nowrap">%s</div>' % body
        elif it.get("wrap"):
            ml = it.get("maxLines") or 0
            extra = ("display:-webkit-box;-webkit-line-clamp:%d;-webkit-box-orient:vertical;" % ml) if ml else ""
            inner = '<div style="overflow:hidden;%s">%s</div>' % (extra, body)
        else:
            inner = '<div style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">%s</div>' % body
        if it.get("overflow"):
            title += " | OVERFLOW (estimated)"
        title += " | " + str(it.get("font")) + " " + str(round(size, 1)) + "px"
    return '<div class="i %s" title="%s" style="%s">%s</div>' % (kind, html.escape(title, quote=True), "".join(style), inner)


def page(doc, under=None, opacity=0.5):
    """under: an image (the real screenshot) drawn beneath the picture, which is then drawn at that opacity."""
    sw, sh = doc["screen"]["w"], doc["screen"]["h"]
    body = "\n".join(item_html(it) for it in doc["items"])
    if under:
        url = "file:///" + os.path.abspath(under).replace("\\", "/")
        body = ('<img src="%s" style="position:absolute;left:0;top:0;width:%dpx;height:%dpx" title="%s">'
                '<div style="position:absolute;inset:0;opacity:%.2f">%s</div>' % (url, sw, sh, html.escape(under), opacity, body))
    return """<!doctype html>
<html><head><meta charset="utf-8"><title>%s</title>
<link rel="stylesheet" href="%s">
<style>
html,body{margin:0;background:#0d0f0c}
.screen{position:relative;width:%dpx;height:%dpx;overflow:hidden;
  background:radial-gradient(ellipse at 70%% 80%%,#3d5a2a,#24331c 60%%,#161d12)}
.i{position:absolute;box-sizing:border-box;overflow:visible;-webkit-font-smoothing:antialiased}
.i.text{overflow:hidden}
</style>
<script>
// after the page and its fonts are in (a script in the head runs before the body exists)
window.addEventListener("load", function () { document.fonts.ready.then(function () {
  document.querySelectorAll("span.fit").forEach(function (sp) {
    var nat = parseFloat(sp.dataset.nat), now = sp.getBoundingClientRect().width;
    var n = Math.max(1, sp.textContent.length);
    if (nat > 0 && now > 0) sp.style.letterSpacing = ((nat - now) / n).toFixed(3) + "px";
  });
  document.body.dataset.fitted = "1";
}); });
</script></head><body>
<div class="screen" title="stand-in game world">
%s
</div>
</body></html>
""" % (html.escape(doc.get("scene", "picture")), FONT_LINK, sw, sh, body)


def screenshot(html_path, png_path, w, h):
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        b = p.chromium.launch(channel="msedge", headless=True)
        pg = b.new_page(viewport={"width": int(w), "height": int(h)})
        pg.goto("file:///" + os.path.abspath(html_path).replace("\\", "/"))
        try:
            pg.wait_for_load_state("networkidle", timeout=8000)
            pg.evaluate("document.fonts.ready.then(() => true)")
        except Exception:
            pass
        try:
            pg.wait_for_function("!document.querySelector('span.fit') || document.body.dataset.fitted === '1'", timeout=8000)
        except Exception:
            pass
        pg.wait_for_timeout(300)
        pg.screenshot(path=png_path, clip={"x": 0, "y": 0, "width": int(w), "height": int(h)})
        b.close()


# ---- the layout report ---------------------------------------------------------------------------------------------

def report_lines(doc, limit=12):
    rep = doc["report"]
    c = rep["counts"]
    out = ["scene %s: %d text, %d rect, %d texture items (%d regions made, %d clipped away)%s" % (
        doc.get("scene"), c["text"], c["rect"], c["texture"], rep["regions"], rep["clippedAway"],
        (" [" + doc["note"] + "]") if doc.get("note") else "")]

    def section(title, rows, fmt):
        out.append("  %s: %d" % (title, len(rows)))
        for r in rows[:limit]:
            out.append("    " + fmt(r))
        if len(rows) > limit:
            out.append("    ... %d more (the .json has all)" % (len(rows) - limit))
    section("unresolved regions", rep["unresolved"], lambda r: "%s (%s): %s" % (r["owner"], r["kind"], r["why"]))
    section("calls not implemented by the stand-in", rep["missing"], lambda r: "%s x%d" % (r["name"], r["n"]))
    section("text over its box (estimated)", rep["overflow"],
            lambda r: '%s: "%s" needs %s, has %s (%s)' % (r["owner"], r["text"], r["need"], r["have"], r["axis"]))
    section("outside the parent frame", rep["outsideParent"],
            lambda r: "%s (%s) %s, parent %s" % (r["owner"], r["kind"], r["rect"], r["parent"]))
    section("outside the window", rep["outsideWindow"], lambda r: "%s (%s) %s" % (r["owner"], r["kind"], r["rect"]))
    section("zero size with content", rep["zero"],
            lambda r: "%s (%s) %sx%s %s" % (r["owner"], r["kind"], r["w"], r["h"], r.get("text") or r.get("texture") or ""))
    tpl = rep.get("templates") or []
    if tpl:
        out.append("  templates: " + ", ".join("%s x%d%s" % (t["name"], t["n"], "" if t["standIn"] else " (no stand-in)") for t in tpl))
    ab = rep.get("absent") or []
    if ab:
        out.append("  globals read that the stand-in lacks: " + ", ".join("%s x%d" % (a["name"], a["n"]) for a in ab[:30]))
    errs = doc.get("errors") or []
    if errs:
        out.append("  script errors: %d" % len(errs))
        for e in errs[:limit]:
            out.append("    " + str(e))
    return out


def picture(scene, size=None, scale=None, win=None, out=None, png=True, saved=None, at=None, under=None,
            opacity=0.5):
    os.makedirs(OUT, exist_ok=True)
    base = os.path.splitext(out)[0] if out else os.path.join(OUT, scene)
    json_path, html_path, png_path = base + ".json", base + ".html", base + ".png"
    code, text = run_scene(scene, json_path, size, scale, win, saved, at)
    if code != 0:
        print("scene %s failed:\n%s" % (scene, text))
        return False
    with open(json_path, encoding="utf-8") as f:
        doc = json.load(f)
    with open(html_path, "w", encoding="utf-8") as f:
        f.write(page(doc, under, opacity))
    for line in report_lines(doc):
        print(line)
    if png:
        try:
            screenshot(html_path, png_path, doc["screen"]["w"], doc["screen"]["h"])
            print("  picture: " + os.path.relpath(png_path, ROOT))
        except Exception as e:  # Playwright or Edge missing: the HTML is still there
            print("  no PNG (%s); open %s in a browser" % (e, os.path.relpath(html_path, ROOT)))
    return True


def main(argv=None):
    try:  # the report quotes the window's text; a Windows console's code page cannot show every character
        sys.stdout.reconfigure(errors="replace")
    except Exception:
        pass
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("scene", nargs="?")
    ap.add_argument("--all", action="store_true", help="every scene")
    ap.add_argument("--list", action="store_true", help="the scene names")
    ap.add_argument("--size", help="screen in pixels, WxH (default 1417x874)")
    ap.add_argument("--scale", type=float, help="UI scale (default 1.2)")
    ap.add_argument("--win", help="the window's saved size in UI units, WxH (default: the addon's)")
    ap.add_argument("--saved", help="a SavedVariables/KoboldsCandle.lua of the game: settings, readings and the "
                    "completed quests of its character are taken from it")
    ap.add_argument("--at", help="X,Y: put the window's top left at that screen pixel (as a drag in game would)")
    ap.add_argument("--under", help="an image (a real screenshot of the same size) to draw beneath the picture")
    ap.add_argument("--opacity", type=float, default=0.5, help="the picture's opacity over --under (default 0.5)")
    ap.add_argument("--out", help="the PNG to write (.html and .json beside it)")
    ap.add_argument("--no-png", action="store_true", help="only the JSON, the HTML and the report")
    a = ap.parse_args(argv)
    if a.list:
        for name, about in scene_names():
            print("%-18s %s" % (name, about))
        return 0
    names = [n for n, _ in scene_names()] if a.all else [a.scene]
    if not names or names == [None]:
        ap.error("name a scene, or --all (--list shows them)")
    ok = True
    for n in names:
        ok = picture(n, a.size, a.scale, a.win, None if a.all else a.out, not a.no_png, a.saved, a.at,
                     a.under, a.opacity) and ok
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
