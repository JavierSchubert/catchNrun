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
        outline = [(-w * 0.52, 0.26), (-w * 0.52, -dep * 0.62), (-w * 0.3, -dep), (w * 0.28, -dep * 1.04), (w * 0.52, -dep * 0.58), (w * 0.52, 0.26)]
        m.add(prism(outline, h, axis="z", top=0.95), "basalt" if rng.random() < 0.6 else "basalt_dark", loc=(c.x, c.y, base + h / 2), rot=(0, 0, yaw), bevel=0.045)
        if rng.random() < 0.5:  # broken step in front of the column
            k = rng.uniform(0.3, 0.62)
            m.add(prism([(x * 0.8, y * 1.0 - 0.09) for x, y in outline], h * k, axis="z", top=0.9), "basalt", loc=(c.x, c.y, base + h * k / 2), rot=(0, 0, yaw), bevel=0.04)
        # rim stone with warm edges
        cap = prism([(-w * 0.49, 0.24), (-w * 0.49, -0.3), (-w * 0.3, -0.5), (w * 0.28, -0.52), (w * 0.49, -0.3), (w * 0.49, 0.24)], 0.2, axis="z", top=0.92)
        m.add(cap, "rim", loc=(c.x, c.y, base + height), rot=(rng.uniform(-2, 2), 0, yaw), bevel=0.02, edge_mat="ember")
        if rng.random() < 0.55 and base == 0.0:
            k, q = rng.uniform(0.14, 0.34), a + out * rng.uniform(0.5, 0.72)
            m.add(rock(rng, k, k, k * 0.8, 9), "basalt", loc=(q.x, q.y, -0.03), rot=(0, 0, rng.uniform(0, 360)), bevel=0.012)
        if rng.random() < 0.6:  # heat in the joint between two columns
            q, z0, z1 = a + out * 0.36, height * rng.uniform(0.1, 0.45), height * rng.uniform(0.6, 0.92)
            t = d.normalized()
            zig = [(z0, 0.004), (z0 + (z1 - z0) * 0.35, 0.03), (z0 + (z1 - z0) * 0.7, 0.022), (z1, 0.004)]
            m.add(sweep([(q.x + t.x * o, q.y + t.y * o, base + z, wd, 0.1) for (z, wd), o in zip(zig, (0.02, -0.025, 0.02, -0.01))], 4, up=(out.x, out.y, 0)), "lava", bevel=0)


def cracks(m, c, z, rng, size=1.0, arms=4):
    """Glowing fissures on the floor: thin, jagged, branching; they run out in a point."""
    def arm(p, a, long, wide, twigs):
        n = max(4, round(long / 0.16))
        pts, way = [p.copy()], [a]
        for i in range(n):
            a = way[0] + rng.uniform(-0.75, 0.75)
            p = p + Vector((math.cos(a), math.sin(a))) * long / n
            pts.append(p.copy())
            if twigs and i in (n // 3, 2 * n // 3) and rng.random() < 0.75:
                arm(p, way[0] + rng.choice((-1, 1)) * rng.uniform(0.7, 1.2), long * rng.uniform(0.25, 0.45), wide * 0.6, 0)
        v, f = [], []
        for i, q in enumerate(pts):
            d = pts[min(i + 1, n)] - pts[max(i - 1, 0)]
            side = Vector((-d.y, d.x)).normalized() * (wide * (1 - i / n) * rng.uniform(0.75, 1.25) + 0.003)
            v += [(*(q + side), z), (*(q - side), z)]
            if i:
                f.append([2 * i - 2, 2 * i - 1, 2 * i + 1, 2 * i])
        m.add((v, f), "lava", bevel=0)
    a0 = rng.uniform(0, math.tau)
    for i in range(arms):
        arm(Vector(c), a0 + math.tau * i / arms + rng.uniform(-0.35, 0.35), size * rng.uniform(0.6, 1.15), 0.02 + 0.012 * size, 2)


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
            m.add(box(w * 0.94, 0.27, 0.25, top=(0.88, 0.76)), "rail", loc=(p.x, p.y, height * (1 - t) - 0.02), rot=(0, pitch, math.degrees(math.atan2(d.y, d.x))), bevel=0.02, edge_mat="ember")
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


def slab_rock(rng, r, h, lean=(0, 0), sides=6, tip=0.45):
    """Standing block of basalt with a slanted, broken top."""
    a0, slope = rng.uniform(0, math.tau), rng.uniform(0, math.tau)
    v = []
    for z, k in ((0, 1.0), (h * 0.55, rng.uniform(0.84, 0.95)), (h, tip)):
        for i in range(sides):
            a = a0 + math.tau * (i + rng.uniform(-0.16, 0.16)) / sides
            q = r * k * rng.uniform(0.9, 1.1)
            x, y = q * math.cos(a), q * math.sin(a)
            drop = 0 if z < h else (0.5 - 0.5 * math.cos(a - slope)) * h * 0.24
            v.append((x + lean[0] * z / h, y + lean[1] * z / h, z - drop))
    return hull(v)


def rocks(m, c, rng, size=1.0, count=4, tall=0.5, mat=None):
    """A main rock that leans, smaller ones pressed against it, rubble around them."""
    for i in range(count):
        a, r = rng.uniform(0, math.tau) if i == 0 else math.tau * i / (count - 1) + rng.uniform(-0.4, 0.4), (0 if i == 0 else rng.uniform(0.36, 0.52) * size)
        k = size * (1 if i == 0 else rng.uniform(0.45, 0.75))
        x, y = c[0] + math.cos(a) * r, c[1] + math.sin(a) * r
        col = mat or rng.choice(["basalt", "basalt", "basalt_dark"])
        lean = (math.cos(a) * 0.12 * k, math.sin(a) * 0.12 * k)
        if rng.random() < tall or (i == 0 and tall >= 0.5):
            m.add(slab_rock(rng, k * 0.4, k * rng.uniform(1.15, 1.7), lean, rng.choice((5, 6))), col, loc=(x, y, -0.04), bevel=0.035 * size)
        else:
            m.add(slab_rock(rng, k * 0.62, k * rng.uniform(0.55, 0.75), lean, rng.choice((6, 7)), 0.66), col, loc=(x, y, -0.04), scale=(1.15, 0.85, 1), rot=(0, 0, rng.uniform(0, 360)), bevel=0.04 * size)
    for i in range(count):
        a, k = rng.uniform(0, math.tau), size * rng.uniform(0.12, 0.26)
        m.add(rock(rng, k, k, k * 0.75, 8), "basalt", loc=(c[0] + math.cos(a) * size * rng.uniform(0.7, 0.95), c[1] + math.sin(a) * size * rng.uniform(0.7, 0.95), -0.02), bevel=0.02 * size)


def crystals(m, c, rng, size=1.0, mat="crystal", count=6):
    """Cut crystals that fan out of a nest of stones."""
    for i in range(count):
        a = math.tau * i / max(1, count - 1) + rng.uniform(-0.3, 0.3)
        r = 0 if i == 0 else 0.17 * size
        k = size * (1.1 if i == 0 else rng.uniform(0.5, 0.85))
        tilt = 4 if i == 0 else rng.uniform(16, 32)
        m.add(gem(0.13 * k, 0.24 * k, 0.05 * k, 6, waist=0.55 * k), mat, loc=(c[0] + math.cos(a) * r, c[1] + math.sin(a) * r, 0.03 * size),
              rot=(-math.sin(a) * tilt, math.cos(a) * tilt, rng.uniform(0, 60)), bevel=0.01 * size)
        if mat == "obsidian" and i % 2 == 0:  # embers between the shards
            m.add(gem(0.05 * k, 0.2 * k, 0.05 * k, 4), "lava", loc=(c[0] + math.cos(a + 0.5) * 0.2 * size, c[1] + math.sin(a + 0.5) * 0.2 * size, 0.06 * size), rot=(-math.sin(a) * tilt, math.cos(a) * tilt, 0))
    for i in range(10):
        a = math.tau * (i + rng.uniform(-0.3, 0.3)) / 10
        k = size * rng.uniform(0.16, 0.32)
        q = rng.uniform(0.3, 0.46) * size
        m.add(rock(rng, k, k, k * 0.75, 9), "basalt" if i % 3 else "basalt_dark", loc=(c[0] + math.cos(a) * q, c[1] + math.sin(a) * q, -0.03), bevel=0.018 * size)


def vent(m, c, rng, size=1.0):
    """Ring of piled stones around a glowing throat."""
    m.add(lathe([(0, 0.02), (0.44, 0.02), (0.27, 0.46), (0, 0.5)], 10), "lava", loc=(*c, 0), scale=size)
    for ring_r, z, k, n in ((0.62, 0, 0.42, 10), (0.46, 0.17, 0.36, 9), (0.33, 0.34, 0.27, 7)):
        for i in range(n):
            a = math.tau * (i + z * 1.7 + rng.uniform(-0.1, 0.1)) / n
            s = k * size * rng.uniform(0.85, 1.12)
            m.add(rock(rng, s, s, s * 0.85, 11), "basalt_dark" if i % 3 == 0 else "basalt", loc=(c[0] + math.cos(a) * ring_r * size, c[1] + math.sin(a) * ring_r * size, z * size - 0.03), rot=(0, 0, rng.uniform(0, 360)), bevel=0.028 * size)


def volcano(m, c, rng, size=1.0):
    """The glowing rock spire next to the shop: shards that rise around a burning core."""
    m.add(lathe([(0, 0), (1.7, 0), (1.15, 0.6), (0.6, 1.6), (0.22, 2.7), (0, 3.0)], 12), "lava", loc=(*c, 0), scale=size)
    m.add(slab_rock(rng, 0.46, 4.1, (0.1, 0), 6, 0.2), "basalt", loc=(c[0], c[1], 0), scale=size, bevel=0.06)
    for r, h, n, w in ((0.6, 2.7, 6, 0.4), (1.08, 1.75, 9, 0.4), (1.58, 0.95, 12, 0.42)):
        for i in range(n):
            a = math.tau * (i + rng.uniform(-0.14, 0.14)) / n
            q = r * rng.uniform(0.94, 1.06)
            m.add(slab_rock(rng, w * rng.uniform(0.8, 1.08), h * rng.uniform(0.78, 1.18), (-math.cos(a) * 0.16, -math.sin(a) * 0.16), rng.choice((5, 6)), 0.32),
                  rng.choice(["basalt", "basalt_dark", "basalt"]), loc=(c[0] + math.cos(a) * q * size, c[1] + math.sin(a) * q * size, -0.03), scale=size, bevel=0.045)
    for i in range(12):
        a, k = rng.uniform(0, math.tau), rng.uniform(0.2, 0.4)
        m.add(rock(rng, k, k, k * 0.7, 9), "basalt", loc=(c[0] + math.cos(a) * 1.95 * size, c[1] + math.sin(a) * 1.95 * size, -0.02), scale=size, bevel=0.025)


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

def piece(name, fn, ground=False, texture=0):
    def make():
        m = Model(name, ground=ground, texture=texture)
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
    piece("rock_cluster", lambda m, r: rocks(m, (0, 0), r, 1.0, 6, 0.7), True, 1024),
    piece("rock_boulder", lambda m, r: rocks(m, (0, 0), r, 0.9, 4, 0.0), True, 1024),
    piece("basalt_spire", lambda m, r: [m.add(slab_rock(r, 0.3 * k, 2.1 * k, (-dx * 0.25, -dy * 0.25), 6, 0.24), "basalt" if k > 0.5 else "basalt_dark", loc=(dx, dy, -0.04), bevel=0.04)
                                        for dx, dy, k in ((0, 0, 1), (0.34, -0.08, 0.66), (-0.32, 0.08, 0.56), (0.08, -0.36, 0.42), (-0.26, -0.28, 0.36), (0.3, 0.3, 0.4), (0.5, -0.36, 0.2), (-0.52, -0.1, 0.18))] and None, True, 1024),
    piece("obsidian_shards", lambda m, r: crystals(m, (0, 0), r, 1.5, "obsidian", 6), True, 1024),
    piece("crystal_cluster", lambda m, r: crystals(m, (0, 0), r, 1.2), True, 1024),
    piece("ember_vent", lambda m, r: vent(m, (0, 0), r), True, 1024),
    piece("lava_spire", lambda m, r: volcano(m, (0, 0), r), True, 1024),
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
