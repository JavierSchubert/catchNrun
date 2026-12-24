"""Volcano terrain: kit pieces, props and the whole arena built from the game's own map polygons."""
import math
import random
import sys
from pathlib import Path

from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt

from kit import Model, box, gem, hull, lathe, prism, ring, rock, spire, spline, sweep

H = 1.1  # plateau height in cells
CELL = 64.0
ORIGIN = (2304.0, 1536.0)  # map point that is world (0, 0), PlateauMap.MAP_ORIGIN


# --- 2D helpers ---

def smooth_outline(pts, step=0.55):
    """Closed Catmull-Rom outline, resampled to even steps."""
    n = len(pts)
    p = [Vector((x, y)) for x, y in pts]
    dense = []
    for i in range(n):
        a, b, c, d = p[i - 1], p[i], p[(i + 1) % n], p[(i + 2) % n]
        for k in range(8):
            t = k / 8
            dense.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return resample(dense + dense[:1], step)[:-1]


def resample(line, step):
    line = [Vector(p) for p in line]
    seg = [(b - a).length for a, b in zip(line, line[1:])]
    n = max(1, round(sum(seg) / step))
    out, k, acc = [], 0, 0.0
    for i in range(n + 1):
        d = sum(seg) * i / n
        while k < len(seg) - 1 and acc + seg[k] < d:
            acc += seg[k]
            k += 1
        out.append(line[k].lerp(line[k + 1], min(1, (d - acc) / max(seg[k], 1e-9))))
    return out


def inside(p, poly):
    c = False
    for (x1, y1), (x2, y2) in zip(poly, poly[1:] + poly[:1]):
        if (y1 > p[1]) != (y2 > p[1]) and p[0] < (x2 - x1) * (p[1] - y1) / (y2 - y1) + x1:
            c = not c
    return c


def area(poly):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1])) / 2


def distance(p, line):
    best = 1e9
    for a, b in zip(line, line[1:]):
        d = b - a
        t = min(1, max(0, (p - a).dot(d) / max(d.dot(d), 1e-9)))
        best = min(best, (p - a - d * t).length)
    return best


def sheet(outline, holes=(), grid=1.0, z=0.0, relief=0.0):
    """Triangulated floor with inner points, so vertex colours can hold soft shadows."""
    xs, ys = [p[0] for p in outline], [p[1] for p in outline]
    pts, edges = [], []
    for loop in (outline, *holes):
        o = len(pts)
        pts += [Vector(p[:2]) for p in loop]
        edges += [(o + i, o + (i + 1) % len(loop)) for i in range(len(loop))]
    rims = [[Vector(p) for p in loop] + [Vector(loop[0])] for loop in (outline, *holes)]
    x = math.ceil(min(xs) / grid) * grid
    while x < max(xs):
        y = math.ceil(min(ys) / grid) * grid
        while y < max(ys):
            q = Vector((x, y))
            if inside(q, outline) and not any(inside(q, h) for h in holes) and min(distance(q, r) for r in rims) > grid * 0.3:
                pts.append(q)
            y += grid
        x += grid
    v, _, f, *_ = delaunay_2d_cdt(pts, edges, [], 0, 1e-4)
    keep = []
    for tri in f:
        c = sum((v[i] for i in tri), Vector((0, 0))) / 3
        if inside(c, outline) and not any(inside(c, h) for h in holes):
            keep.append(list(tri))
    return [(p.x, p.y, z + relief * math.sin(p.x * 1.7 + p.y) * math.sin(p.y * 1.3)) for p in v], keep


# --- building blocks ---

def cliff(m, line, rng, closed=False, skip=None, height=H, base=0.0):
    """Basalt columns along a line; the plateau lies on the left side of the walking direction."""
    pts = [Vector(p) for p in line]
    n = len(pts)
    for i in range(n if closed else n - 1):
        a, b = pts[i], pts[(i + 1) % n]
        mid = (a + b) / 2
        if skip and skip(mid):
            continue
        d = b - a
        w = d.length
        yaw = math.degrees(math.atan2(d.y, d.x))
        out = Vector((d.y, -d.x)).normalized()
        c = mid + out * 0.02
        h = height * rng.uniform(0.9, 0.97)
        dep = rng.uniform(0.42, 0.56)
        outline = [(-w * 0.5, 0.26), (-w * 0.5, -dep * 0.55), (-w * 0.26, -dep), (w * 0.24, -dep * 1.05), (w * 0.5, -dep * 0.5), (w * 0.5, 0.26)]
        m.add(prism(outline, h, axis="z", top=0.9), "basalt" if rng.random() < 0.65 else "basalt_dark", loc=(c.x, c.y, base + h / 2), rot=(0, 0, yaw), bevel=0.03)
        # rim stone with warm edges
        cap = box(w * rng.uniform(0.9, 1.02), rng.uniform(0.5, 0.62), 0.2, top=(0.82, 0.74))
        m.add(cap, "rim", loc=(c.x + out.x * 0.12, c.y + out.y * 0.12, base + height - 0.1), rot=(rng.uniform(-3, 3), 0, yaw + rng.uniform(-3, 3)), bevel=0.035)
        if rng.random() < 0.55 and base == 0.0:
            k, q = rng.uniform(0.14, 0.34), a + out * rng.uniform(0.5, 0.72)
            m.add(rock(rng, k, k, k * 0.8, 9), "basalt", loc=(q.x, q.y, -0.03), rot=(0, 0, rng.uniform(0, 360)), bevel=0.012)
        if rng.random() < 0.38:
            q = a + out * 0.38
            m.add(box(0.05, 0.06, height * rng.uniform(0.35, 0.7), top=(0.3, 1)), "lava", loc=(q.x, q.y, base + 0.02), rot=(0, 0, yaw))


def cracks(m, c, z, rng, size=1.0, arms=4):
    """Glowing fissures on the floor."""
    a0 = rng.uniform(0, 1.5)
    for i in range(arms):
        a = a0 + math.tau * i / arms + rng.uniform(-0.2, 0.2)
        p = Vector(c)
        pts = [p.copy()]
        for _ in range(4):
            a += rng.uniform(-0.5, 0.5)
            p = p + Vector((math.cos(a), math.sin(a))) * size * rng.uniform(0.2, 0.36)
            pts.append(p.copy())
        for k, (u, v) in enumerate(zip(pts, pts[1:])):
            d = v - u
            side = Vector((-d.y, d.x)).normalized()
            w0, w1 = 0.05 * size * (1 - k / 4) + 0.006, 0.05 * size * (1 - (k + 1) / 4) + 0.004
            m.add(([(*(u + side * w0), z), (*(u - side * w0), z), (*(v - side * w1), z), (*(v + side * w1), z)], [[0, 1, 2, 3]]), "lava", bevel=0)


def ramp(m, top_a, top_b, low_a, low_b, rng, height=H):
    """Treads from the plateau edge (top_a - top_b) down to the ground (low_a - low_b), stone rails."""
    ta, tb, la, lb = (Vector(p) for p in (top_a, top_b, low_a, low_b))
    n = max(5, round(((la + lb) / 2 - (ta + tb) / 2).length / 0.5))
    v = [(*ta, height - 0.03), (*tb, height - 0.03), (*lb, 0.0), (*la, 0.0), (*ta, 0), (*tb, 0)]
    m.add((v, [[0, 1, 2, 3], [0, 3, 4], [1, 5, 2], [0, 4, 5, 1], [2, 5, 4, 3]]), "basalt_dark", bevel=0)
    for i in range(n):
        q = []
        for k in (i + 0.04, i + 0.96):
            t = k / n
            q += [(*ta.lerp(la, t), height * (1 - t)), (*tb.lerp(lb, t), height * (1 - t))]
        c = [q[0], q[1], q[3], q[2]]
        up = [(x, y, z + 0.035) for x, y, z in c]
        m.add(([(x, y, z - 0.05) for x, y, z in c] + up, [[3, 2, 1, 0], [4, 5, 6, 7]] + [[j, (j + 1) % 4, 4 + (j + 1) % 4, 4 + j] for j in range(4)]), "tread", bevel=0.018)
    for a, b in ((ta, la), (tb, lb)):
        k = max(5, round((b - a).length / 0.52))
        d = (b - a).normalized()
        pitch = math.degrees(math.atan2(height, (b - a).length))
        for i in range(k):
            t = (i + 0.5) / k
            p = a.lerp(b, t)
            w = (b - a).length / k
            m.add(box(w * 0.94, 0.24, 0.24, top=(0.86, 0.72)), "rail", loc=(p.x, p.y, height * (1 - t) - 0.02), rot=(0, pitch, math.degrees(math.atan2(d.y, d.x))), bevel=0.03)
            if height * (1 - t) > 0.2:
                m.add(box(w * 0.98, 0.2, height * (1 - t)), "basalt", loc=(p.x, p.y, -0.02), rot=(0, 0, math.degrees(math.atan2(d.y, d.x))), bevel=0)


def shore(m, line, rng, closed=True):
    """Broken basalt edge around lava."""
    pts = [Vector(p) for p in line]
    n = len(pts)
    for i in range(n if closed else n - 1):
        a, b = pts[i], pts[(i + 1) % n]
        d, c = b - a, (a + b) / 2
        s = d.length
        m.add(rock(rng, s * rng.uniform(1.05, 1.3), rng.uniform(0.4, 0.62), rng.uniform(0.4, 0.62), 12), "basalt_dark" if rng.random() < 0.6 else "basalt",
              loc=(c.x, c.y, -0.32), rot=(0, 0, math.degrees(math.atan2(d.y, d.x))), bevel=0.025)


def rocks(m, c, rng, size=1.0, count=4, tall=0.5, mat=None):
    for i in range(count):
        a, r = rng.uniform(0, math.tau), (0 if i == 0 else rng.uniform(0.35, 0.75) * size)
        k = size * (1 if i == 0 else rng.uniform(0.3, 0.6))
        x, y = c[0] + math.cos(a) * r, c[1] + math.sin(a) * r
        col = mat or ("basalt" if rng.random() < 0.6 else "basalt_dark")
        if rng.random() < tall:
            m.add(spire(rng, k * 0.42, k * rng.uniform(1.2, 1.9), lean=(rng.uniform(-0.12, 0.12) * k, rng.uniform(-0.12, 0.12) * k)), col, loc=(x, y, -0.04), bevel=0.03 * size)
        else:
            m.add(rock(rng, k * 1.1, k * 0.95, k * rng.uniform(0.6, 0.9)), col, loc=(x, y, -0.04), rot=(0, 0, rng.uniform(0, 360)), bevel=0.03 * size)


def crystals(m, c, rng, size=1.0, mat="crystal", count=5):
    for i in range(count):
        a = math.tau * i / max(1, count - 1) + rng.uniform(-0.3, 0.3)
        r = 0 if i == 0 else 0.26 * size
        k = size * (1 if i == 0 else rng.uniform(0.45, 0.7))
        tilt = 0 if i == 0 else rng.uniform(16, 30)
        m.add(gem(0.15 * k, 0.24 * k, 0.1 * k, 6, waist=0.55 * k), mat, loc=(c[0] + math.cos(a) * r, c[1] + math.sin(a) * r, 0.04 * size),
              rot=(-math.sin(a) * tilt, math.cos(a) * tilt, rng.uniform(0, 60)), bevel=0.012 * size)
    for i in range(5):
        a = rng.uniform(0, math.tau)
        k = size * rng.uniform(0.22, 0.36)
        m.add(rock(rng, k, k, k * 0.7, 10), "basalt", loc=(c[0] + math.cos(a) * 0.42 * size, c[1] + math.sin(a) * 0.42 * size, -0.03), bevel=0.015 * size)


def vent(m, c, rng, size=1.0):
    m.add(lathe([(0, 0.02), (0.36, 0.02), (0.2, 0.42), (0, 0.42)], 10), "lava", loc=(*c, 0), scale=size)
    for ring_r, z, k, n in ((0.52, 0, 0.42, 9), (0.32, 0.2, 0.34, 7)):
        for i in range(n):
            a = math.tau * (i + rng.random() * 0.4) / n
            s = k * size * rng.uniform(0.85, 1.1)
            m.add(rock(rng, s, s, s * 0.85, 12), "basalt_dark" if i % 3 else "basalt", loc=(c[0] + math.cos(a) * ring_r * size, c[1] + math.sin(a) * ring_r * size, z * size - 0.03), bevel=0.02 * size)


def volcano(m, c, rng, size=1.0):
    """The glowing rock spire next to the shop."""
    m.add(lathe([(0, 0), (1.75, 0), (1.3, 0.55), (0.62, 1.5), (0, 2.2)], 12), "lava", loc=(*c, 0), scale=size)
    m.add(spire(rng, 0.62, 4.0), "heat", loc=(*c, 0), scale=size, bevel=0.05)
    for r, h, n in ((0.62, 2.7, 7), (1.12, 1.75, 10), (1.6, 0.95, 14)):
        for i in range(n):
            a = math.tau * (i + rng.uniform(-0.18, 0.18)) / n
            q = r * rng.uniform(0.92, 1.06)
            m.add(spire(rng, 0.36 * rng.uniform(0.85, 1.1), h * rng.uniform(0.8, 1.15), lean=(-math.cos(a) * 0.1, -math.sin(a) * 0.1)),
                  rng.choice(["basalt", "basalt_dark", "basalt_dark", "heat"]), loc=(c[0] + math.cos(a) * q * size, c[1] + math.sin(a) * q * size, 0), scale=size, bevel=0.035)


def plateau(m, outline, rng, ramp_quad=None, crack_at=()):
    """outline: counter-clockwise points in cells; ramp_quad: (top_a, top_b, low_a, low_b)."""
    line = smooth_outline(outline)
    if area(line) < 0:
        line.reverse()
    skip = None
    if ramp_quad:
        a, b = Vector(ramp_quad[0]), Vector(ramp_quad[1])
        half, c = (b - a).length / 2, (a + b) / 2
        axis = (b - a).normalized()
        skip = lambda p: abs((p - c).dot(axis)) < half - 0.1 and (p - c).length < half + 0.9
    m.add(sheet([tuple(p) for p in line], z=H), "slate", bevel=0, shade=1.0)
    cliff(m, line, rng, closed=True, skip=skip)
    for p in crack_at:
        cracks(m, p, H + 0.012, rng, 1.5, 5)
    if ramp_quad:
        ramp(m, *ramp_quad, rng)


# --- kit pieces ---

def piece(name, fn, ground=False):
    def make():
        m = Model(name, ground=ground, texture=0)
        fn(m, random.Random(sum(map(ord, name))))
        return m
    make.__name__ = name
    return make


def slab(m, size=4, mat="ground"):
    s = size / 2
    m.add(sheet([(-s, -s), (s, -s), (s, s), (-s, s)], grid=0.5), mat, bevel=0, shade=1.0)
    m.add(([(-s, -s, -0.3), (s, -s, -0.3), (s, s, -0.3), (-s, s, -0.3), (-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)],
           [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [3, 2, 1, 0]]), "basalt_dark", bevel=0)


def _cracked(m, rng):
    slab(m)
    cracks(m, (0.2, -0.1), 0.012, rng, 2.2, 4)


def _cliff_piece(line, top):
    def fn(m, rng):
        cliff(m, resample(line, 0.5), rng)
        m.add(sheet(top, grid=0.5, z=H), "slate", bevel=0, shade=1.0)
    return fn


def _shore_piece(line, land, pool):
    def fn(m, rng):
        m.add(sheet(land, grid=0.5), "ground", bevel=0, shade=1.0)
        m.add(sheet(pool, grid=0.5, z=-0.14), "magma", bevel=0)
        shore(m, resample(line, 0.42), rng, closed=False)
    return fn


KIT = [
    piece("ground_center", lambda m, r: slab(m)),
    piece("ground_crack", _cracked),
    piece("plateau_fill", lambda m, r: slab(m, 4, "slate")),
    piece("cliff_straight", _cliff_piece([(-2, 0), (2, 0)], [(-2, 0), (2, 0), (2, 2), (-2, 2)]), True),
    piece("cliff_outer_corner", _cliff_piece([(-2, 0), (-0.6, 0), (-0.17, 0.17), (0, 0.6), (0, 2)], [(-2, 0), (-0.6, 0), (-0.17, 0.17), (0, 0.6), (0, 2), (-2, 2)]), True),
    piece("cliff_inner_corner", _cliff_piece([(0, -2), (0, -0.6), (0.17, -0.17), (0.6, 0), (2, 0)], [(0, -2), (0, -0.6), (0.17, -0.17), (0.6, 0), (2, 0), (2, 2), (-2, 2), (-2, -2)]), True),
    piece("ramp_straight", lambda m, r: ramp(m, (1.1, 1.6), (-1.1, 1.6), (1.1, -2), (-1.1, -2), r), True),
    piece("lava_fill", lambda m, r: slab(m, 4, "magma")),
    piece("lava_shore_straight", _shore_piece([(-2, 0), (-0.7, 0.2), (0.6, -0.15), (2, 0)], [(-2, 0), (-0.7, 0.2), (0.6, -0.15), (2, 0), (2, 2), (-2, 2)], [(-2, -2), (2, -2), (2, 0.2), (-2, 0.2)])),
    piece("lava_shore_corner", _shore_piece([(0, -2), (0.1, -0.7), (0.7, -0.1), (2, 0)], [(0, -2), (0.1, -0.7), (0.7, -0.1), (2, 0), (2, 2), (-2, 2), (-2, -2)], [(-0.1, -2), (2, -2), (2, 0.1), (-0.1, 0.1)])),
]
PROPS = [
    piece("rock_cluster", lambda m, r: rocks(m, (0, 0), r, 1.0, 6, 0.7), True),
    piece("rock_boulder", lambda m, r: rocks(m, (0, 0), r, 0.9, 4, 0.0), True),
    piece("basalt_spire", lambda m, r: [m.add(spire(r, 0.3 * k, 2.0 * k, lean=(dx * 0.1, 0)), "basalt", loc=(dx, dy, -0.04), bevel=0.03) for dx, dy, k in ((0, 0, 1), (0.36, -0.1, 0.62), (-0.34, 0.1, 0.55), (0.1, -0.38, 0.4), (-0.24, -0.3, 0.34))] and None, True),
    piece("obsidian_shards", lambda m, r: crystals(m, (0, 0), r, 1.5, "obsidian", 6), True),
    piece("crystal_cluster", lambda m, r: crystals(m, (0, 0), r, 1.2), True),
    piece("ember_vent", lambda m, r: vent(m, (0, 0), r), True),
    piece("lava_spire", lambda m, r: volcano(m, (0, 0), r), True),
]


# --- the arena ---

def world(p):
    return ((p[0] - ORIGIN[0]) / CELL, -(p[1] - ORIGIN[1]) / CELL)


def caldera_map():
    """The match map: same plateaus, ramps, lava and spire positions as volcano_map.tscn."""
    sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
    import volcano_map_scene
    data = volcano_map_scene.load_map()
    rng = random.Random(24)
    m = Model("caldera_map", ground=False, rays=9, texture=0)
    polys = {}
    for part in data.parts:
        polys[part.name] = {k: [world(p) for p in part.to_map(v)] for k, v in part.polygons.items()}
    pools = []
    for name, p in polys.items():
        if name.startswith("LavaPool"):
            line = smooth_outline(next(iter(p.values())), 0.5)
            if area(line) < 0:
                line.reverse()
            pools.append(line)
    holes = [[tuple(q) for q in line] for line in pools]
    # the floor reaches past the map edge, under the border rocks
    x, y = 40, 28
    m.add(sheet([(-x, -y), (x, -y), (x, y), (-x, y)], holes, grid=1.0, relief=0.015), "ground", bevel=0, shade=1.0)
    for line in pools:
        c = sum(line, Vector((0, 0))) / len(line)
        m.add(sheet([tuple(c + (q - c) * 1.12) for q in line], grid=1.0, z=-0.2), "magma", bevel=0)
        shore(m, line, rng)
    for name, p in polys.items():
        if not name.startswith("Plateau"):
            continue
        top, quad = p["Top"], [Vector(q) for q in p["Ramp"]]
        rim = [Vector(q) for q in top] + [Vector(top[0])]
        i = min(range(4), key=lambda i: distance(quad[i], rim) + distance(quad[(i + 1) % 4], rim))
        a, b, c, d = (quad[(i + k) % 4] for k in range(4))
        centre = sum((Vector(q) for q in top), Vector((0, 0))) / len(top)
        spots = [centre + Vector((-1.2, 0.8))]
        if name in ("Plateau3", "Plateau4"):
            spots = [centre + Vector((-4, -0.6 if name == "Plateau4" else 0.4)), centre + Vector((4, 1.4 if name == "Plateau4" else -1.6))]
        plateau(m, top, rng, (a, b, d, c), spots)
    spire_poly = polys["LavaSpire"].popitem()[1]
    c = sum((Vector(q) for q in spire_poly), Vector((0, 0))) / len(spire_poly)
    volcano(m, c, rng, 1.25)
    solid = [[Vector(q) for q in p.get("Top", [])] + [Vector(q) for q in p.get("Ramp", [])] for p in polys.values()]

    def is_free(q, gap):
        q = Vector(q)
        if any(distance(q, line + line[:1]) < gap or inside(q, [tuple(v) for v in line]) for line in pools):
            return False
        return q.length > 7 and all(not s or min((q - v).length for v in s) > gap + 1.6 for s in solid)
    # fissures and ash in the lowland
    k = 0
    while k < 26:
        q = (rng.uniform(-34, 34), rng.uniform(-22, 22))
        if is_free(q, 1.5) and not any(p.get("Top") and inside(q, p["Top"]) for p in polys.values()):
            cracks(m, q, 0.03, rng, rng.uniform(1.0, 2.4), rng.choice([2, 3, 4]))
            k += 1
    # border: rocks just outside the playable rectangle (72 x 48 cells)
    for ax, length, off in (("x", 74, 24), ("x", 74, -24), ("y", 50, 36), ("y", 50, -36)):
        t = -length / 2
        while t < length / 2:
            s = rng.uniform(1.1, 2.2)
            o = off + math.copysign(0.75 * s, off)
            q = (t + s / 2, o) if ax == "x" else (o, t + s / 2)
            if not any(inside(q, [tuple(v) for v in line]) for line in pools):
                rocks(m, q, rng, s, 3, 0.55)
            t += s * 0.95
    for sx, sy in ((-1, 1), (1, 1), (-1, -1), (1, -1)):
        crystals(m, (sx * 34.2, sy * 22.2), rng, 2.3)
        crystals(m, (sx * 35.0, sy * 14), rng, 1.3)
    return m


ALL = [*KIT, *PROPS, caldera_map]
for _f in ALL:
    globals()[_f.__name__] = _f
