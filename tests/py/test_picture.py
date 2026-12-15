#!/usr/bin/env python3
"""The picture tool's off-game half (notes/picture.md): tests/lua/picture_client.lua's geometry on frames with known
answers, then every scene of tests/lua/picture_scenes.lua turned into a display list and an HTML page. No browser,
no Playwright: the PNG step (tools/picture.py without --no-png) is run by hand.
needs: kobold-db

    python tests/py/test_picture.py
"""
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import picture as T  # noqa: E402

checks, fails = 0, 0


def check(cond, msg):
    global checks, fails
    checks += 1
    if not cond:
        fails += 1
        print("  FAIL " + msg)


def lua(code):
    """Runs a Lua snippet in tests/lua with LuaJIT; -> (return code, output)."""
    fd, path = tempfile.mkstemp(suffix=".lua", dir=os.path.join(ROOT, "tests", "lua"))
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(code)
    try:
        r = subprocess.run([T.luajit(), path], cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
                           errors="replace", env=dict(os.environ, KOBOLD_DB=T.KOBOLD_DB))
        return r.returncode, (r.stdout or "") + (r.stderr or "")
    finally:
        os.remove(path)


# ---- the geometry, on frames whose answers are known --------------------------------------------------------------
GEOMETRY = r'''
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local PC = dofile(here .. "picture_client.lua")
PC.install(nil, { w = 1000, h = 800, scale = 2 })
local out = {}
local function put(k, v) out[#out + 1] = k .. "=" .. tostring(v) end
local function r(o) local x = PC.rectOf(o) return x and string.format("%g,%g,%g,%g", x[1], x[2], x[3], x[4]) or "nil" end
put("ui", UIParent:GetWidth() .. "x" .. UIParent:GetHeight())
local f = CreateFrame("Frame", "PicTestA", UIParent)
f:SetSize(100, 50)
f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -20)
put("one", r(f))
put("left", f:GetLeft() .. "," .. f:GetTop() .. "," .. f:GetWidth())
local g = CreateFrame("Frame", nil, f)
g:SetPoint("TOPLEFT", 5, -5)
g:SetPoint("BOTTOMRIGHT", -5, 5)
put("stretch", r(g))
local h = CreateFrame("Frame", nil, UIParent)
h:SetSize(20, 10)
h:SetPoint("LEFT", "PicTestA", "RIGHT", 4, 0)
put("byname", r(h))
local c = CreateFrame("Frame", nil, f)
c:SetScale(0.5)
c:SetSize(40, 40)
c:SetPoint("CENTER")
put("scaled", r(c))
local t = f:CreateTexture(nil, "BACKGROUND")
t:SetAllPoints()
t:SetColorTexture(1, 0, 0, 1)
put("all", r(t))
local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
fs:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, 0)
fs:SetText("Hello")
put("fsw", fs:GetStringWidth() > 10 and fs:GetStringWidth() < 60)
put("fsh", math.floor(fs:GetStringHeight() * 10 + 0.5) / 10)
fs:SetWidth(30) fs:SetText("one two three four") fs:SetWordWrap(true)
put("wrap", fs:GetNumLines() >= 2)
local cut = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
cut:SetPoint("TOPLEFT", f, "TOPLEFT")
cut:SetWidth(20) cut:SetWordWrap(false) cut:SetText("a long line of text")
local lost = f:CreateTexture() lost:SetColorTexture(0, 1, 0)
local hidden = CreateFrame("Frame", nil, f) hidden:Hide()
local ht = hidden:CreateTexture() ht:SetAllPoints() ht:SetColorTexture(0, 0, 1)
local sf = CreateFrame("ScrollFrame", nil, f)
sf:SetSize(50, 20) sf:SetPoint("TOPLEFT")
local child = CreateFrame("Frame", nil, sf) child:SetSize(50, 100)
sf:SetScrollChild(child) sf:SetVerticalScroll(30)
put("scroll", r(child))
local ct = child:CreateTexture() ct:SetAllPoints() ct:SetColorTexture(1, 1, 1)
local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
b:SetText("Go") b:SetPoint("BOTTOM")
put("btn", type(b.Text) == "table" and b:GetText() == "Go" and b:GetHeight() == 22)
f:Frobnicate()
local items, rep = PC.displayList()
put("unresolved", #rep.unresolved)
put("overflow", #rep.overflow)
local hiddenDrawn, clipped = false, nil
for _, it in ipairs(items) do
  if it.rgba and it.rgba[3] == 1 and it.rgba[1] == 0 and it.rgba[2] == 0 and it.kind == "rect" then hiddenDrawn = true end
  if it.owner:find("ScrollFrame", 1, true) or (it.clip and it.kind == "rect") then clipped = it.clip and table.concat(it.clip, ",") end
end
put("hidden", hiddenDrawn)
put("clip", clipped)
local miss = {} for _, m in ipairs(rep.missing) do miss[#miss + 1] = m.name end
put("missing", table.concat(miss, "|"))
put("why", rep.unresolved[1] and rep.unresolved[1].why)
io.write(table.concat(out, "\n"), "\n")
'''
code, text = lua(GEOMETRY)
got = dict(line.split("=", 1) for line in text.splitlines() if "=" in line)
check(code == 0, "the geometry snippet runs (%s)" % text.strip()[-300:])
check(got.get("ui") == "500x400", "UIParent is the screen over the scale: 1000x800 at 2 -> 500x400 (%s)" % got.get("ui"))
check(got.get("one") == "20,40,220,140", "one point and a size, in pixels at scale 2 (%s)" % got.get("one"))
check(got.get("left") == "10,380,100", "GetLeft / GetTop / GetWidth in the frame's own units (%s)" % got.get("left"))
check(got.get("stretch") == "30,50,210,130", "two opposite points stretch, offsets from the parent (%s)" % got.get("stretch"))
check(got.get("byname") == "228,80,268,100", "anchored by name to another frame, LEFT to RIGHT (%s)" % got.get("byname"))
check(got.get("scaled") == "100,70,140,110", "a frame at scale 0.5 inside: size and centre (%s)" % got.get("scaled"))
check(got.get("all") == "20,40,220,140", "SetAllPoints with no argument covers the parent (%s)" % got.get("all"))
check(got.get("fsw") == "true", "a font string's width comes from its text")
check(got.get("fsh") == "14.4", "one line of a 12 size font is 1.2 x 12 high (%s)" % got.get("fsh"))
check(got.get("wrap") == "true", "a narrow font string wraps")
check(got.get("scroll") == "20,-20,120,180", "a scroll child sits under its scroll frame, moved up by the scroll (%s)" % got.get("scroll"))
check(got.get("btn") == "true", "UIPanelButtonTemplate gives a Text child and a 22 high button")
check(got.get("unresolved") == "1" and got.get("why") == "no anchor",
      "a texture with no anchor is reported unresolved (%s, %s)" % (got.get("unresolved"), got.get("why")))
check(got.get("overflow") == "1", "a 20 wide line of long text is reported as overflow (%s)" % got.get("overflow"))
check(got.get("hidden") == "false", "a texture under a hidden frame is not drawn")
check(got.get("clip") == "20,40,100,40", "the scroll child's texture is clipped to its scroll frame (%s)" % got.get("clip"))
check("Frame:Frobnicate" in (got.get("missing") or ""), "a call the stand-in lacks is recorded (%s)" % got.get("missing"))

# ---- the scenes: a display list each, no unresolved region, a sane number of items, an HTML page -----------------
names = [n for n, _ in T.scene_names()]
check(not any(n.startswith("look-") for n in names), "the look test's scenes are gone (%s)" % names)
CANDLE = {"candle-list", "candle-quest", "candle-marker", "candle-glyph", "candle-noart", "candle-objectives", "candle-bags", "candle-player",
          "candle-two-panels", "candle-picker"}
check(not ({"candle-icons", "candle-noart-icons"} & set(names)), "the icon sheet's scenes are gone with /candle icons (M1-055)")
check(CANDLE <= set(names), "the rebuilt window's scenes are listed (%s)" % sorted(CANDLE - set(names)))
tmp = tempfile.mkdtemp()
MIN = {"candle-list": (40, 60),
       "candle-quest": (30, 40), "candle-marker": (40, 60), "candle-glyph": (40, 40),
       "candle-noart": (40, 60), "candle-objectives": (30, 40), "candle-bags": (30, 40), "candle-player": (40, 60),
       "candle-two-panels": (40, 60), "world-marks": (3, 60), "gamemap-plain": (3, 3), "candle-places": (40, 60), "candle-places-menu": (40, 60),
       "candle-whole": (40, 60), "candle-whole-quest": (30, 40), "candle-picker": (40, 60),
       "escort-world": (2, 15)}       # the game's map stand-in with one short path: a title, a count, few marks
for name in names:
    path = os.path.join(tmp, name + ".json")
    code, text = T.run_scene(name, path)
    check(code == 0 and os.path.exists(path), "%s: the scene runs (%s)" % (name, text.strip()[-300:]))
    if code != 0 or not os.path.exists(path):
        continue
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    rep = doc["report"]
    n_text, n_rect = rep["counts"]["text"], rep["counts"]["rect"] + rep["counts"]["texture"]
    lo_t, lo_r = MIN.get(name, (5, 3))
    check(not rep["unresolved"], "%s: no unresolved region (%s)" % (name, [u["owner"] for u in rep["unresolved"]][:5]))
    check(lo_t <= n_text <= 2000 and lo_r <= n_rect <= 5000,
          "%s: a sane count of items (%d text, %d rect / texture)" % (name, n_text, n_rect))
    check(not doc.get("errors"), "%s: no script error (%s)" % (name, (doc.get("errors") or [])[:2]))
    check(all(it["w"] >= 0 and it["h"] >= 0 for it in doc["items"]), "%s: no negative size" % name)
    page = T.page(doc)
    check(page.count('class="i ') == len(doc["items"]), "%s: one HTML element per item" % name)
    check(len(T.report_lines(doc)) >= 6, "%s: the layout report has its sections" % name)
    texts = [it.get("text") or "" for it in doc["items"] if it["kind"] == "text"]
    if name.startswith("candle-") and "icons" not in name and not name.startswith("candle-places")             and not name.startswith("candle-whole") \
            and not name.startswith("candle-badges") and name != "candle-corpse":          # MARKS2's are in Tirisfal
        check(any("Undercity" in t for t in texts), "%s: the zone is Undercity" % name)
    if name.startswith("candle-"):
        # the rebuilt window is held to the whole report: nothing the stand-in lacks, no text over its box,
        # nothing outside the window or its parent, nothing of zero size
        for part in ("missing", "overflow", "outsideWindow", "outsideParent", "zero"):
            check(not rep[part], "%s: no %s (%s)" % (name, part, [r.get("owner") or r.get("name") for r in rep[part]][:4]))
        fonts = {str(it.get("font")) for it in doc["items"] if it["kind"] == "text" and "KoboldsCandleWindow" in it["owner"]
                 and ".Frame1.Frame3." not in it["owner"]}
        check(all(any(k in f.upper() for k in ("FRIZQT", "ARIALN", "MORPHEUS")) for f in fonts),
              "%s: our text is in the three named font files (%s)" % (name, sorted(fonts)[:6]))

# the character's marker: drawn on the map, turned by the facing, above the quest markers
path = os.path.join(tmp, "candle-player.json")
if os.path.exists(path):
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    you = [it for it in doc["items"] if it["kind"] == "texture" and str(it.get("texture")) in ("minimaparrow", "ui-hud-minimap-arrow-player")]
    check(len(you) == 1, "candle-player: one marker of the character (%d)" % len(you))
    if you:
        y = you[0]
        check(abs((y.get("rot") or 0) - 1.5708) < 0.01, "candle-player: turned by the facing (%s)" % y.get("rot"))
        marks = [it for it in doc["items"] if it["kind"] == "texture" and str(it.get("texture")) in ("questnormal", "questturnin")]
        check(all(y["z"] > m["z"] for m in marks), "candle-player: drawn above every quest marker")
        check(abs(y["w"] - 24 * 1.2) < 1.5, "candle-player: about 24 units wide (%s px)" % y["w"])

# the panel as a component (W1, 2026-11-19): two of them side by side, each its own zone, its own search box; the
# left one's list and the right one's quest box are both drawn, every text of theirs in the three named font files
path = os.path.join(tmp, "candle-two-panels.json")
if os.path.exists(path):
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    texts = [(it.get("text") or "", it) for it in doc["items"] if it["kind"] == "text"]
    lo, hi = min(it["x"] for _, it in texts), max(it["x"] + it["w"] for _, it in texts)
    mid = (lo + hi) / 2
    left = [t for t, it in texts if it["x"] < mid]       # by the left edge: the panels are side by side
    right = [t for t, it in texts if it["x"] >= mid]
    check(sum(1 for t, _ in texts if t == "Search quests or quest givers") == 2, "candle-two-panels: each panel has its own search box")
    check("Undercity" in left and any(" for you now " in t for t in left), "candle-two-panels: the left panel lists Undercity")
    check("Back" in right and "Objective" in right, "candle-two-panels: the right panel shows a quest box")
    check(not any(t == "Undercity" for t in right), "candle-two-panels: the right panel is not Undercity")
    fonts = {str(it.get("font")) for _, it in texts if "KoboldsCandleTwoPanels" in it["owner"]}
    check(fonts and all(any(k in f.upper() for k in ("FRIZQT", "ARIALN", "MORPHEUS")) for f in fonts),
          "candle-two-panels: its text is in the three named font files (%s)" % sorted(fonts)[:6])

# Candle on the game's own map window (M1, 2026-11-19): the stand-in of the game's window with Candle's marks
# (world-marks); the whole layout report clean. The side panel's scene (world-panel) went with WorldPanel.lua; the
# candle button's menu (world-marks-menu) and the Compendium's strip, panel and dots (wikimap-*) with slice S10
# (2026-12-13): the game's map holds one "Compendium" button of ours (gamemap-plain), and the marks until D1.
check("world-marks" in names and "gamemap-plain" in names and "world-panel" not in names and "world-marks-menu" not in names
      and not any(n.startswith("wikimap-") for n in names),
      "the world scenes are listed; the side panel's, the candle menu's and the wikimap ones are gone")
for name in ("world-marks",):
    path = os.path.join(tmp, name + ".json")
    if not os.path.exists(path):
        continue
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    rep = doc["report"]
    for part in ("missing", "overflow", "outsideWindow", "outsideParent", "zero"):
        check(not rep[part], "%s: no %s (%s)" % (name, part, [r.get("owner") or r.get("name") for r in rep[part]][:4]))
    texts = [it.get("text") or "" for it in doc["items"] if it["kind"] == "text"]
    marks = [it for it in doc["items"] if it["kind"] == "texture" and str(it.get("texture")) in ("questnormal", "questturnin")]
    dots = [it for it in doc["items"] if it["kind"] == "texture" and str(it.get("texture")).endswith("dot.tga")]
    check(len(marks) >= 5, "%s: Candle's giver marks on the map (%d)" % (name, len(marks)))
    check(len(dots) >= 20, "%s: objective spots on the map (%d textures)" % (name, len(dots)))
    check("The game's quest log" in texts, "%s: the game's quest log block stays drawn" % name)
    check("Quests you can take" not in texts and "Open Candle" not in texts, "%s: no candle button's menu" % name)
    # nothing of ours lies over the marks: every giver mark is drawn whole inside the stand-in's canvas
    check(all(it["w"] > 0 and it["h"] > 0 for it in marks), "%s: every giver mark has its size" % name)
    check("Candle's panel" not in texts and "Search quests or quest givers" not in texts, "%s: no side panel, no panel entry" % name)
    check(texts.count("Compendium") == 1, "%s: the one Compendium button" % name)

# The game's map plain (slice S10, 2026-12-13): the stand-in of the game's window, Candle's marks switched off, and
# nothing of ours on it but the one "Compendium" button: no strip, no panel, no border, no boss squares, no dots
path = os.path.join(tmp, "gamemap-plain.json")
check(os.path.exists(path), "gamemap-plain: the scene ran")
if os.path.exists(path):
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    rep = doc["report"]
    for part in ("missing", "overflow", "outsideWindow", "outsideParent", "zero"):
        check(not rep[part], "gamemap-plain: no %s (%s)" % (part, [r.get("owner") or r.get("name") for r in rep[part]][:4]))
    texts = [it.get("text") or "" for it in doc["items"] if it["kind"] == "text"]
    check(texts.count("Compendium") == 1, "gamemap-plain: one Compendium button (%s)" % texts)
    check("The game's quest log" in texts and "World Map (the game's window, stand-in)" in texts, "gamemap-plain: the game's window drawn")
    check(not any(t in texts for t in ("Kobold's Compendium", "Search", "More", "Herbs", "Ore", "Open Candle")),
          "gamemap-plain: no strip, no panel, no chips, no candle menu (%s)" % texts)
    ours = [it for it in doc["items"] if it["kind"] == "texture"
            and (str(it.get("texture")) in ("questnormal", "questturnin") or "KoboldsCandle\\Art" in str(it.get("texture")))]
    check(not ours, "gamemap-plain: no mark, dot or flame of ours on the canvas (%d)" % len(ours))

# Quest places on Candle's own map (MAPS, 2026-11-19): four quests held, two tracked (365, 381): only their objective
# spots (in two colours), the ready quest's "?", and (candle-places-menu) the Marks menu
for name in ("candle-places", "candle-places-menu"):
    path = os.path.join(tmp, name + ".json")
    check(os.path.exists(path), "%s: the scene ran" % name)
    if not os.path.exists(path):
        continue
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    texts = [it.get("text") or "" for it in doc["items"] if it["kind"] == "text"]
    dots = [it for it in doc["items"] if it["kind"] == "texture" and str(it.get("texture")).endswith("dot.tga")
            and "KoboldsCandleWindow" in it["owner"]]
    check("Tirisfal Glades" in texts and "Marks" in texts, "%s: Tirisfal Glades, the Marks button" % name)
    # MARKS2: each place is a badge (two dot.tga, rim and disc, and a sign); spread to 2 map units, so fewer than 25
    signs = [it for it in doc["items"] if it["kind"] == "texture" and "sign_" in str(it.get("texture"))
             and "KoboldsCandleWindow" in it["owner"]]
    check(len(dots) >= 20 and len(signs) >= 10, "%s: objective badges on Candle's own map (%d dot textures, %d signs)"
          % (name, len(dots), len(signs)))
    check(any(str(it.get("texture")) == "questturnin" for it in doc["items"]), "%s: the ready quest's \"?\" is drawn" % name)
    check(re.search(r"spots 365 x\d+, 381 x\d+$", str(doc.get("note"))) is not None,
          "%s: only the two tracked quests' spots (%s)" % (name, doc.get("note")))
    if name == "candle-places-menu":
        check("Not yet (padlocks)" in texts and "Candle's marks on the game's map" in texts and "Open Candle" not in texts,
              "candle-places-menu: the layers and the game's map switch")

# The wave A merge (notes/wave-a-merge.md): five quests held in two zones, two tracked, one ready. candle-whole: "In
# your log", the elsewhere section unfolded by zone, the count line, the tracked quest's spots; candle-whole-quest: the
# tracked quest open with its description and the real foot (Abandon, Share, Stop tracking) and its spots.
for name in ("candle-whole", "candle-whole-quest"):
    path = os.path.join(tmp, name + ".json")
    check(os.path.exists(path), "%s: the scene ran" % name)
    if not os.path.exists(path):
        continue
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    texts = [it.get("text") or "" for it in doc["items"] if it["kind"] == "text"]
    note = str(doc.get("note"))
    dots = [it for it in doc["items"] if it["kind"] == "texture" and str(it.get("texture")).endswith("dot.tga")
            and "KoboldsCandleWindow" in it["owner"]]
    check("Tirisfal Glades" in texts, "%s: Tirisfal Glades" % name)
    check(len(dots) >= 8, "%s: the tracked quest's badges on Candle's map (%d textures)" % (name, len(dots)))
    if name == "candle-whole":
        check("5 / 40 in your log" in texts, "candle-whole: the count line (%s)" % note)
        check("Silverpine Forest" in texts and "Prove Your Worth" in texts and "Arugal's Folly" in texts,
              "candle-whole: the elsewhere group unfolded with its two quests")
        check("2 rows tracked" in note and re.search(r"spots 365 x\d+", note) is not None and "381" not in note.split("spots")[-1],
              "candle-whole: two rows tracked, only the tracked quest of this map has spots (%s)" % note)
        check(any(str(it.get("texture")) == "questturnin" for it in doc["items"]), "candle-whole: the ready quest's \"?\" is drawn")
    else:
        check("Abandon" in texts and "Share" in texts and "Stop tracking" in texts, "candle-whole-quest: the three buttons at the foot")
        check("Description" in texts and "foot: Abandon / Share / Stop tracking" in note, "candle-whole-quest: the description and the foot (%s)" % note)

# MARKS2 (notes/worldmarks.md 11): the badges (a sign of each kind on the map, the kinds named in the key), the grey
# "?" (desaturated turn-in art) beside the yellow one, the hover's rings, the body, the badges on the game's map.
def load(name):
    path = os.path.join(tmp, name + ".json")
    check(os.path.exists(path), "%s: the scene ran" % name)
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as f:
        return json.load(f)


for name in ("candle-badges", "candle-badges-hover", "candle-corpse"):
    doc = load(name)
    if not doc:
        continue
    texts = [it.get("text") or "" for it in doc["items"] if it["kind"] == "text"]
    note = str(doc.get("note"))
    win = [it for it in doc["items"] if "KoboldsCandleWindow" in str(it.get("owner"))]
    signs = set(re.search(r"sign_(\w+)", str(it.get("texture"))).group(1) for it in win
                if it["kind"] == "texture" and "sign_" in str(it.get("texture")))
    check({"kill", "loot", "object", "talk"} <= signs, "%s: badges of every kind on the map (%s)" % (name, sorted(signs)))
    # wave C SHELL: the key under the map became a popup behind the "?" chip (review U4); its words and its grey "?"
    # are checked on shell-key (the same window with the key open) below, no longer on these three
    yellow = [it for it in win if str(it.get("texture")) == "questturnin" and not it.get("desat")]
    check(len(yellow) >= 1, "%s: yellow \"?\" on the map (%d)" % (name, len(yellow)))

    if name == "candle-badges-hover":
        rings = [it for it in win if str(it.get("texture")).endswith("pin_ring.tga")]
        check("hovered 381: 5 places, 1 marks" in note and len(rings) >= 6, "candle-badges-hover: 381's places and turn-in ringed (%d rings; %s)"
              % (len(rings), note))
    if name == "candle-corpse":
        tomb = [it for it in win if "Minimap\\POIIcons" in str(it.get("texture"))]   # the game's own body mark
        check(len(tomb) == 1 and "Your body" in texts and "drawn: yes" in note, "candle-corpse: the body and its label (%s)" % note)

doc = load("shell-key")
if doc:
    texts = [it.get("text") or "" for it in doc["items"] if it["kind"] == "text"]
    check("KEY" in texts and "kill" in texts and "loot" in texts and "use or open" in texts and "talk to" in texts,
          "shell-key: the key popup names the kinds on the map")
    grey = [it for it in doc["items"] if str(it.get("texture")) == "questturnin" and it.get("desat")]
    yellow = [it for it in doc["items"] if str(it.get("texture")) == "questturnin" and not it.get("desat")]
    check(len(grey) >= 1 and len(yellow) >= 1, "shell-key: grey \"?\" (desaturated, %d) beside yellow ones (%d)" % (len(grey), len(yellow)))

doc = load("world-badges")
if doc:
    signs = set(re.search(r"sign_(\w+)", str(it.get("texture"))).group(1) for it in doc["items"]
                if it["kind"] == "texture" and "sign_" in str(it.get("texture")))
    check({"kill", "loot", "object", "talk"} <= signs and "55 badges" in str(doc.get("note")),
          "world-badges: the same badges on the game's map (%s; %s)" % (sorted(signs), doc.get("note")))

# --saved reads both names of the saved table, the new first (M1-054): a file from before the rename holds only
# KeboldsCandleDB
with tempfile.TemporaryDirectory() as sd:
    paths = {}
    for name, body in (("old", 'KeboldsCandleDB = { ["chars"] = { ["A-B"] = { ["done"] = "1" } } }\n'),
                       ("new", 'KoboldsCandleDB = { ["tag"] = "new" }\n'),
                       ("both", 'KoboldsCandleDB = { ["tag"] = "new" }\nKeboldsCandleDB = { ["tag"] = "old" }\n')):
        paths[name] = os.path.join(sd, name + ".lua")
        with open(paths[name], "w", encoding="utf-8") as f:
            f.write(body)
    code = ('local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\\\])") or "./")\n'
            'local S = dofile(here .. "picture_scenes.lua")\n'
            'local function tag(p) local db = S.readSaved(p) return type(db) == "table" and (db.tag or (db.chars and "chars")) or "nil" end\n'
            'print("old=" .. tag(%r) .. " new=" .. tag(%r) .. " both=" .. tag(%r))\n'
            % (paths["old"].replace("\\", "/"), paths["new"].replace("\\", "/"), paths["both"].replace("\\", "/")))
    rc, out = lua(code)
    check(rc == 0 and "old=chars new=new both=new" in out,
          "--saved reads KeboldsCandleDB from an old file, KoboldsCandleDB first when both: %s" % out.strip()[-300:])

print("test_picture: %d checks, %d failed" % (checks, fails))
sys.exit(1 if fails else 0)
