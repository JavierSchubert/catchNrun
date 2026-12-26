"""The five buildings and the Item Shop."""
import math
import random

import bpy  # first: it provides mathutils
from mathutils import Vector

from kit import (Model, box, gem, hull, join, keys, lathe, leaf, prism, pulse, ring, rock, sin, smooth, spline, sweep)


def foundation(m, cells, h=0.34, seed=1, blocks=None):
    """Plinth of big cut basalt stones on the footprint; lava shines through cracks in the stones."""
    rng = random.Random(seed)
    s = cells * 0.98
    n = blocks or cells * 2
    m.add(box(s * 0.9, s * 0.9, h * 0.8), "basalt_dark", bevel=0)
    w = s / n
    sides = []
    for side in range(4):
        a = math.radians(side * 90)
        c, sn = round(math.cos(a)), round(math.sin(a))
        spot = lambda x, y, c=c, sn=sn: (x * c - y * sn, x * sn + y * c)
        sides.append(spot)
        for i in range(n - 1):
            corner = i == 0
            x = -s / 2 + w * (i + 0.5)
            wide = w * (1.0 if corner else rng.uniform(0.9, 0.98))
            deep = w * (1.0 if corner else rng.uniform(0.86, 1.02))
            hh = h * (1.14 if corner else rng.uniform(0.78, 1.0))
            stone = box(wide, deep, hh, top=(0.86, 0.86))
            m.add(stone, "basalt" if rng.random() < 0.75 else "basalt_light", loc=(*spot(x, -s / 2 + deep * 0.5), 0), rot=(0, 0, side * 90 + rng.uniform(-2, 2)), bevel=0.032, jitter=0.03, seed=side * 9 + i + seed)
            if rng.random() < 0.6:  # low step in front of the gap to the next stone
                q = rng.uniform(0.1, 0.16)
                m.add(rock(rng, q, q * 0.8, q * 0.9, 9), "basalt_light", loc=(*spot(x + w / 2, -s / 2 + w * 0.12), 0), bevel=0.012)
        for i in range(n):
            q = rng.uniform(0.1, 0.18)
            m.add(rock(rng, q, q, q * 0.8, 10), "basalt", loc=(*spot(rng.uniform(-s * 0.36, s * 0.36), -s * 0.5 + w * 1.05), h * 0.7), bevel=0.012)
    for side, spot in enumerate(sides):
        out = (*spot(0, -0.62), 0.78)
        for k in range(max(1, cells - 1)):
            x = -s / 2 + s * (k + rng.uniform(0.25, 0.75)) / max(1, cells - 1)
            x = max(-s * 0.36, min(s * 0.36, x))
            d = rng.choice((-1, 1)) * min(w, 0.4)
            top = [(x + d * 0.75, -s / 2 + w * 0.92, h), (x + d * 0.3, -s / 2 + w * 0.62, h), (x + d * 0.42, -s / 2 + w * 0.38, h), (x, -s / 2 + w * 0.14, h), (x + d * 0.1, -s / 2, h * 0.7), (x - d * 0.18, -s / 2, h * 0.36), (x - d * 0.08, -s / 2, 0.03)]
            twig = [top[2], (x + d * 0.85, -s / 2 + w * 0.26, h), (x + d * 1.05, -s / 2 + w * 0.05, h), (x + d * 1.15, -s / 2, h * 0.62)]
            twig2 = [top[3], (x - d * 0.35, -s / 2 + w * 0.3, h), (x - d * 0.6, -s / 2 + w * 0.24, h)]
            for path, width in ((top, 0.036), (twig, 0.024), (twig2, 0.018)):
                m.crack([(*spot(px, py), pz) for px, py, pz in path], out, width, seed=seed + side * 7 + k)


def claw(h, d, t=0.16):
    """Peaked corner guard with a front ridge: base at the origin, leans inwards (+y)."""
    w = t / 2
    p = [(0, -0.07, 0), (0, -0.05, h * 0.5), (0, d * 0.42, h), (0, d * 0.8, h * 0.93)]
    for s in (-1, 1):
        p += [(s * w, 0.02, 0), (s * w * 1.18, 0.06, h * 0.5), (s * w * 0.72, d * 0.42, h * 0.82), (s * w, d, 0), (s * w * 0.9, d, h * 0.55)]
    return hull(p)


def rib(m, a, line, width, mat="gold", bone="root", tier=1, thick=0.07):
    """Hard-edged golden band that follows `line` ((radius, z) from below) in direction a."""
    ar = math.radians(a)
    o, t = Vector((math.sin(ar), -math.cos(ar), 0)), Vector((math.cos(ar), math.sin(ar), 0))
    row = lambda side, lift: [tuple(o * (q + lift) + t * side * width * k + Vector((0, 0, z + lift * 0.5))) for (q, z, *_), k in zip(line, [p[2] if len(p) > 2 else 1 for p in line])]
    m.add(leaf(row(-0.5, 0), row(0, width * 0.22), row(0.5, 0), cut=True, thick=thick, rim=0.16, sunk=0.14, out=o + Vector((0, 0, 0.5))), mat, bone, tier=tier)


def corner(m, a, r, z, h, d, t, glow="energy"):
    """Guard, side windows and a collar on one corner of a base; a: direction in degrees."""
    ar = math.radians(a)
    at = dict(loc=(math.sin(ar) * r, -math.cos(ar) * r, z), rot=(0, 0, a))
    m.add(claw(h, d, t), "gold_dark", bevel=0.03, **at)
    w = t * 0.36  # raised, peaked front plate
    m.add(leaf([(-w, -0.012, 0.02), (-w * 1.25, 0.005, h * 0.48), (0, d * 0.38, h * 1.02)], [(0, -0.1, 0), (0, -0.085, h * 0.5), (0, d * 0.38, h * 1.02)], [(w, -0.012, 0.02), (w * 1.25, 0.005, h * 0.48), (0, d * 0.38, h * 1.02)], cut=True, thick=0.05, rim=0.12, sunk=0.1, out=(0, -1, 0.4)), "gold", **at)
    m.add(join(*[([(x + s * t * 0.5, y, q) for x, y, q in box(0.07, d * 0.7, h * 0.5, top=(0.6, 0.8))[0]], box(1, 1, 1)[1]) for s in (-1, 1)]), "tech",
          loc=(math.sin(ar) * (r - d * 0.62), -math.cos(ar) * (r - d * 0.62), z), rot=(0, 0, a), bevel=0.014)
    for s in (-1, 1):
        q = (s * (t * 0.5 + 0.045), d * 0.5)
        c, k = math.cos(ar), math.sin(ar)
        m.add(box(0.03, d * 0.34, h * 0.16), glow, loc=(math.sin(ar) * r + q[0] * c - q[1] * k, -math.cos(ar) * r + q[0] * k + q[1] * c, z + h * 0.2), rot=(0, 0, a))


def bolts(m, bone, centre, r, n, z=0.0, size=0.016, rot=(0, 0, 0), mat="tech_light", mir=False, phase=0.0):
    """Ring of rivets around a disc axis."""
    pts = []
    for i in range(n):
        a = math.tau * (i + phase) / n
        v, f = lathe([(0, 0), (size, 0), (size * 0.7, size * 0.7), (0, size * 0.8)], 6)
        pts.append(([(x + math.cos(a) * r, y + math.sin(a) * r, q + z) for x, y, q in v], f))
    m.add(join(*pts), mat, bone, loc=centre, rot=rot, mir=mir, bevel=0, panel=False)


def cable(m, pts, r=0.05, bone="root", mir=False, mat="tech_light"):
    """Ribbed hose."""
    m.add(sweep([(*p, r, r) for p in pts], 10, sides=8), "tech", bone, mir=mir, bevel=0)
    line = spline(pts, 9)
    for i in range(1, 8):
        d = (line[i + 1] - line[i - 1]).normalized() * r * 0.28
        m.add(sweep([(*(line[i] - d), r * 1.35, r * 1.35), (*(line[i] + d), r * 1.35, r * 1.35)], 2, sides=8), mat, bone, mir=mir, bevel=0)


def common_anims(m, top, parts=()):
    """build: rises out of the ground, then its moving parts unfold; destroy: sinks and tilts."""
    @m.anim("build", 1.6, loop=False)
    def build(t):
        p = {"root": {"loc": (0, 0, -top * (1 - smooth(0, 0.6, t))), "scale": (1, 1, 0.6 + 0.4 * smooth(0, 0.6, t))}}
        for i, b in enumerate(parts):
            a = 0.5 + 0.3 * i / max(1, len(parts))
            p[b] = {"scale": keys(t, (a, 0.0), (a + 0.15, 1.15), (min(1, a + 0.2), 1.0))}
        return p

    @m.anim("hit", 0.35, loop=False)
    def hit(t):
        k = 1 - t
        return {"root": {"loc": (0.05 * k * sin(t, 3), 0.02 * k * sin(t, 4), 0), "rot": (0, 1.8 * k * sin(t, 3), 0)}}

    @m.anim("destroy", 1.4, loop=False)
    def destroy(t):
        p = {"root": {"loc": (0.05 * sin(t, 9) * (1 - t), 0, -top * 1.05 * smooth(0.25, 1, t)), "rot": (9 * smooth(0.1, 0.9, t), 14 * smooth(0.15, 1, t), 0)}}
        for b in parts:
            p[b] = {"scale": 1 - smooth(0, 0.3, t)}
        return p


def wall():
    m = Model("wall")
    foundation(m, 1, 0.24, seed=3, blocks=3)
    m.bone("crystal", (0, 0, 0.42))
    # stacked rock shoulders and the crystal socket
    m.add(box(0.3, 0.62, 0.5, top=(0.8, 0.8)), "basalt", loc=(0.27, 0.02, 0.18), mir=True, jitter=0.02)
    m.add(box(0.34, 0.4, 0.26, top=(0.75, 0.8)), "tech", loc=(0, 0, 0.18))
    m.add(gem(0.12, 0.16, 0.12, sides=6, waist=0.5), "energy", "crystal", loc=(0, 0, 0.46))
    # gold armour: shoulder plates, tall blades beside the crystal, front bracket
    m.add(prism([(0.13, 0.24), (0.43, 0.24), (0.45, 0.66), (0.13, 0.66)], 0.6), "basalt", mir=True, bevel=0.04)
    m.add(prism([(0.12, 0.58), (0.46, 0.58), (0.5, 0.68), (0.41, 0.84), (0.2, 0.84), (0.12, 0.76)], 0.52), "gold", mir=True, bevel=0.035)
    m.add(prism([(0.3, 0.3), (0.42, 0.3), (0.49, 0.6), (0.36, 0.6)], 0.24), "gold_dark", mir=True, bevel=0.025)
    for y in (-0.31, 0.31):
        m.add(prism([(0.2, 0.36), (0.36, 0.36), (0.38, 0.52), (0.18, 0.52)], 0.05), "tech", loc=(0, y, 0), mir=True, bevel=0.012)
        m.add(box(0.1, 0.03, 0.04), "energy", loc=(0.28, y * 1.09, 0.42), mir=True)
    blade = prism([(0.14, 0.6), (0.3, 0.6), (0.31, 0.95), (0.22, 1.2), (0.13, 1.06), (0.17, 0.9)], 0.2)
    m.add(blade, "gold", mir=True, bevel=0.025)
    m.add(box(0.07, 0.3, 0.42), "tech", loc=(0.15, 0, 0.56), mir=True, bevel=0.01)
    m.add(prism([(-0.17, 0.05), (0.17, 0.05), (0.15, 0.36), (0.09, 0.46), (-0.09, 0.46), (-0.15, 0.36)], 0.14), "gold", loc=(0, -0.38, 0), rot=(-12, 0, 0))
    m.add(box(0.15, 0.03, 0.06), "energy", loc=(0, -0.435, 0.17), rot=(-12, 0, 0))
    for y in (-0.16, 0.16):
        m.add(prism([(0.2, 0.7), (0.42, 0.62), (0.45, 0.7), (0.3, 0.84), (0.2, 0.86)], 0.09), "gold_dark", loc=(0, y, 0), mir=True, bevel=0.012)
    m.add(ring(0.13, 0.05, 0.06, 6, z=0.47), "gold", bevel=0.01)
    m.add(ring(0.12, 0.03, 0.04, 6, z=0.98), "gold", bevel=0.008)
    cable(m, [(0.3, -0.3, 0.3), (0.2, -0.34, 0.42), (0.13, -0.2, 0.5)], 0.045, mir=True)
    m.add(prism([(-0.15, 0.05), (0.15, 0.05), (0.1, 0.42), (-0.1, 0.42)], 0.12), "gold_dark", loc=(0, 0.38, 0), rot=(12, 0, 0))
    # tier 2: shoulder spikes; tier 3: second crystal pair; tier 4: crown and shield ring
    m.bone("ring", (0, 0, 0.98))
    m.add(sweep([(0.4, 0, 0.62, 0.16, 0.2), (0.52, 0, 0.8, 0.12, 0.14), (0.5, 0, 1.04, 0.01, 0.01)], 6), "gold", mir=True, tier=2)
    m.add(box(0.05, 0.34, 0.05), "energy", loc=(0.462, 0, 0.5), mir=True, tier=2)
    for y in (-0.27, 0.27):
        m.add(gem(0.06, 0.12, 0.05, sides=5, waist=0.2), "energy", "crystal", loc=(0.27, y, 0.74), rot=(-y * 40, 12, 0), mir=True, tier=3)
    m.add(prism([(0.16, 0.3), (0.4, 0.3), (0.34, 0.56), (0.2, 0.62)], 0.1), "ceramic", loc=(0, -0.29, 0), mir=True, tier=3)
    for a in (45, 135, 225, 315):
        m.add(ring(0.4, 0.03, 0.06, 6, a - 28, a + 28), "energy", "ring", loc=(0, 0, 0.98), tier=4)
    m.add(sweep([(0.2, 0, 1.08, 0.12, 0.12), (0.3, 0, 1.26, 0.1, 0.1), (0.2, 0, 1.5, 0.01, 0.01)], 6), "gold", mir=True, tier=4)

    @m.anim("idle", 3.0)
    def idle(t):
        return {"crystal": {"scale": 1 + 0.035 * sin(t), "loc": (0, 0, 0.012 * sin(t))}, "ring": {"rot": (0, 0, 90 * t)}}

    @m.anim("upgrade", 1.0, loop=False)
    def upgrade(t):
        return {"crystal": {"rot": (0, 0, 360 * smooth(0, 1, t)), "scale": 1 + 0.35 * pulse(0, 0.4, 0.5, 1, t)},
                "root": {"scale": 1 + 0.05 * pulse(0, 0.3, 0.5, 1, t)}}
    common_anims(m, 1.4, ("crystal", "ring"))
    return m


def tower():
    m = Model("tower")
    foundation(m, 2, 0.34, seed=5)
    m.bone("turret", (0, 0, 1.12))
    m.bone("barrel_l", (0.27, -0.1, 1.55), "turret", mir=True)
    m.bone("core", (0, 0.05, 1.95), "turret")
    # stepped octagonal plinth and waisted column
    m.add(lathe([(0, 0.2), (0.78, 0.2), (0.78, 0.46), (0.62, 0.54), (0.56, 0.62), (0, 0.62)], 8, phase=22.5), "tech")
    m.add(lathe([(0.66, 0.46), (0.7, 0.5), (0.66, 0.58), (0.62, 0.54), (0.66, 0.46)], 8, phase=22.5), "tech_light", bevel=0.01)
    m.add(lathe([(0.5, 0.58), (0.36, 0.86), (0.38, 1.12), (0, 1.12)], 8, phase=22.5), "tech")
    for i in range(4):
        a = 45 + i * 90
        ar = math.radians(a)
        corner(m, a, 1.12, 0.24, 0.62, 0.54, 0.46)
        # ribs up the column
        rib(m, a, [(0.74, 0.44, 1.1), (0.56, 0.66, 0.8), (0.44, 0.9, 0.7), (0.5, 1.16, 1.2)], 0.24)
        b = math.radians(i * 90)
        m.add(box(0.09, 0.04, 0.34), "energy", loc=(math.sin(b) * 0.41, -math.cos(b) * 0.41, 0.7), rot=(8, 0, i * 90))
        cable(m, [(math.sin(b) * 0.62, -math.cos(b) * 0.62, 0.5), (math.sin(b + 0.3) * 0.56, -math.cos(b + 0.3) * 0.56, 0.72), (math.sin(b + 0.36) * 0.42, -math.cos(b + 0.36) * 0.42, 0.95), (math.sin(b + 0.3) * 0.4, -math.cos(b + 0.3) * 0.4, 1.12)], 0.055)
        m.add(prism([(-0.1, 0.62), (0, 0.55), (0.1, 0.62), (0.07, 0.98), (0, 1.08), (-0.07, 0.98)], 0.05), "tech_light", loc=(math.sin(b) * 0.4, -math.cos(b) * 0.4, 0), rot=(8, 0, i * 90), bevel=0.012, pivot=True)
    bolts(m, "root", (0, 0, 0.46), 0.7, 16)
    T = "turret"
    # collar, turret body
    m.add(prism([(-0.5, 1.3), (-0.34, 1.12), (0, 0.98), (0.34, 1.12), (0.5, 1.3), (0.3, 1.34), (0, 1.2), (-0.3, 1.34)], 0.2), "gold", T, loc=(0, -0.34, 0), bevel=0.025)
    m.add(lathe([(0, 1.1), (0.42, 1.1), (0.5, 1.26), (0.36, 1.4), (0, 1.4)], 8, phase=22.5), "tech_light", T)
    m.add(prism([(-0.42, 1.24), (0.4, 1.24), (0.52, 1.5), (0.44, 1.82), (0.05, 1.92), (-0.36, 1.78), (-0.5, 1.5)], 0.62, axis="x"), "tech", T, bevel=0.04)
    m.add(prism([(-0.5, 1.42), (-0.4, 1.4), (-0.3, 1.72), (0.05, 1.86), (0.42, 1.76), (0.5, 1.8), (0.1, 2.0), (-0.4, 1.86)], 0.3, axis="x"), "gold", T)
    # side discs
    disc = lathe([(0, 0), (0.3, 0), (0.34, 0.05), (0.34, 0.13), (0.27, 0.17), (0.25, 0.13), (0, 0.13)], 20)
    m.add(disc, "gold", T, loc=(0.36, 0.12, 1.56), rot=(0, 90, 0), mir=True, bevel=0.012)
    m.add(lathe([(0, 0.13), (0.24, 0.13), (0.24, 0.16), (0, 0.16)], 20), "tech", T, loc=(0.36, 0.12, 1.56), rot=(0, 90, 0), mir=True, bevel=0)
    m.add(ring(0.19, 0.045, 0.05, 20, z=0.16), "energy", T, loc=(0.36, 0.12, 1.56), rot=(0, 90, 0), mir=True)
    m.add(ring(0.115, 0.02, 0.03, 20, z=0.155), "energy", T, loc=(0.36, 0.12, 1.56), rot=(0, 90, 0), mir=True)
    bolts(m, T, (0.36, 0.12, 1.56), 0.3, 10, 0.145, rot=(0, 90, 0), mir=True, mat="gold_dark")
    for q in range(3):
        m.add(lathe([(0.27, 0.0), (0.37, 0.03), (0.37, 0.12), (0.285, 0.19), (0.27, 0.0)], 8, q * 120 + 40, q * 120 + 130), "gold", T, loc=(0.36, 0.12, 1.56), rot=(0, 90, 0), mir=True, bevel=0.01)
    m.add(prism([(-0.1, 1.8), (0.1, 1.8), (0.07, 1.92), (-0.07, 1.92)], 0.05), "energy", T, loc=(0, -0.44, -0.06), rot=(-32, 0, 0), pivot=True)
    m.add(box(0.12, 0.34, 0.03), "tech_light", T, loc=(0, -0.1, 1.93), rot=(18, 0, 0), bevel=0.01)
    # cooling fins, hoses and lights at the back and on the roof
    for i in range(5):
        m.add(box(0.5, 0.03, 0.3, top=(0.8, 1)), "tech_light", T, loc=(0, 0.44 + 0.05 * i, 1.42 + 0.02 * i), bevel=0.008)
    cable(m, [(0.2, 0.52, 1.4), (0.34, 0.62, 1.55), (0.32, 0.5, 1.78), (0.2, 0.3, 1.84)], 0.05, T, mir=True)
    m.add(box(0.05, 0.26, 0.03), "energy", T, loc=(0.24, -0.28, 1.72), rot=(-28, 0, 0), mir=True)
    m.add(prism([(-0.42, 1.36), (-0.2, 1.3), (0.1, 1.32), (0.2, 1.42), (0.0, 1.5), (-0.36, 1.48)], 0.06, axis="x"), "gold_dark", T, loc=(0.35, -0.02, 0), mir=True, bevel=0.012)
    # twin barrels, pointing to -Y
    B = "barrel_l"
    at = dict(loc=(0.27, -0.3, 1.52), rot=(90, 0, 0), mir=True)
    m.add(lathe([(0, 0), (0.15, 0), (0.15, 0.42), (0.12, 0.62), (0, 0.62)], 12), "tech", B, bevel=0.012, **at)
    m.add(lathe([(0.15, 0.02), (0.2, 0.02), (0.2, 0.14), (0.15, 0.16)], 12), "gold", B, bevel=0.012, **at)
    m.add(lathe([(0.12, 0.42), (0.19, 0.42), (0.205, 0.58), (0.14, 0.64), (0.12, 0.42)], 12), "gold", B, bevel=0.012, **at)
    m.add(lathe([(0, 0.6), (0.12, 0.6), (0.12, 0.8), (0.095, 0.83), (0, 0.83)], 12), "tech_light", B, bevel=0.01, **at)
    m.add(lathe([(0, 0.825), (0.08, 0.825), (0.05, 0.86), (0, 0.87)], 12), "energy_core", B, **at)
    for a in (0, 120, 240):
        ar = math.radians(a)
        m.add(box(0.032, 0.2, 0.03), "energy", B, loc=(0.27 + math.sin(ar) * 0.135, -0.56, 1.52 + math.cos(ar) * 0.135 - 0.01), mir=True)
    for i in range(4):
        m.add(ring(0.152, 0.02, 0.016, 20, z=0.19 + 0.042 * i), "tech_light", B, bevel=0, **at)
    m.add(ring(0.1, 0.03, 0.03, 20, z=0.83), "gold", B, bevel=0, **at)
    # horns and core crystal
    m.crescent(T, (0.3, 0.12, 1.62), (0.66, 0.12, 2.08), (0.3, -0.04, 2.66), 0.27, thick=0.1, inner=0.7)
    m.add(gem(0.12, 0.22, 0.16, 6, waist=0.12), "energy", "core", loc=(0, 0.05, 1.98))
    # tiers
    m.add(sweep([(0.5, 0.3, 1.46, 0.16, 0.2), (0.7, 0.46, 1.62, 0.12, 0.14), (0.74, 0.5, 1.94, 0.012, 0.012)], 7), "gold", T, mir=True, tier=2)
    m.add(prism([(-0.12, 0.5), (0.12, 0.5), (0.1, 0.8), (0, 0.92), (-0.1, 0.8)], 0.1), "ceramic", loc=(0, -0.55, 0), rot=(10, 0, 0), tier=2)
    for i in range(4):
        ar = math.radians(i * 90)
        m.add(gem(0.09, 0.2, 0.08, 5, waist=0.16), "energy", loc=(math.sin(ar) * 0.84, -math.cos(ar) * 0.84, 0.34), rot=(-12, 0, i * 90), tier=3)
    m.add(prism([(-0.2, 1.88), (0.2, 1.88), (0.14, 2.06), (0, 2.14), (-0.14, 2.06)], 0.12), "ceramic", T, loc=(0, -0.24, 0), rot=(18, 0, 0), tier=3)
    for a in (0, 120, 240):
        m.add(ring(0.42, 0.045, 0.06, 7, a, a + 80), "energy", "core", loc=(0, 0.05, 2.08), tier=4)
    m.add(sweep([(0.14, 0.34, 1.8, 0.14, 0.16), (0.2, 0.52, 2.12, 0.12, 0.14), (0.1, 0.4, 2.62, 0.012, 0.012)], 8), "gold", T, mir=True, tier=4)

    @m.anim("idle", 6.0)
    def idle(t):
        return {"turret": {"rot": (0, 0, 28 * sin(t))}, "core": {"rot": (0, 0, 360 * t), "loc": (0, 0, 0.03 * sin(t, 2))}}

    @m.anim("fire", 0.6, loop=False)
    def fire(t):
        k = lambda a: pulse(a, a + 0.06, a + 0.08, a + 0.45, t)
        return {"barrel_l": {"loc": (0, 0.17 * k(0.0), 0)}, "barrel_r": {"loc": (0, 0.17 * k(0.25), 0)},
                "turret": {"rot": (-2.5 * (k(0) + k(0.25)), 0, 0)}, "core": {"scale": 1 + 0.25 * (k(0) + k(0.25)), "rot": (0, 0, 360 * smooth(0, 1, t))}}

    @m.anim("upgrade", 1.0, loop=False)
    def upgrade(t):
        return {"turret": {"rot": (0, 0, 360 * smooth(0, 1, t)), "loc": (0, 0, 0.12 * pulse(0, 0.35, 0.55, 1, t))},
                "core": {"scale": 1 + 0.5 * pulse(0, 0.4, 0.5, 1, t)}}
    common_anims(m, 2.7, ("turret", "core"))
    return m


def limb(m, points, width, depth, bone="root", mir=False, gap=0.05, taper=0.86, tier=1):
    """Jointed arm: a golden, chamfered shell per section on a dark, ribbed core. points: (x, y, z)."""
    pts = [Vector(p) for p in points]
    m.add(sweep([(*p, width * 0.62, depth * 0.62) for p in pts], len(pts) * 3, sides=8), "tech", bone, mir=mir, bevel=0, tier=tier)
    for i, (p, q) in enumerate(zip(pts, pts[1:])):
        d = q - p
        long = d.length - gap
        k = taper ** i
        rot = Vector((0, 0, 1)).rotation_difference(d).to_euler("XYZ")
        v, f = box(width * k, depth * k, long, top=(taper, taper))
        turn = rot.to_matrix()
        out = turn @ Vector((width * 0.12, 0, 0))
        m.add(([tuple(turn @ Vector(c) + p + d.normalized() * gap / 2) for c in v], f), "gold", bone, mir=mir, bevel=0.035, tier=tier)
        v, f = box(width * k * 0.55, depth * k * 1.06, long * 0.5, top=(taper, 1))
        m.add(([tuple(turn @ (Vector(c) + Vector((0, 0, long * 0.25))) + p + d.normalized() * gap / 2) for c in v], f), "tech_light", bone, mir=mir, bevel=0.015, tier=tier)


def side_disc(m, bone, loc, glow="energy", r=0.3, rot=90):
    """Gold disc with a glowing ring, facing +X (mirrored to -X)."""
    k = r / 0.34
    at = dict(loc=loc, rot=(0, rot, 0), mir=True, scale=k)
    m.add(lathe([(0, 0), (0.3, 0), (0.34, 0.05), (0.34, 0.16), (0.27, 0.2), (0.25, 0.15), (0, 0.15)], 18), "gold", bone, bevel=0.012, **at)
    m.add(lathe([(0, 0.13), (0.24, 0.13), (0.24, 0.18), (0, 0.18)], 18), "tech", bone, bevel=0, **at)
    m.add(ring(0.17, 0.05, 0.05, 18, z=0.185), glow, bone, **at)


def crystal_mine():
    m = Model("crystal_mine")
    foundation(m, 2, 0.32, seed=8)
    m.bone("crystals", (0, 0, 0.45))
    m.bone("head", (0, 0, 1.75))
    m.bone("beam", (0, 0, 1.4), "head")
    # intake bowl
    m.add(lathe([(0.52, 0.42), (0.6, 0.72), (0.66, 0.74), (0.8, 0.7), (0.84, 0.4), (0.8, 0.22), (0.5, 0.22), (0.52, 0.42)], 16), "tech", bevel=0.012)
    m.add(lathe([(0, 0.36), (0.54, 0.36), (0.54, 0.42), (0, 0.46)], 16), "basalt_dark", bevel=0)
    for a in range(0, 360, 60):
        m.add(ring(0.72, 0.16, 0.12, 5, a - 86, a - 34, z=0.74), "gold", bevel=0.018)
    for a in (0, 60, 120, 180, 240, 300):
        ar = math.radians(a)
        big = a == 0
        m.add(prism([(-0.17, 0.12), (0.17, 0.12), (0.17, 0.6), (0.11, 0.84), (-0.11, 0.84), (-0.17, 0.6)] if big else
                    [(-0.08, 0.2), (0.08, 0.2), (0.08, 0.7), (0.06, 0.82), (-0.06, 0.82), (-0.08, 0.7)], 0.16), "gold",
              loc=(math.sin(ar) * 0.82, -math.cos(ar) * 0.82, 0), rot=(-8, 0, a), bevel=0.02)
        b = math.radians(a + 30)
        m.add(box(0.24, 0.03, 0.05), "energy", loc=(math.sin(b) * 0.84, -math.cos(b) * 0.84, 0.52), rot=(0, 0, a + 30))
    m.add(box(0.16, 0.03, 0.08), "energy", loc=(0, -0.93, 0.3), rot=(-8, 0, 0))
    bolts(m, "root", (0, 0, 0.74), 0.58, 20)
    for a in range(0, 360, 30):
        ar = math.radians(a)
        m.add(box(0.07, 0.12, 0.2, top=(0.7, 0.7)), "tech_light", loc=(math.sin(ar) * 0.55, -math.cos(ar) * 0.55, 0.5), rot=(0, 0, a), bevel=0.01)
    # crystals in the bowl
    for x, y, r, h, lx, ly, t in ((0, 0.02, 0.17, 0.42, 0, 0, 1), (-0.25, -0.12, 0.13, 0.24, -16, 9, 1), (0.27, -0.08, 0.13, 0.27, 16, 8, 1), (0.02, -0.3, 0.09, 0.1, 2, 20, 1), (-0.1, 0.27, 0.12, 0.2, -6, -16, 1),
                                  (0.06, 0.3, 0.1, 0.3, 4, -12, 2), (-0.24, 0.2, 0.08, 0.22, -14, -10, 2),
                                  (-0.02, -0.33, 0.09, 0.2, 0, 16, 3), (0.28, 0.2, 0.09, 0.3, 14, -8, 3)):
        m.add(gem(r, r * 1.5, 0.1, 6, waist=h), "energy", "crystals", loc=(x, y, 0.42), rot=(ly, lx, 20 * t), tier=t)
    # gantry: two jointed arms from side pods to the drill head
    side_disc(m, "root", (0.86, 0, 0.62), r=0.27)
    m.add(box(0.3, 0.42, 0.5, top=(0.8, 0.8)), "tech", loc=(0.8, 0, 0.24), mir=True, bevel=0.03)
    limb(m, [(0.86, 0, 0.66), (0.98, 0, 1.06), (0.78, 0, 1.46), (0.34, 0, 1.72)], 0.34, 0.4, mir=True, gap=0.03, taper=0.9)
    m.add(sweep([(0.93, -0.18, 0.8, 0.04, 0.04), (0.97, -0.175, 0.98, 0.04, 0.04)], 3), "energy", mir=True)
    m.add(sweep([(0.6, 0.56, 0.3, 0.07, 0.07), (0.78, 0.3, 0.86, 0.07, 0.07), (0.84, 0.14, 1.1, 0.07, 0.07)], 8, sides=6), "tech_light", mir=True, bevel=0)
    H = "head"
    m.add(lathe([(0, 1.7), (0.26, 1.7), (0.33, 1.8), (0.31, 1.94), (0.18, 2.06), (0, 2.06)], 6, phase=30), "gold", H, bevel=0.03)
    m.add(prism([(-0.13, 1.96), (0.13, 1.96), (0.15, 1.74), (0.08, 1.56), (-0.08, 1.56), (-0.15, 1.74)], 0.12), "gold", H, loc=(0, -0.27, 0), rot=(-12, 0, 0), bevel=0.025, pivot=True)
    m.add(box(0.34, 0.5, 0.2), "tech", H, loc=(0, 0, 1.54), bevel=0.02)
    m.add(box(0.1, 0.05, 0.12), "tech", H, loc=(0, -0.33, 1.78), rot=(-12, 0, 0), bevel=0.01)
    m.add(box(0.06, 0.03, 0.08), "energy", H, loc=(0, -0.352, 1.8), rot=(-12, 0, 0))
    m.add(lathe([(0.3, 1.72), (0.345, 1.76), (0.345, 1.82), (0.3, 1.84), (0.3, 1.72)], 6, phase=30), "tech_light", H, bevel=0.01)
    m.add(ring(0.1, 0.05, 0.03, 8, z=2.05), "energy", H)
    m.add(lathe([(0, 1.3), (0.15, 1.3), (0.21, 1.38), (0.21, 1.5), (0.17, 1.58), (0, 1.58)], 12), "tech", H, bevel=0.012)
    m.add(ring(0.2, 0.06, 0.05, 12, z=1.44), "gold", H, bevel=0.01)
    m.add(lathe([(0, 1.18), (0.05, 1.2), (0.1, 1.31), (0, 1.31)], 8), "energy_core", H)
    m.add(lathe([(0, 0.86), (0.035, 0.86), (0.05, 1.22), (0, 1.22)], 8), "energy", "beam")
    # tiers
    m.add(sweep([(0.3, 0, 1.86, 0.14, 0.2), (0.5, 0, 2.0, 0.12, 0.15), (0.54, 0, 2.28, 0.012, 0.012)], 7), "gold", H, mir=True, tier=2)
    m.add(sweep([(0, 0.88, 0.5, 0.26, 0.2), (0, 0.98, 0.95, 0.22, 0.16), (0, 0.8, 1.4, 0.16, 0.14), (0, 0.3, 1.74, 0.14, 0.12)], 8, up=(1, 0, 0), sides=6, phase=0.5), "gold", bevel=0.02, tier=3)
    for a in (45, 135, 225, 315):
        m.add(ring(0.46, 0.035, 0.05, 6, a - 30, a + 30), "energy", H, loc=(0, 0, 1.78), tier=3)

    @m.anim("idle", 3.2)
    def idle(t):
        d = 0.5 - 0.5 * math.cos(math.tau * t)
        return {"head": {"loc": (0, 0, -0.2 * d), "rot": (0, 0, 60 * math.sin(math.tau * t))},
                "beam": {"scale": (0.6 + 0.9 * d, 0.6 + 0.9 * d, 1)}, "crystals": {"scale": 1 + 0.03 * d}}

    @m.anim("income", 0.8, loop=False)
    def income(t):
        k = pulse(0, 0.25, 0.35, 1, t)
        return {"crystals": {"scale": 1 + 0.22 * k, "loc": (0, 0, 0.1 * k)}, "head": {"loc": (0, 0, 0.12 * k)}, "beam": {"scale": (1 + 2.5 * k, 1 + 2.5 * k, 1)}}

    @m.anim("upgrade", 1.0, loop=False)
    def upgrade(t):
        return {"head": {"rot": (0, 0, 360 * smooth(0, 1, t)), "loc": (0, 0, 0.15 * pulse(0, 0.35, 0.55, 1, t))}, "crystals": {"scale": 1 + 0.3 * pulse(0, 0.4, 0.5, 1, t)}}
    common_anims(m, 2.4, ("crystals", "beam", "head"))
    return m


def heal_tower():
    m = Model("heal_tower")
    foundation(m, 2, 0.32, seed=12)
    m.bone("core", (0, 0, 1.2))
    m.bone("ring", (0, 0, 1.72))
    m.bone("crystal", (0, 0, 2.3))
    G = "energy_heal"
    m.add(lathe([(0, 0.2), (0.72, 0.2), (0.62, 0.5), (0.42, 0.74), (0, 0.74)], 8, phase=22.5), "tech", bevel=0.03)
    m.add(lathe([(0, 0.7), (0.15, 0.7), (0.15, 1.9), (0, 1.9)], 8), G, "core")
    # four flared legs that climb to the collar
    for i in range(4):
        a = 45 + i * 90
        ar = math.radians(a)
        leg = prism([(-0.02, 0.2), (0.62, 0.2), (0.6, 0.56), (0.42, 0.92), (0.36, 1.24), (0.4, 1.56), (0.24, 1.44), (0.2, 1.1), (0.1, 0.78), (-0.02, 0.6)], 0.2, axis="x")
        m.add(leg, "tech", loc=(math.sin(ar) * 0.0, 0, 0), rot=(0, 0, a + 180), bevel=0.03)
        def rib(pts):
            return [(-math.sin(ar) * -q, math.cos(ar) * -q, zz, ww, tt) for q, zz, ww, tt in pts]
        m.add(sweep(rib([(0.76, 0.24, 0.2, 0.16), (0.7, 0.55, 0.2, 0.17), (0.53, 0.88, 0.16, 0.15), (0.42, 1.2, 0.14, 0.14), (0.54, 1.46, 0.24, 0.18), (0.92, 1.8, 0.01, 0.012)]), 12, sides=6, phase=0.5, up=(math.sin(ar), -math.cos(ar), 0.2)), "gold", bevel=0)
        m.add(sweep(rib([(0.86, 0.3, 0.07, 0.12), (0.8, 0.6, 0.08, 0.12), (0.68, 0.86, 0.01, 0.012)]), 8, up=(math.sin(ar), -math.cos(ar), 0.2)), "gold", bevel=0)
        for s in (-1, 1):
            sx, sy = math.cos(ar) * 0.12 * s, math.sin(ar) * 0.12 * s
            m.add(sweep([(math.sin(ar) * q + sx, -math.cos(ar) * q + sy, zz, ww, 0.03) for q, zz, ww in ((0.6, 0.5, 0.03), (0.46, 0.86, 0.035), (0.37, 1.2, 0.035), (0.4, 1.46, 0.02))], 8, up=(math.sin(ar), -math.cos(ar), 0.2)), G)
        corner(m, a, 1.16, 0.24, 0.6, 0.5, 0.4)
        b = math.radians(i * 90)
        # front shield between the legs
        at = dict(loc=(math.sin(b) * 0.76, -math.cos(b) * 0.76, 0), rot=(-16, 0, i * 90), pivot=True)
        m.add(prism([(-0.24, 0.52), (-0.1, 0.78), (0, 0.9), (0.1, 0.78), (0.24, 0.52), (0.1, 0.34), (0, 0.12), (-0.1, 0.34)], 0.12), "gold", bevel=0.02, **at)
        m.add(gem(0.08, 0.17, 0.17, 4, squash=0.6), G, loc=(math.sin(b) * 0.835, -math.cos(b) * 0.835, 0.5), rot=(-16, 0, i * 90))
        m.add(box(0.16, 0.03, 0.05), "energy", loc=(math.sin(b + 0.42) * 0.86, -math.cos(b + 0.42) * 0.86, 0.4), rot=(-20, 0, i * 90 + 24))
    m.add(ring(0.3, 0.1, 0.1, 16, z=1.5), "gold", bevel=0.012)
    m.add(ring(0.315, 0.09, 0.03, 20, z=1.5), G)
    bolts(m, "root", (0, 0, 1.55), 0.3, 12)
    for z in (0.78, 0.84, 0.9):
        m.add(ring(0.22, 0.05, 0.03, 20, z=z), "tech_light", bevel=0)
    m.add(ring(0.235, 0.06, 0.16, 16, z=1.5), "tech", bevel=0.01)
    # head
    m.add(lathe([(0, 1.8), (0.1, 1.72), (0.26, 1.92), (0.22, 2.04), (0.1, 2.06), (0, 2.06)], 6), "gold", bevel=0.02)
    m.add(lathe([(0, 2.05), (0.12, 2.05), (0.1, 2.1), (0, 2.1)], 6), G)
    m.crescent("root", (0.16, 0, 1.92), (0.44, 0, 2.2), (0.2, 0, 2.72), 0.2, thick=0.07, inlay=G, inner=0.7)
    m.add(gem(0.12, 0.26, 0.2, 6, squash=0.9), G, "crystal", loc=(0, 0, 2.36))
    for a in range(0, 360, 60):
        m.add(ring(0.92, 0.1, 0.03, 8, a, a + (48 if a % 120 else 36)), G, "ring", loc=(0, 0, 1.72))
    # tiers
    for i in range(4):
        ar = math.radians(45 + i * 90)
        m.add(gem(0.07, 0.16, 0.07, 5, waist=0.14), G, loc=(math.sin(ar) * 0.98, -math.cos(ar) * 0.98, 0.72), rot=(14, 0, 45 + i * 90), tier=2)
    for a in range(0, 360, 90):
        m.add(ring(0.6, 0.06, 0.035, 6, a + 10, a + 62), G, "ring", loc=(0, 0, 1.98), tier=3)
    m.add(prism([(-0.1, 1.0), (0.1, 1.0), (0.13, 1.3), (0, 1.46), (-0.13, 1.3)], 0.08), "ceramic", loc=(0, -0.3, 0), tier=3)
    m.add(prism([(-0.1, 1.0), (0.1, 1.0), (0.13, 1.3), (0, 1.46), (-0.13, 1.3)], 0.08), "ceramic", loc=(0, 0.3, 0), tier=3)
    m.add(sweep([(0, 0.2, 1.96, 0.1, 0.14), (0, 0.36, 2.22, 0.13, 0.12), (0, 0.22, 2.62, 0.012, 0.012)], 7, up=(1, 0, 0)), "gold", tier=4)
    m.add(sweep([(0, -0.2, 1.96, 0.1, 0.14), (0, -0.36, 2.22, 0.13, 0.12), (0, -0.22, 2.62, 0.012, 0.012)], 7, up=(1, 0, 0)), "gold", tier=4)
    for a in range(0, 360, 120):
        m.add(ring(1.02, 0.05, 0.03, 8, a, a + 70), G, "ring", loc=(0, 0, 1.5), tier=4)

    @m.anim("idle", 4.0)
    def idle(t):
        return {"ring": {"rot": (0, 0, 120 * t), "loc": (0, 0, 0.05 * sin(t))}, "crystal": {"rot": (0, 0, 360 * t), "loc": (0, 0, 0.05 * sin(t, 2))},
                "core": {"scale": (1 + 0.06 * sin(t, 2), 1 + 0.06 * sin(t, 2), 1)}}

    @m.anim("heal", 0.9, loop=False)
    def heal(t):
        k = pulse(0, 0.25, 0.35, 1, t)
        return {"ring": {"scale": 1 + 0.35 * k, "rot": (0, 0, 60 * smooth(0, 1, t)), "loc": (0, 0, 0.2 * k)}, "crystal": {"scale": 1 + 0.5 * k, "loc": (0, 0, 0.1 * k)},
                "core": {"scale": (1 + 0.4 * k, 1 + 0.4 * k, 1)}}

    @m.anim("upgrade", 1.0, loop=False)
    def upgrade(t):
        return {"ring": {"rot": (0, 0, 360 * smooth(0, 1, t)), "loc": (0, 0, -0.9 + 0.9 * smooth(0, 0.8, t))}, "crystal": {"scale": 1 + 0.5 * pulse(0, 0.4, 0.5, 1, t)}}
    common_anims(m, 2.7, ("core", "ring", "crystal"))
    return m


def research_center():
    m = Model("research_center")
    foundation(m, 2, 0.32, seed=21)
    V = "energy_research"
    m.bone("prism", (0, 0, 1.75))
    m.bone("ring", (0, 0, 1.5))
    hubs = [(-32, "a"), (32, "b"), (180, "c")]
    m.add(lathe([(0, 0.2), (0.86, 0.2), (0.8, 0.7), (0.62, 0.98), (0.44, 1.06), (0.44, 1.14), (0, 1.14)], 8, phase=22.5), "tech", bevel=0.03)
    m.add(lathe([(0.8, 0.7), (0.86, 0.74), (0.68, 1.02), (0.6, 0.98), (0.8, 0.7)], 8, phase=22.5), "tech_light", bevel=0.02)
    for i in range(8):
        rib(m, 22.5 + i * 45, [(1.0, 0.3, 1.15), (0.93, 0.74, 1.0), (0.7, 1.06, 0.8), (0.5, 1.16, 0.7)], 0.2)
    m.add(ring(0.86, 0.06, 0.07, 8, z=0.76), "gold", bevel=0.012)
    m.add(ring(0.42, 0.12, 0.1, 16, z=1.14), "tech_light", bevel=0.02)
    m.add(lathe([(0, 1.1), (0.34, 1.1), (0.34, 1.13), (0, 1.13)], 16), "tech", bevel=0)
    for q in (0.12, 0.2, 0.28):
        m.add(ring(q, 0.025, 0.03, 24, z=1.135), V)
    for i in range(8):
        a = i * 45
        ar = math.radians(a)
        at = dict(loc=(math.sin(ar) * 0.78, -math.cos(ar) * 0.78, 0), rot=(7, 0, a))
        door = i == 0
        m.add(prism([(-0.2, 0.16), (0.2, 0.16), (0.22, 0.52), (0.12, 0.78), (-0.12, 0.78), (-0.22, 0.52)], 0.12), "gold", bevel=0.025, **at)
        m.add(prism([(-0.12, 0.22), (0.12, 0.22), (0.13, 0.5), (0.07, 0.66), (-0.07, 0.66), (-0.13, 0.5)], 0.15), "tech", bevel=0, **at)
        m.add(prism([(-0.07, 0.24), (0.07, 0.24), (0.08, 0.5), (0.04, 0.6), (-0.04, 0.6), (-0.08, 0.5)], 0.17), V if i % 2 == 0 else "energy", **at)
        if door:
            m.add(prism([(-0.3, 0), (0.3, 0), (0.2, 0.2), (-0.2, 0.2)], 0.1, axis="z"), "gold", loc=(0, -1.0, 0.3), rot=(180, 0, 0))
    bolts(m, "root", (0, 0, 1.18), 0.42, 16)
    for a in (67.5, 112.5, 247.5, 292.5):
        ar = math.radians(a)
        cable(m, [(math.sin(ar) * 0.98, -math.cos(ar) * 0.98, 0.3), (math.sin(ar) * 1.0, -math.cos(ar) * 1.0, 0.62), (math.sin(ar) * 0.84, -math.cos(ar) * 0.84, 0.9), (math.sin(ar) * 0.6, -math.cos(ar) * 0.6, 1.04)], 0.06)
    # horns around the prism
    m.crescent("root", (0.42, 0, 0.98), (0.8, 0, 1.7), (0.1, 0, 2.56), 0.34, thick=0.13, inlay=None)
    m.add(prism([(0.4, 1.0), (0.62, 1.0), (0.74, 1.34), (0.6, 1.5), (0.5, 1.36)], 0.36), "gold", mir=True, bevel=0.035)
    m.plate([(0.02, 0.52, 1.0), (0.02, 0.62, 1.4), (0.06, 0.34, 2.0)], [(0.12, 0.6, 1.0), (0.13, 0.7, 1.42), (0.06, 0.34, 2.0)], [(0.24, 0.48, 1.0), (0.22, 0.56, 1.4), (0.06, 0.34, 2.0)], "gold", mir=True, thick=0.06)
    m.add(gem(0.2, 0.34, 0.5, 6), V, "prism", loc=(0, 0, 1.78))
    m.add(ring(0.33, 0.035, 0.03, 20, 20, 320), V, "ring", loc=(0, 0, 1.6))
    for a, k in hubs:
        ar = math.radians(a)
        x, y = math.sin(ar) * 1.0, -math.cos(ar) * 1.0
        if k != "c":
            x, y = math.copysign(0.78, x), -0.52
        m.bone("hub_" + k, (x, y, 1.14))
        m.add(lathe([(0, 0.24), (0.13, 0.24), (0.07, 0.5), (0.07, 0.94), (0, 0.94)], 8), "tech_light", loc=(x, y, 0), bevel=0.012)
        m.add(lathe([(0, 0.88), (0.08, 0.88), (0.19, 1.0), (0.17, 1.06), (0, 1.06)], 10), "gold", loc=(x, y, 0), bevel=0.014)
        m.add(lathe([(0, 1.06), (0.1, 1.06), (0.1, 1.15), (0, 1.17)], 10), "tech", loc=(x, y, 0), bevel=0.01)
        m.add(lathe([(0, 1.16), (0.06, 1.16), (0, 1.2)], 8), V, loc=(x, y, 0))
        for b in (0, 120, 240):
            m.add(ring(0.25, 0.035, 0.03, 7, b, b + 85), V, "hub_" + k, loc=(x, y, 1.14))
    # tiers
    for a in (0, 120, 240):
        m.add(ring(0.5, 0.05, 0.04, 8, a, a + 78), V, "ring", loc=(0, 0, 1.98), tier=2)
    for s in (-1, 1):
        m.add(gem(0.08, 0.18, 0.06, 5, waist=0.18), V, loc=(s * 0.8, 0.52, 0.34), rot=(-6, s * 6, 0), tier=2)
    m.add(sweep([(0.74, 0.1, 0.72, 0.2, 0.24), (0.92, 0.12, 1.1, 0.16, 0.2), (0.84, 0.1, 1.62, 0.012, 0.012)], 8), "gold", mir=True, tier=3)
    m.add(prism([(-0.14, 0.86), (0.14, 0.86), (0.17, 1.16), (0, 1.36), (-0.17, 1.16)], 0.08), "ceramic", loc=(0, -0.47, 0), rot=(12, 0, 0), tier=3)
    for a in (0, 90, 180, 270):
        m.add(gem(0.05, 0.12, 0.12, 4), V, "ring", loc=(math.cos(math.radians(a)) * 0.62, math.sin(math.radians(a)) * 0.62, 1.98), tier=3)

    def orbit(t, turns):
        p = {"prism": {"rot": (0, 0, 360 * t), "loc": (0, 0, 0.05 * sin(t))}, "ring": {"rot": (6 * sin(t), 6 * sin(t, 1, 0.25), -360 * turns * t)}}
        for i, (_, k) in enumerate(hubs):
            p["hub_" + k] = {"rot": (0, 0, 120 * turns * t * (1 if i % 2 else -1)), "loc": (0, 0, 0.03 * sin(t, 1, i / 3))}
        return p
    m.anim("idle", 6.0)(lambda t: orbit(t, 1))

    @m.anim("working", 2.0)
    def working(t):
        p = orbit(t, 2)
        p["prism"]["scale"] = 1 + 0.08 * sin(t, 2)
        return p

    @m.anim("upgrade", 1.0, loop=False)
    def upgrade(t):
        return {"prism": {"rot": (0, 0, 720 * smooth(0, 1, t)), "scale": 1 + 0.4 * pulse(0, 0.4, 0.5, 1, t)}, "ring": {"scale": 1 + 0.5 * pulse(0, 0.4, 0.5, 1, t)}}
    common_anims(m, 2.5, ("prism", "ring", "hub_a", "hub_b", "hub_c"))
    return m


def item_shop():
    m = Model("item_shop")
    foundation(m, 3, 0.36, seed=30)
    A = "energy_shop"
    m.bone("crystal", (0, 0, 2.6))
    m.bone("halo", (0, 0, 3.25))
    m.bone("lamps", (0, 0, 1.6))
    m.bone("goods", (0, 0, 0.8))
    m.add(lathe([(0, 0.24), (1.02, 0.24), (1.02, 0.44), (0.94, 0.5), (0, 0.5)], 8, phase=22.5), "tech", bevel=0.03)
    m.add(lathe([(0, 0.5), (0.62, 0.5), (0.62, 1.62), (0, 1.62)], 8, phase=22.5), "tech", bevel=0.02)
    for i in range(8):
        a = 22.5 + i * 45
        ar = math.radians(a)
        m.add(box(0.12, 0.14, 1.2, top=(0.8, 0.8)), "gold_dark", loc=(math.sin(ar) * 0.92, -math.cos(ar) * 0.92, 0.46), rot=(0, 0, a), bevel=0.02)
        b = i * 45
        br = math.radians(b)
        if i:
            m.add(box(0.36, 0.04, 0.5), A, loc=(math.sin(br) * 0.565, -math.cos(br) * 0.565, 0.78), rot=(0, 0, b))
    # curved octagonal canopy: cloth panels between gold ridges
    prof = [(1.42, 1.5), (1.2, 1.56), (0.96, 1.72), (0.72, 1.98), (0.5, 2.12)]
    m.add(lathe(prof + [(0.5, 2.04), (0.72, 1.9), (0.96, 1.64), (1.2, 1.48), (1.42, 1.42), (1.42, 1.5)], 8, phase=22.5), "cloth", bevel=0.012)
    m.add(lathe([(0.98, 1.68), (0.98, 1.76), (0.74, 2.02), (0.5, 2.17), (0.5, 2.05), (0.72, 1.9), (0.98, 1.68)], 8, phase=22.5), "tech_light", bevel=0.02)
    m.add(lathe([(0.95, 1.7), (1.02, 1.68), (1.02, 1.76), (0.95, 1.8), (0.95, 1.7)], 8, phase=22.5), "gold", bevel=0.012)
    m.add(lathe([(1.4, 1.4), (1.47, 1.4), (1.47, 1.52), (1.4, 1.53), (1.4, 1.4)], 8, phase=22.5), "gold", bevel=0.015)
    for i in range(8):
        a = math.radians(22.5 + i * 45)
        r = [(math.sin(a) * q * 1.01, -math.cos(a) * q * 1.01, z + 0.05, 0.12, 0.11) for q, z in prof]
        tip = (math.sin(a) * 1.62, -math.cos(a) * 1.62, 1.62, 0.02, 0.02)
        m.add(sweep([tip] + r, 9, up=(0, 0, 1)), "gold", bevel=0.012)
        if i % 2 == 0:
            x, y = math.sin(a) * 1.44, -math.cos(a) * 1.44
            m.add(box(0.02, 0.02, 0.14), "gold_dark", "lamps", loc=(x, y, 1.28), bevel=0)
            m.add(gem(0.085, 0.07, 0.12, 6, waist=0.14), A, "lamps", loc=(x, y, 1.08))
            m.add(lathe([(0, 0), (0.11, 0), (0.06, 0.06), (0, 0.07)], 6), "gold", "lamps", loc=(x, y, 1.26), bevel=0.006)
    # roof crown
    m.add(lathe([(0, 2.04), (0.52, 2.04), (0.44, 2.24), (0.3, 2.3), (0, 2.3)], 8, phase=22.5), "tech_light", bevel=0.03)
    m.add(ring(0.3, 0.1, 0.07, 16, z=2.31), "gold", bevel=0.015)
    m.crescent("root", (0.3, 0, 2.16), (0.66, 0, 2.52), (0.16, 0, 3.1), 0.28, thick=0.1, inlay=None)
    m.add(prism([(-0.13, 3.02), (0, 3.12), (0.13, 3.02), (0.08, 3.18), (0, 3.28), (-0.08, 3.18)], 0.08), "gold", loc=(0, 0, 0), bevel=0.015)
    for a in (55, 125, 235, 305):
        ar = math.radians(a)
        d = (math.sin(ar), -math.cos(ar))
        m.crescent("root", (d[0] * 0.78, d[1] * 0.78, 1.86), (d[0] * 1.16, d[1] * 1.16, 2.2), (d[0] * 0.84, d[1] * 0.84, 2.66), 0.24, thick=0.09, inlay=None, mir=False, face=(-d[1], d[0], 0))
    m.add(gem(0.15, 0.3, 0.26, 6), A, "crystal", loc=(0, 0, 2.62))
    for a in range(0, 360, 45):
        m.add(ring(0.98, 0.13, 0.12, 1, a + 25, a + 65), A, "halo", loc=(0, 0, 3.25))
    # front gable, terminal and goods
    m.add(prism([(-0.42, 1.5), (-0.3, 1.86), (0, 2.12), (0.3, 1.86), (0.42, 1.5), (0.24, 1.6), (0, 1.86), (-0.24, 1.6)], 0.2), "gold", loc=(0, -1.36, 0), rot=(-14, 0, 0), bevel=0.025, pivot=True)
    m.add(lathe([(0, 0.5), (0.18, 0.5), (0.12, 0.7), (0.3, 0.9), (0.34, 0.98), (0, 0.98)], 8, phase=22.5), "gold", loc=(0, -1.02, 0), bevel=0.02)
    m.add(box(0.34, 0.24, 0.05), A, loc=(0, -1.06, 0.98), rot=(18, 0, 0))
    m.add(prism([(-0.2, 0.3), (0.2, 0.3), (0.28, 0.5), (-0.28, 0.5)], 0.3), "gold_dark", loc=(0, -1.2, 0), bevel=0.02)
    for s in (-1, 1):
        x, y = s * 0.92, -0.92
        m.add(box(0.62, 0.46, 0.34, top=(1.08, 1.08)), "tech", loc=(x, y, 0.3), rot=(0, 0, s * 45), bevel=0.02)
        for dx, dy, w, d in ((0, -0.25, 0.72, 0.06), (0, 0.25, 0.72, 0.06), (0.33, 0, 0.06, 0.52), (-0.33, 0, 0.06, 0.52)):
            c, q = math.cos(math.radians(s * 45)), math.sin(math.radians(s * 45))
            m.add(box(w, d, 0.09), "gold", loc=(x + dx * c - dy * q, y + dx * q + dy * c, 0.6), rot=(0, 0, s * 45), bevel=0.012)
        rng = random.Random(4 + s)
        for i in range(6):
            u, w = rng.uniform(-0.2, 0.2), rng.uniform(-0.1, 0.1)
            c, q = math.cos(math.radians(s * 45)), math.sin(math.radians(s * 45))
            m.add(gem(0.09, 0.15, 0.05, 6, waist=rng.uniform(0.12, 0.3)), "energy", "goods", loc=(x + u * c - w * q, y + u * q + w * c, 0.6), rot=(-w * 120, u * 90, 0))

    @m.anim("idle", 6.0)
    def idle(t):
        return {"halo": {"rot": (3 * sin(t), 0, 90 * t), "loc": (0, 0, 0.08 * sin(t))}, "crystal": {"rot": (0, 0, 360 * t), "loc": (0, 0, 0.05 * sin(t, 2))}, "lamps": {"loc": (0, 0, 0.015 * sin(t, 2))}}

    @m.anim("trade", 1.0, loop=False)
    def trade(t):
        k = pulse(0, 0.25, 0.4, 1, t)
        return {"halo": {"rot": (0, 0, 90 * smooth(0, 1, t)), "scale": 1 + 0.2 * k, "loc": (0, 0, -0.25 * k)}, "crystal": {"scale": 1 + 0.5 * k, "rot": (0, 0, 360 * smooth(0, 1, t))}, "goods": {"loc": (0, 0, 0.12 * k)}}
    common_anims(m, 3.1, ("goods", "lamps", "crystal", "halo"))
    return m


def crystal_extractor():
    """The researched, bought-by-tier sister of the Crystal Mine: a slim pump tower on one cell. Its glow is
    `energy_heal`, the one colour the game can change per tier (StructureModel.extractor_color)."""
    m = Model("crystal_extractor")
    foundation(m, 1, 0.24, seed=17, blocks=3)
    G = "energy_heal"
    m.bone("core", (0, 0, 0.95))
    m.bone("pump", (0, 0, 1.5))
    m.bone("halo", (0, 0, 1.75))
    m.add(lathe([(0, 0.18), (0.4, 0.18), (0.42, 0.34), (0.33, 0.5), (0.24, 0.54), (0, 0.54)], 8, phase=22.5), "tech", bevel=0.02)
    m.add(ring(0.36, 0.09, 0.07, 8, z=0.47), "gold", bevel=0.014)
    for i in range(4):
        a = 45 + i * 90
        rib(m, a, [(0.47, 0.2, 1.2), (0.45, 0.62, 1.0), (0.3, 1.2, 0.8), (0.17, 1.5, 0.7)], 0.13, thick=0.06)
        ar = math.radians(i * 90)
        m.add(box(0.16, 0.03, 0.06), G, loc=(math.sin(ar) * 0.405, -math.cos(ar) * 0.405, 0.28), rot=(0, 0, i * 90))
    # the crystal it grows, held between bowl and pump
    m.add(gem(0.15, 0.24, 0.16, 6, waist=0.34), G, "core", loc=(0, 0, 0.72))
    m.add(lathe([(0, 1.42), (0.2, 1.42), (0.26, 1.5), (0.22, 1.62), (0.1, 1.72), (0, 1.72)], 8, phase=22.5), "gold", "pump", bevel=0.018)
    m.add(ring(0.235, 0.05, 0.05, 8, z=1.5), "tech", "pump", bevel=0.01)
    m.add(lathe([(0, 1.7), (0.07, 1.7), (0.05, 1.8), (0, 1.84)], 8), G, "pump")
    # tiers
    for i in range(4):  # 2: small crystals on the corner stones
        ar = math.radians(45 + i * 90)
        m.add(gem(0.055, 0.14, 0.05, 5, waist=0.1), G, loc=(math.sin(ar) * 0.4 + 0.07, -math.cos(ar) * 0.4, 0.26), rot=(8 * math.cos(ar), 8 * math.sin(ar), 0), tier=2)
    m.add(ring(0.27, 0.045, 0.05, 8, z=0.98), "gold", tier=3, bevel=0.01)  # 3: clamp and hoses
    for s in (-1, 1):
        cable(m, [(s * 0.46, 0, 0.26), (s * 0.5, 0, 0.7), (s * 0.36, 0, 1.2), (s * 0.2, 0, 1.5)], 0.035)
    m.add(sweep([(0.18, 0, 1.58, 0.1, 0.12), (0.36, 0, 1.74, 0.09, 0.1), (0.38, 0, 2.06, 0.012, 0.012)], 6), "gold", "pump", mir=True, tier=4)  # 4: horns
    m.add(sweep([(0, 0.18, 1.58, 0.1, 0.12), (0, 0.36, 1.74, 0.09, 0.1), (0, 0.38, 2.0, 0.012, 0.012)], 6, up=(1, 0, 0)), "gold", "pump", tier=4)
    m.add(sweep([(0, -0.18, 1.58, 0.1, 0.12), (0, -0.36, 1.74, 0.09, 0.1), (0, -0.38, 2.0, 0.012, 0.012)], 6, up=(1, 0, 0)), "gold", "pump", tier=4)
    for a in range(0, 360, 90):  # 5: broken halo
        m.add(ring(0.44, 0.045, 0.045, 8, a + 8, a + 82, z=1.28), G, "halo", tier=5)
    m.add(gem(0.12, 0.26, 0.16, 6, waist=0.05), G, "halo", loc=(0, 0, 2.12), tier=6)  # 6: floating crown crystal
    for a in range(0, 360, 60):
        ar = math.radians(a)
        m.add(gem(0.04, 0.12, 0.09, 4), G, "halo", loc=(math.sin(ar) * 0.3, -math.cos(ar) * 0.3, 2.14), tier=6)

    @m.anim("idle", 3.0)
    def idle(t):
        d = 0.5 - 0.5 * math.cos(math.tau * t)
        return {"core": {"rot": (0, 0, 60 * t), "scale": 1 + 0.05 * d}, "pump": {"loc": (0, 0, -0.07 * d)}, "halo": {"rot": (0, 0, -90 * t), "loc": (0, 0, 0.04 * sin(t))}}

    @m.anim("income", 0.7, loop=False)
    def income(t):
        k = pulse(0, 0.25, 0.35, 1, t)
        return {"core": {"scale": 1 + 0.35 * k}, "pump": {"loc": (0, 0, -0.16 * k)}, "halo": {"scale": 1 + 0.2 * k}}
    common_anims(m, 2.3, ("core", "pump", "halo"))
    return m


def collector_hub():
    """Landing pad of a Collector drone with a Mineral silo behind it."""
    m = Model("collector_hub")
    foundation(m, 2, 0.32, seed=41)
    V = "energy_research"
    m.bone("lamps", (0, -0.1, 0.62))
    m.bone("store", (0, 0.62, 0.9))
    m.add(lathe([(0, 0.24), (0.72, 0.24), (0.7, 0.5), (0.6, 0.58), (0, 0.58)], 8, phase=22.5), "tech", loc=(0, -0.12, 0), bevel=0.025)
    m.add(ring(0.62, 0.12, 0.08, 8, 22.5, 382.5, z=0.58), "gold", loc=(0, -0.12, 0), bevel=0.016)
    m.add(lathe([(0, 0.57), (0.5, 0.57), (0.5, 0.6), (0, 0.6)], 8, phase=22.5), "tech_light", loc=(0, -0.12, 0), bevel=0.008)
    for q in (0.2, 0.36):
        m.add(ring(q, 0.035, 0.03, 24, z=0.605), V, "lamps", loc=(0, -0.12, 0))
    for a in (0, 90, 180, 270):
        ar = math.radians(a)
        m.add(box(0.05, 0.16, 0.03), V, "lamps", loc=(math.sin(ar) * 0.28, -0.12 - math.cos(ar) * 0.28, 0.59), rot=(0, 0, a))
    for s in (-1, 1):  # beacon masts
        x = s * 0.74
        m.add(lathe([(0, 0.24), (0.14, 0.24), (0.1, 0.46), (0.05, 0.56), (0.05, 1.02), (0, 1.02)], 8), "tech_light", loc=(x, -0.7, 0), bevel=0.012)
        m.add(lathe([(0, 0.96), (0.08, 0.96), (0.12, 1.04), (0.07, 1.12), (0, 1.12)], 8), "gold", loc=(x, -0.7, 0), bevel=0.012)
        m.add(gem(0.06, 0.16, 0.05, 6), V, loc=(x, -0.7, 1.16))
    # silo: open cage around the Minerals
    for x in (-0.5, 0.5):
        rib(m, 180, [(0.92, 0.26, 1.2), (0.92, 0.9, 1.0), (0.78, 1.42, 0.8)], 0.2)
        m.add(prism([(-0.13, 0.24), (0.13, 0.24), (0.11, 1.0), (0, 1.34), (-0.11, 1.0)], 0.3), "gold", loc=(x, 0.66, 0), bevel=0.028)
        m.add(prism([(-0.05, 0.4), (0.05, 0.4), (0.04, 0.92), (0, 1.06), (-0.04, 0.92)], 0.33), V, loc=(x, 0.66, 0))
    m.add(box(0.9, 0.42, 0.34, top=(0.92, 0.84)), "tech", loc=(0, 0.66, 0.26), bevel=0.025)
    for x, y, r, h, lean in ((0, 0.66, 0.12, 0.44, 0), (-0.22, 0.6, 0.09, 0.26, -12), (0.22, 0.62, 0.09, 0.3, 12), (-0.1, 0.8, 0.08, 0.3, -5), (0.12, 0.52, 0.07, 0.14, 7)):
        m.add(gem(r, r * 1.7, 0.08, 6, waist=h), V, "store", loc=(x, y, 0.6), rot=(0, lean, 15))

    @m.anim("idle", 2.4)
    def idle(t):
        return {"lamps": {"scale": (1 + 0.05 * sin(t), 1 + 0.05 * sin(t), 1)}, "store": {"scale": 1 + 0.02 * sin(t)}}

    @m.anim("income", 0.8, loop=False)
    def income(t):
        k = pulse(0, 0.25, 0.35, 1, t)
        return {"store": {"scale": 1 + 0.25 * k}, "lamps": {"scale": (1 + 0.25 * k, 1 + 0.25 * k, 1)}}
    common_anims(m, 1.7, ("store", "lamps"))
    return m


def collector_drone():
    """Flies between its hub and the deposits; tier 2 adds the Minerals it carries."""
    m = Model("collector_drone")
    V = "energy_research"
    m.bone("body", (0, 0, 0.34))
    m.bone("rotor_l", (0.42, 0, 0.44), "body", mir=True)
    m.bone("claws", (0, 0, 0.24), "body")
    B = "body"
    m.add(lathe([(0, 0.2), (0.16, 0.22), (0.27, 0.34), (0.22, 0.46), (0.1, 0.54), (0, 0.54)], 8, phase=22.5), "gold", B, bevel=0.02)
    m.add(ring(0.265, 0.05, 0.05, 8, 22.5, 382.5, z=0.345), "tech", B, bevel=0.01)
    m.add(prism([(-0.1, 0.32), (0.1, 0.32), (0.07, 0.44), (-0.07, 0.44)], 0.1), "tech", B, loc=(0, -0.22, 0), bevel=0.012)
    m.add(gem(0.055, 0.05, 0.05, 6), V, B, loc=(0, -0.275, 0.38))
    m.add(sweep([(0, 0.2, 0.42, 0.12, 0.08), (0, 0.38, 0.5, 0.1, 0.06), (0, 0.52, 0.66, 0.012, 0.012)], 6, up=(1, 0, 0)), "gold", B)
    m.add(sweep([(0.18, 0, 0.4, 0.09, 0.09), (0.42, 0, 0.42, 0.08, 0.08)], 3), "tech_light", B, mir=True)
    m.add(ring(0.2, 0.05, 0.08, 8, z=0.42), "gold", B, loc=(0.42, 0, 0), mir=True, bevel=0.012)
    m.add(ring(0.2, 0.02, 0.03, 8, z=0.37), V, B, loc=(0.42, 0, 0), mir=True)
    m.add(join(box(0.34, 0.05, 0.02), box(0.05, 0.34, 0.02)), "tech_light", "rotor_l", loc=(0.42, 0, 0.43), mir=True, bevel=0.004, panel=False)
    for a in (45, 135, 225, 315):
        ar = math.radians(a)
        x, y = math.sin(ar), -math.cos(ar)
        m.add(sweep([(x * 0.12, y * 0.12, 0.26, 0.05, 0.05), (x * 0.2, y * 0.2, 0.12, 0.045, 0.045), (x * 0.12, y * 0.12, -0.02, 0.012, 0.012)], 5), "tech_light", "claws", bevel=0)
    for x, y, r, h, lean in ((0, 0, 0.075, 0.12, 4), (-0.07, 0.03, 0.05, 0.06, -22), (0.07, -0.02, 0.05, 0.07, 24)):
        m.add(gem(r, 0.08, 0.1, 6, waist=h), V, "claws", loc=(x, y, 0.0), rot=(0, lean, 0), tier=2)

    def hover(t, spins):
        spin = 360 * spins * t
        return {"root": {"loc": (0, 0, 0.05 * sin(t)), "rot": (3 * sin(t, 1, 0.25), 0, 0)}, "rotor_l": {"rot": (0, 0, spin)}, "rotor_r": {"rot": (0, 0, -spin)}}
    m.anim("idle", 1.6)(lambda t: hover(t, 5))

    @m.anim("working", 0.8)
    def working(t):
        p = hover(t, 3)
        p["claws"] = {"loc": (0, 0, -0.1 * pulse(0, 0.4, 0.5, 1, t)), "rot": (0, 0, 40 * sin(t))}
        return p
    return m


ALL = [wall, tower, crystal_mine, heal_tower, research_center, item_shop, crystal_extractor, collector_hub, collector_drone]
