"""Draws the HUD icons in the look of the 3D models: gold plating, dark steel, cut crystals,
light from the top left, one basalt outline. Every icon is a list of cut plates in a 128 grid.

    python3 art/icons/make_icons.py            # writes the PNGs the game loads
    python3 art/icons/make_icons.py --sheet F  # also one overview picture at HUD sizes

Needs Pillow and a Chromium found by CHROMIUM (default /opt/pw-browsers/chromium) for rendering.
Run the Godot import afterwards. In the game: StatIcons, SkillIcons, BuildingIcons, icon_*.tres.
"""
import math, os, subprocess, sys, tempfile
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PX = 256
OUTLINE = "#12141b"
# dark, middle, light
GOLD = ("#7d4a10", "#dc9c2c", "#ffeaa2")
CYAN = ("#0a5a8c", "#25bbe6", "#d2faff")
STEEL = ("#1c202b", "#4a5366", "#98a4b8")
BLADE = ("#5f6d84", "#c3d0e0", "#ffffff")
RED = ("#6a0a18", "#dd2739", "#ffa598")
VIOLET = ("#3a1187", "#9750ee", "#ead0ff")
GREEN = ("#0c6431", "#33c966", "#c8ffd4")
LIGHT = (-0.55, -0.83)


def _mix(a, b, t):
    a, b = [[int(c[i:i + 2], 16) for i in (1, 3, 5)] for c in (a, b)]
    return "#%02x%02x%02x" % tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def shade(palette, t):
    t = max(-1.0, min(1.0, t))
    return _mix(palette[1], palette[2], t) if t > 0 else _mix(palette[1], palette[0], -t)


def ring(cx, cy, r, n, turn=0.0, ry=None):
    return [(cx + r * math.cos(turn + math.tau * i / n), cy + (ry or r) * math.sin(turn + math.tau * i / n)) for i in range(n)]


def turned(points, degrees, cx=64, cy=64):
    a = math.radians(degrees)
    return [(cx + (x - cx) * math.cos(a) - (y - cy) * math.sin(a), cy + (x - cx) * math.sin(a) + (y - cy) * math.cos(a)) for x, y in points]


def moved(points, dx, dy, size=1.0, mirror=False):
    return [((-(x - 64) if mirror else x - 64) * size + 64 + dx, (y - 64) * size + 64 + dy) for x, y in points]


def _d(points):
    return "M" + "L".join("%.2f %.2f" % p for p in points) + "Z"


class Icon:
    def __init__(self, glow=None):
        self.back, self.body, self.glow = [], [], glow

    def plate(self, points, palette, inset=0.72, heart=None, face=0.05):
        """A plate with cut edges: every side is lit by its own direction."""
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))
        if area < 0:
            points = points[::-1]
        cx, cy = heart or (sum(p[0] for p in points) / len(points), sum(p[1] for p in points) / len(points))
        inner = [(cx + (x - cx) * inset, cy + (y - cy) * inset) for x, y in points]
        self.back.append(_d(points))
        for i in range(len(points)):
            j = (i + 1) % len(points)
            a, b = points[i], points[j]
            nx, ny = b[1] - a[1], a[0] - b[0]
            n = math.hypot(nx, ny) or 1.0
            lit = (nx * LIGHT[0] + ny * LIGHT[1]) / n
            color = shade(palette, lit * 0.95)
            self.body.append('<path d="%s" fill="%s" stroke="%s" stroke-width=".5"/>' % (_d([a, b, inner[j], inner[i]]), color, color))
        if inset > 0.02:
            self.body.append('<path d="%s" fill="%s"/>' % (_d(inner), shade(palette, face)))
        return self

    def gem(self, points, palette, heart=None):
        return self.plate(points, palette, 0.0, heart)

    def line(self, points, palette, width, closed=False, t=0.15):
        d = "M" + "L".join("%.2f %.2f" % p for p in points) + ("Z" if closed else "")
        self.back.append((d, width))
        self.body.append('<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-linejoin="round" stroke-linecap="round"/>' % (d, shade(palette, -0.45), width))
        self.body.append('<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-linejoin="round" stroke-linecap="round" transform="translate(-.7 -.9)"/>' % (d, shade(palette, t + 0.25), width * 0.56))
        return self

    def layer(self):
        """What follows gets its own outline over what is already there."""
        self.body = [self._outline()] + self.body
        self.done = getattr(self, "done", []) + self.body
        self.back, self.body = [], []
        return self

    def _outline(self):
        out = ""
        for item in self.back:
            d, width = item if isinstance(item, tuple) else (item, 0)
            out += '<path d="%s" fill="%s" stroke="%s" stroke-width="%s" stroke-linejoin="round" stroke-linecap="round"/>' % (
                d, "none" if width else OUTLINE, OUTLINE, width + 7)
        return out

    def svg(self):
        self.layer()
        halo = ""
        if self.glow:
            halo = '<radialGradient id="g"><stop offset="0" stop-color="%s" stop-opacity=".55"/><stop offset="1" stop-color="%s" stop-opacity="0"/></radialGradient><circle cx="64" cy="64" r="63" fill="url(#g)"/>' % (self.glow, self.glow)
        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" width="%d" height="%d">%s%s</svg>' % (PX, PX, halo, "".join(self.done))


HEART = [(64, 36), (77, 20), (97, 17), (114, 30), (117, 51), (107, 72), (64, 115), (21, 72), (11, 51), (14, 30), (31, 17), (51, 20)]
CROSS = [(-1, -3), (1, -3), (1, -1), (3, -1), (3, 1), (1, 1), (1, 3), (-1, 3), (-1, 1), (-3, 1), (-3, -1), (-1, -1)]


def cross(cx, cy, s):
    return [(cx + x * s, cy + y * s) for x, y in CROSS]


def sword(icon, turn=45, dx=0, dy=0, size=1.0, blade=CYAN):
    put = lambda pts: moved(turned(pts, turn), dx, dy, size)
    icon.plate(put([(64, 1), (76, 16), (74, 78), (54, 78), (52, 16)]), blade, 0.0, heart=put([(64, 40)])[0])
    icon.plate(put([(59, 92), (69, 92), (69, 114), (59, 114)]), STEEL, 0.5)
    icon.plate(put([(36, 74), (48, 78), (80, 78), (92, 74), (88, 90), (74, 94), (54, 94), (40, 90)]), GOLD, 0.6)
    icon.gem(put(ring(64, 85, 6.5, 6)), RED)
    icon.plate(put(ring(64, 119, 9, 6, math.pi / 6)), GOLD, 0.5)
    return icon


def health():
    i = Icon("#ff4a55").plate(HEART, GOLD, 0.84, (64, 58)).gem(moved(HEART, 0, 1, 0.76), RED, (58, 46))
    return i


def hp_regen():
    i = Icon("#3dff84").plate(HEART, GOLD, 0.84, (64, 58)).gem(moved(HEART, 0, 1, 0.76), GREEN, (58, 46))
    return i.layer().plate(cross(64, 58, 9.5), BLADE, 0.6)


def damage():
    return sword(Icon("#25bbe6"))


def attack_speed():
    i = sword(Icon("#ffc94a"), 45, 7, -3, 0.94)
    bolt = [(26, 2), (44, 2), (36, 20), (50, 20), (20, 54), (27, 32), (12, 32)]
    return i.layer().plate(moved(bolt, 0, 2), GOLD, 0.45, (31, 26)).plate(moved(bolt, 68, 68, 0.92), GOLD, 0.45, (99, 94))


def block_chance():
    out = [(64, 4), (84, 14), (112, 18), (110, 62), (96, 94), (64, 124), (32, 94), (18, 62), (16, 18), (44, 14)]
    i = Icon("#25bbe6").plate(out, GOLD, 0.8, (64, 56)).plate(moved(out, 0, -1, 0.76), STEEL, 0.78, (64, 56))
    return i.layer().gem([(64, 28), (82, 54), (64, 92), (46, 54)], CYAN, (59, 52))


def lifesteal():
    drop = [(64, 4), (80, 32), (98, 58), (102, 82), (90, 106), (64, 118), (38, 106), (26, 82), (30, 58), (48, 32)]
    i = Icon("#ff4a55").gem(drop, RED, (54, 74))
    fang = [(16, 34), (30, 26), (42, 40), (40, 62), (30, 90), (20, 62)]
    return i.layer().plate(moved(fang, -4, 2), GOLD, 0.45).plate(moved(fang, 4, 2, 1, True), GOLD, 0.45)


def movement_speed():
    i = Icon("#25bbe6")
    for k in range(3):
        y = 24 + k * 19
        i.gem([(50, y + 4), (30 - k * 4, y - 12 + k * 3), (2 + k * 7, y - 10 + k * 4), (16 + k * 5, y + 4), (30 + k * 3, y + 14)], CYAN)
    boot = [(44, 12), (84, 12), (82, 58), (90, 70), (112, 76), (122, 90), (122, 100), (40, 100), (38, 76), (46, 56)]
    i.layer().plate(boot, STEEL, 0.72, (68, 74))
    i.plate([(38, 98), (124, 98), (122, 114), (74, 114), (70, 108), (62, 114), (38, 114)], GOLD, 0.55)
    i.plate([(38, 8), (90, 8), (88, 28), (40, 28)], GOLD, 0.62)
    return i.gem([(66, 42), (75, 54), (66, 68), (57, 54)], CYAN)


def crit():
    star = []
    for k in range(16):
        r = (62 if k % 4 == 0 else 48) if k % 2 == 0 else 29
        a = math.tau * k / 16 - math.pi / 2
        star.append((64 + r * math.cos(a), 64 + r * math.sin(a)))
    i = Icon("#ffb13d").gem(star, GOLD, (64, 64))
    return i.layer().plate(ring(64, 64, 26, 8, math.pi / 8), STEEL, 0.8).gem(ring(64, 64, 20, 6), RED, (59, 57))


def attack_range():
    i = Icon("#25bbe6")
    for r, p in ((92, GOLD), (66, GOLD)):
        i.line([(14 + r * math.cos(a), 114 + r * math.sin(a)) for a in [-math.pi / 2 + 0.12 + k * (math.pi / 2 - 0.24) / 12 for k in range(13)]], p, 9)
    i.layer()
    shaft = turned([(59, 42), (69, 42), (69, 116), (59, 116)], 45)
    head = turned([(64, -12), (88, 36), (64, 26), (40, 36)], 45)
    tail = turned([(64, 98), (80, 110), (80, 134), (64, 122), (48, 134), (48, 110)], 45)
    f = lambda q: moved(q, 0, 0, 0.92)
    return i.plate(f(shaft), STEEL, 0.4).plate(f(tail), GOLD, 0.5).gem(f(head), CYAN, f(turned([(64, 18)], 45))[0])


def magic():
    i = Icon("#a45cff")
    i.gem(ring(64, 54, 36, 8, math.pi / 8), VIOLET, (54, 42))
    claw = [(14, 40), (24, 16), (30, 34), (28, 58), (40, 82), (58, 96), (50, 110), (28, 98), (14, 72)]
    i.layer().plate(claw, GOLD, 0.55, (26, 74)).plate(moved(claw, 0, 0, 1, True), GOLD, 0.55, (102, 74))
    return i.layer().plate([(44, 96), (84, 96), (94, 122), (34, 122)], STEEL, 0.66).gem(ring(64, 108, 8, 6), VIOLET)


def luck():
    i = Icon("#3dff84")
    i.line([(66, 70), (72, 94), (88, 118)], GOLD, 9).layer()
    leaf = [(64, 62), (44, 48), (36, 28), (46, 12), (64, 20), (82, 12), (92, 28), (84, 48)]
    for k in range(4):
        i.gem(turned(leaf, 45 + 90 * k, 64, 62), GREEN, turned([(62, 34)], 45 + 90 * k, 64, 62)[0])
    return i.layer().plate(ring(64, 62, 11, 6), GOLD, 0.5)


def cooldown():
    i = Icon("#25bbe6")
    i.gem([(36, 20), (92, 20), (88, 42), (68, 64), (88, 86), (92, 108), (36, 108), (40, 86), (60, 64), (40, 42)], CYAN, (64, 64))
    i.layer().plate([(24, 6), (104, 6), (100, 24), (28, 24)], GOLD, 0.6).plate([(28, 104), (100, 104), (104, 122), (24, 122)], GOLD, 0.6)
    return i


def loot_range():
    i = Icon("#ff4a55")
    arc = [(64 + r * math.cos(a), 62 + r * math.sin(a)) for r, seq in ((50, range(9)), (22, range(8, -1, -1))) for a in [math.pi * k / 8 for k in seq]]
    i.plate(arc, RED, 0.0 + 0.86, (64, 98))
    for x in (14, 86):
        i.plate([(x, 38), (x + 28, 38), (x + 28, 64), (x, 64)], RED, 0.6)
        i.plate([(x - 1, 10), (x + 29, 10), (x + 29, 38), (x - 1, 38)], GOLD, 0.6)
    return i


def seek():
    i = Icon("#25bbe6").line(ring(64, 64, 42, 40), GOLD, 11, True)
    for k in range(4):
        i.plate(turned([(57, 0), (71, 0), (68, 34), (60, 34)], 90 * k), STEEL if k % 2 else STEEL, 0.4)
    return i.layer().gem([(24, 64), (44, 47), (64, 41), (84, 47), (104, 64), (84, 81), (64, 87), (44, 81)], CYAN, (64, 58)).layer().plate(ring(64, 64, 13, 8), STEEL, 0.6).gem(ring(61, 60, 5, 6), BLADE)


def repair():
    teeth = []
    for k in range(32):
        a = math.tau * k / 32
        r = 38 if k % 4 in (0, 1) else 28
        teeth.append((44 + r * math.cos(a), 84 + r * math.sin(a)))
    i = Icon("#3dff84").plate(teeth, GOLD, 0.72, (44, 84)).plate(ring(44, 84, 13, 8), STEEL, 0.6)
    tool = [(53, 50), (44, 34), (46, 12), (56, 4), (56, 24), (64, 30), (72, 24), (72, 4), (82, 12), (84, 34), (75, 50), (74, 124), (54, 124)]
    return i.layer().plate(moved(turned(tool, 42), 8, -4, 0.92), BLADE, 0.6, turned([(64, 60)], 42)[0]).gem(moved(ring(64, 64, 8, 6), 6, -2), GREEN)


def mineral():
    i = Icon("#a45cff")
    i.plate([(8, 100), (24, 84), (52, 80), (88, 82), (112, 92), (122, 110), (96, 122), (30, 122)], STEEL, 0.6)
    i.layer().gem([(20, 48), (34, 40), (50, 92), (32, 104), (22, 90)], VIOLET, (34, 72))
    i.gem([(108, 40), (118, 54), (106, 96), (90, 102), (82, 88)], VIOLET, (101, 70))
    return i.layer().gem([(64, 2), (84, 26), (82, 92), (64, 108), (44, 92), (44, 26)], VIOLET, (57, 34))


def gear():
    teeth = []
    for k in range(32):
        a = math.tau * (k - 0.5) / 32
        r = 60 if k % 4 in (0, 1) else 45
        teeth.append((64 + r * math.cos(a), 64 + r * math.sin(a)))
    return Icon().plate(teeth, GOLD, 0.74, (64, 64)).layer().plate(ring(64, 64, 26, 8, math.pi / 8), STEEL, 0.8).gem(ring(64, 64, 18, 6), CYAN, (59, 57))


def hammer(icon, palette=STEEL, turn=45, dx=0, dy=0, size=1.0):
    """War hammer, head at the top right."""
    put = lambda pts: moved(turned(pts, turn), dx, dy, size)
    icon.plate(put([(58, 44), (70, 44), (70, 122), (58, 122)]), STEEL, 0.4)
    icon.plate(put(ring(64, 122, 9, 6, math.pi / 6)), GOLD, 0.5)
    icon.layer()
    icon.plate(put([(30, 10), (98, 10), (98, 50), (30, 50)]), palette, 0.66)
    for x in (18, 86):
        icon.plate(put([(x, 4), (x + 24, 4), (x + 24, 56), (x, 56)]), GOLD, 0.6)
    return icon.gem(put(ring(64, 30, 9, 6)), CYAN)


def stones(icon):
    """Broken masonry at the bottom left."""
    icon.plate([(6, 62), (36, 58), (44, 76), (30, 88), (6, 86)], STEEL, 0.62)
    icon.plate([(4, 92), (28, 92), (40, 84), (56, 98), (52, 122), (4, 122)], STEEL, 0.66)
    return icon.plate([(60, 102), (82, 96), (94, 108), (90, 122), (58, 122)], STEEL, 0.62)


def siege_hammer():
    return hammer(stones(Icon("#ffb13d")).layer(), BLADE, 45, 8, -8, 0.92)


def breaker():
    i = stones(Icon("#ff8a3d"))
    crack = [(38, 38), (54, 44), (62, 26), (70, 48), (94, 40), (80, 60), (102, 74), (76, 76), (80, 100), (60, 82), (42, 96), (46, 74), (24, 66), (46, 58)]
    i.layer().gem(crack, GOLD, (62, 64))
    return sword(i.layer(), 45, 8, -8, 0.86, RED)


def plunder():
    i = Icon("#25bbe6")
    i.gem([(38, 8), (52, 24), (48, 60), (30, 60), (24, 28)], CYAN, (34, 30)).gem([(92, 12), (104, 30), (96, 60), (78, 60), (76, 28)], CYAN, (88, 32))
    i.layer().gem([(64, 0), (80, 20), (78, 62), (50, 62), (48, 20)], CYAN, (58, 26))
    i.layer().plate([(30, 52), (98, 52), (116, 84), (110, 112), (92, 124), (36, 124), (18, 112), (12, 84)], ("#4a2616", "#94582f", "#e0a468"), 0.7, (60, 90))
    i.layer().plate([(24, 46), (104, 46), (100, 64), (28, 64)], GOLD, 0.6)
    return i.layer().plate(ring(64, 94, 17, 8, math.pi / 8), GOLD, 0.66).gem(ring(64, 94, 10, 6), RED)


def phase():
    i = Icon("#a45cff")
    ghost = [(64, 14), (84, 24), (92, 48), (104, 78), (108, 116), (92, 104), (80, 120), (64, 106), (48, 120), (36, 104), (20, 116), (24, 78), (36, 48), (44, 24)]
    i.plate(moved(ghost, 14, 0, 0.9), ("#1d0b48", "#4a2590", "#7a4cc8"), 0.7).layer()
    i.gem(moved(ghost, -8, 0, 1.0), VIOLET, (50, 44))
    return i.layer().gem([(34, 46), (50, 54), (48, 62), (36, 58)], BLADE).gem([(78, 46), (62, 54), (64, 62), (76, 58)], BLADE)


def slash(i):
    return i.layer().plate(turned([(57, 0), (71, 0), (71, 128), (57, 128)], 45), RED, 0.4)


def music():
    i = Icon().plate([(44, 20), (112, 6), (112, 30), (44, 44)], GOLD, 0.55)
    i.plate([(44, 30), (55, 30), (55, 98), (44, 98)], GOLD, 0.4).plate([(101, 18), (112, 18), (112, 84), (101, 84)], GOLD, 0.4)
    return i.layer().gem(ring(36, 100, 21, 8, 0.3, 17), CYAN, (30, 95)).gem(ring(93, 86, 21, 8, 0.3, 17), CYAN, (87, 81))


def sfx():
    i = Icon().plate([(8, 44), (32, 44), (32, 84), (8, 84)], STEEL, 0.6).plate([(32, 44), (64, 14), (64, 114), (32, 84)], GOLD, 0.62)
    i.layer()
    for r in (26, 48):
        i.line([(68 + r * math.cos(a), 64 + r * math.sin(a)) for a in [-0.85 + k * 1.7 / 10 for k in range(11)]], CYAN, 9)
    return i


ICONS = {
    "assets/sprites/stats/clean/health.png": health,
    "assets/sprites/stats/clean/hp_regen.png": hp_regen,
    "assets/sprites/stats/clean/damage.png": damage,
    "assets/sprites/stats/clean/attack_speed.png": attack_speed,
    "assets/sprites/stats/clean/block_chance.png": block_chance,
    "assets/sprites/stats/clean/lifesteal_chance.png": lifesteal,
    "assets/sprites/stats/clean/movement_speed.png": movement_speed,
    "assets/sprites/stats/clean/crit_chance.png": crit,
    "assets/sprites/stats/attack_range.png": attack_range,
    "assets/sprites/stats/magic.png": magic,
    "assets/sprites/stats/luck.png": luck,
    "assets/sprites/stats/cooldown_reduction.png": cooldown,
    "assets/sprites/stats/loot_range.png": loot_range,
    "assets/sprites/icons/skill_seek.png": seek,
    "assets/sprites/icons/skill_repair.png": repair,
    "assets/sprites/icons/skill_breaker.png": breaker,
    "assets/sprites/icons/skill_plunder.png": plunder,
    "assets/sprites/icons/skill_phase.png": phase,
    "assets/sprites/stats/structure_damage.png": siege_hammer,
    "assets/sprites/icons/mineral_currency.png": mineral,
    "assets/sprites/icons/settings.png": gear,
    "assets/sprites/icons/music.png": music,
    "assets/sprites/icons/music_muted.png": lambda: slash(music()),
    "assets/sprites/icons/sfx.png": sfx,
    "assets/sprites/icons/sfx_muted.png": lambda: slash(sfx()),
}


def main():
    columns = 6
    rows = -(-len(ICONS) // columns)
    page = "<body style='margin:0;background:transparent;line-height:0;width:%dpx'>%s</body>" % (
        columns * PX, "".join(draw().svg().replace('id="g"', 'id="g%d"' % n).replace("url(#g)", "url(#g%d)" % n) for n, draw in enumerate(ICONS.values())))
    with tempfile.TemporaryDirectory() as folder:
        source, shot = Path(folder) / "icons.html", Path(folder) / "icons.png"
        source.write_text(page)
        subprocess.run([os.environ.get("CHROMIUM", "/opt/pw-browsers/chromium"), "--headless", "--no-sandbox", "--hide-scrollbars",
            "--default-background-color=00000000", "--window-size=%d,%d" % (columns * PX, rows * PX), "--screenshot=%s" % shot, source.as_uri()],
            check=True, capture_output=True)
        sheet = Image.open(shot).convert("RGBA")
    for n, path in enumerate(ICONS):
        x, y = n % columns * PX, n // columns * PX
        (ROOT / path).parent.mkdir(parents=True, exist_ok=True)
        sheet.crop((x, y, x + PX, y + PX)).save(ROOT / path, optimize=True)
    if "--sheet" in sys.argv:
        view = Image.new("RGB", (11 * 108 + 12, -(-len(ICONS) // 11) * 190), "#23262e")
        for n, path in enumerate(ICONS):
            icon = Image.open(ROOT / path)
            x, y = n % 11 * 108 + 6, n // 11 * 190 + 6
            for size, dx, dy in ((96, 0, 0), (34, 0, 110), (20, 50, 116)):
                small = icon.resize((size, size), Image.LANCZOS)
                view.paste(small, (x + dx, y + dy), small)
        view.save(sys.argv[sys.argv.index("--sheet") + 1])


if __name__ == "__main__":
    main()
