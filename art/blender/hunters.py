"""The five Hunters (Guardian, Specter, Archon, Phaseblade, Conduit) on one humanoid skeleton."""
import math

import bpy  # first: it provides mathutils
from mathutils import Vector

from kit import Model, gem, lathe, leaf, prism, pulse, ring, sin, smooth, sweep

E = "energy"


def body(name, slim=False, ribs=3):
    """Skeleton, dark undersuit and base armour. slim: the light, floating build with pointed feet."""
    m = Model(name, ground=True)
    k = 0.8 if slim else 1.0  # width of body and limbs
    hx, kx, fx = (0.14, 0.14, 0.12) if slim else (0.19, 0.27, 0.31)  # hip, knee, ankle
    m.bone("hips", (0, 0, 1.3))
    m.bone("spine", (0, 0.02, 1.44), "hips")
    m.bone("chest", (0, 0.02, 1.68), "spine")
    m.bone("head", (0, 0, 2.08), "chest")
    m.bone("arm_l", (0.4 * k + 0.02, 0.02, 1.98), "chest", mir=True)
    m.bone("fore_l", (0.54 * k + 0.04, 0.04, 1.6), "arm_l", mir=True)
    m.bone("blade_l", (0.7 * k + 0.08, -0.08, 1.28), "fore_l", mir=True)
    m.bone("leg_l", (hx, 0, 1.24), "hips", mir=True)
    m.bone("shin_l", (kx, -0.03, 0.8), "leg_l", mir=True)
    m.bone("foot_l", (fx, 0.03, 0.2), "shin_l", mir=True)
    m.bone("extra", (0, 0.05, 2.3), "chest")
    torso(m, k, ribs)
    legs(m, k, slim, hx, kx, fx)
    arms(m, k)
    return m


def muscle(m, bone, *pts, mat="tech_light", **kw):
    """Long tapered strand of the undersuit."""
    m.add(sweep(pts, 9, sides=6, **kw), mat, bone, mir=True, bevel=0, panel=False)


def torso(m, k, ribs):
    m.add(sweep([(0, 0.03, 1.2, 0.3 * k, 0.24), (0, 0.03, 1.34, 0.27 * k, 0.22), (0, 0.03, 1.5, 0.23 * k, 0.19), (0, 0.03, 1.7, 0.38 * k, 0.29), (0, 0.03, 1.94, 0.52 * k, 0.32), (0, 0.03, 2.08, 0.18, 0.2)], 12, sides=8, phase=0.5), "tech", "spine", bevel=0)
    # belly: segmented muscle pairs; flanks: strands
    for i in range(4):
        z, w = 1.36 + 0.072 * i, (0.07 + 0.004 * i) * k
        m.plate([(0.006, -0.085, z), (0.006, -0.1, z + 0.035), (0.006, -0.095, z + 0.066)], [(w * 0.5, -0.1, z - 0.004), (w * 0.6, -0.125, z + 0.034), (w * 0.5, -0.108, z + 0.07)],
                [(w, -0.075, z), (w * 1.25, -0.085, z + 0.035), (w, -0.08, z + 0.066)], "tech_light", "spine", mir=True, n=7, thick=0.03, rim=0.1)
    for a, b in ((0.0, 0.0), (0.045, 0.012)):
        muscle(m, "spine", (0.12 * k + b, -0.05 + a, 1.32, 0.03, 0.05), (0.115 * k + b, -0.04 + a, 1.5, 0.04, 0.06), (0.17 * k + b, -0.04 + a, 1.66, 0.02, 0.03))
    # rib plates: open cage around the dark core
    for i, (z, w) in enumerate(((1.57, 0.165), (1.65, 0.215), (1.735, 0.26))[3 - ribs:]):
        w *= 0.6 + 0.4 * k
        y = -0.155 - 0.014 * i
        m.plate([(0.012, y - 0.012, z - 0.012), (w * 0.62, y + 0.005, z + 0.008), (w, y + 0.12, z + 0.062), (w * 0.9, 0.12, z + 0.12)],
                [(0.012, y - 0.03, z + 0.008), (w * 0.66, y - 0.018, z + 0.034), (w + 0.025, y + 0.11, z + 0.088), (w * 0.9, 0.12, z + 0.12)],
                [(0.012, y - 0.014, z + 0.034), (w * 0.62, y + 0.002, z + 0.066), (w, y + 0.12, z + 0.112), (w * 0.9, 0.12, z + 0.12)], "gold", "chest", mir=True, n=15, thick=0.03, rim=0.1)
    # breast plates: from the breastbone up to the shoulder
    for q, mat, lift in ((1.0, "gold_dark", 0.0), (0.78, "gold", -0.03)):
        c = (0.17 * k, -0.17, 1.88)
        pts = [[(0.015, -0.2, 1.79), (0.14 * k, -0.17, 1.775), (0.31 * k, -0.09, 1.85), (0.41 * k, -0.02, 1.97)],
               [(0.015, -0.225, 1.83), (0.15 * k, -0.225, 1.86), (0.3 * k, -0.15, 1.92), (0.41 * k, -0.02, 1.97)],
               [(0.03, -0.185, 1.95), (0.14 * k, -0.17, 1.98), (0.27 * k, -0.11, 2.0), (0.41 * k, -0.02, 1.97)]]
        m.plate(*[[tuple(c[i] + (p[i] - c[i]) * q + (lift if i == 1 else 0) for i in range(3)) for p in line] for line in pts], mat, "chest", mir=True, n=15, thick=0.05, puff=0.12)
    # back: two shoulder blades and a spine of vertebrae with crystals
    m.plate([(0.02, 0.2, 1.98), (0.04, 0.24, 1.8), (0.03, 0.2, 1.6)], [(0.2 * k, 0.2, 2.02), (0.17 * k, 0.29, 1.84), (0.03, 0.2, 1.6)], [(0.38 * k, 0.08, 2.0), (0.3 * k, 0.17, 1.8), (0.03, 0.2, 1.6)], "gold", "chest", mir=True, n=13, thick=0.05)
    for z in (1.36, 1.46, 1.56, 1.68, 1.8, 1.92):
        b = "chest" if z > 1.6 else "spine"
        y = 0.17 if z < 1.6 else 0.235
        m.add(prism([(-0.05, z - 0.04), (0, z - 0.06), (0.05, z - 0.04), (0.035, z + 0.03), (0, z + 0.05), (-0.035, z + 0.03)], 0.06), "gold_dark", b, loc=(0, y, 0), bevel=0.01)
        m.add(gem(0.02, 0.035, 0.035, 4), E, b, loc=(0, y + 0.034, z))
    # throat
    for d in (0.03, 0.075):
        muscle(m, "chest", (d, -0.06, 2.0, 0.03, 0.03), (d * 0.9, -0.07, 2.08, 0.032, 0.03), (d * 0.8, -0.05, 2.18, 0.03, 0.03))
    diamond(m, "chest", 1.86, 0.105, -0.275)
    # waist: narrow belt that runs into a long pointed centre plate, hip blades swept up
    H = "hips"
    m.plate([(0.0, -0.17, 1.42), (0.0, -0.2, 1.24), (0, -0.15, 0.88)], [(0.045, -0.16, 1.42), (0.06, -0.185, 1.24), (0, -0.15, 0.88)], [(0.09 * k, -0.13, 1.44), (0.1, -0.14, 1.24), (0, -0.15, 0.88)], "gold", H, mir=True, n=15, thick=0.04)
    m.plate([(0.03, -0.17, 1.28), (0.15 * k, -0.13, 1.22), (0.27 * k, 0.0, 1.27), (0.33 * k, 0.09, 1.42)], [(0.05, -0.19, 1.34), (0.17 * k, -0.155, 1.3), (0.29 * k, -0.02, 1.35), (0.33 * k, 0.09, 1.42)],
            [(0.05, -0.16, 1.4), (0.16 * k, -0.12, 1.38), (0.26 * k, 0.0, 1.41), (0.33 * k, 0.09, 1.42)], "gold_dark", H, mir=True, n=15, thick=0.045)
    m.plate([(0.02, 0.17, 1.42), (0.03, 0.2, 1.25), (0, 0.17, 0.98)], [(0.08, 0.19, 1.4), (0.08, 0.21, 1.25), (0, 0.17, 0.98)], [(0.2 * k, 0.12, 1.4), (0.14, 0.15, 1.25), (0, 0.17, 0.98)], "gold_dark", H, mir=True, n=11, thick=0.04)
    diamond(m, H, 1.32, 0.062, -0.225)


def legs(m, k, slim, hx, kx, fx):
    L, S, F = "leg_l", "shin_l", "foot_l"
    # dark thigh with muscle strands
    m.add(sweep([(hx, 0.01, 1.26, 0.2 * k, 0.24), (hx + 0.035 * k, 0, 1.08, 0.215 * k, 0.24 * k), (kx - 0.01, 0.0, 0.82, 0.13 * k, 0.15)], 8, sides=8, phase=0.5), "tech", L, mir=True, bevel=0)
    for d, y, w in ((-0.06, -0.075, 0.05), (0.0, -0.105, 0.065), (0.065, -0.07, 0.055), (0.09, 0.02, 0.055), (0.03, 0.105, 0.06)):
        muscle(m, L, (hx + d * 0.9 * k, y * k, 1.24, 0.02, 0.02), (hx + 0.03 * k + d * 1.15 * k, y * 1.05 * k, 1.07, w * k, w * k), (kx + d * 0.55 * k, y * 0.75 * k, 0.86, 0.02, 0.02))
    # outer thigh plate
    o = kx + 0.02
    m.plate([(hx + 0.06 * k, -0.12, 1.24), (o + 0.07 * k, -0.14, 1.08), (o + 0.05 * k, -0.1, 0.9)], [(hx + 0.12 * k, -0.06, 1.3), (o + 0.135 * k, -0.045, 1.1), (o + 0.05 * k, -0.1, 0.9)],
            [(hx + 0.11 * k, 0.1, 1.28), (o + 0.1 * k, 0.09, 1.1), (o + 0.05 * k, -0.1, 0.9)], "gold", L, mir=True, n=13, thick=0.04, inlay=E if slim else None, inner=0.6)
    # calf and shin armour: narrow under the knee, wide at the ankle
    m.add(sweep([(kx, 0.02, 0.82, 0.12 * k, 0.14), (kx, 0.05, 0.6, 0.15 * k, 0.17 * k), (fx, 0.03, 0.2, 0.1 * k, 0.12 * k)], 7, sides=8, phase=0.5), "tech", S, mir=True, bevel=0)
    f = 0.5 if slim else 1.0
    for side in (-1, 1):
        m.plate([(kx, -0.125 * k, 0.72), (kx, -0.14 * k, 0.5), (fx, -0.13 * f - 0.02, 0.33), (fx, -0.2 * f, 0.17)],
                [(kx + side * 0.055 * k, -0.095 * k, 0.72), (kx + side * 0.075 * k, -0.1 * k, 0.5), (fx + side * 0.09 * f, -0.09 * f, 0.33), (fx + side * 0.13 * f, -0.13 * f, 0.19)],
                [(kx + side * 0.085 * k, 0.0, 0.76), (kx + side * 0.11 * k, 0.02, 0.52), (fx + side * 0.125 * f, 0.03, 0.33), (fx + side * 0.175 * f, 0.02, 0.14)],
                "gold", S, mir=True, n=13, thick=0.035, out=(side * 0.6, -0.8, 0))
        m.plate([(kx + side * 0.085 * k, 0.02, 0.62), (fx + side * 0.13 * f, 0.05, 0.3), (fx + side * 0.13 * f, 0.08, 0.1)], [(kx + side * 0.06 * k, 0.12 * k, 0.56), (fx + side * 0.09 * f, 0.13 * f, 0.3), (fx + side * 0.1 * f, 0.15 * f, 0.1)],
                [(kx, 0.13 * k, 0.6), (fx, 0.16 * f, 0.32), (fx, 0.18 * f, 0.1)], "gold_dark", S, mir=True, n=9, thick=0.035, out=(side * 0.6, 0.8, 0))
    m.plate([(fx - 0.03, 0.13 * f, 0.5), (fx - 0.035, 0.2 * f, 0.34), (fx, 0.32 * f, 0.36)], [(fx, 0.15 * f, 0.56), (fx, 0.25 * f, 0.36), (fx, 0.32 * f, 0.36)], [(fx + 0.03, 0.13 * f, 0.5), (fx + 0.035, 0.2 * f, 0.34), (fx, 0.32 * f, 0.36)], "gold", S, mir=True, n=9, thick=0.03)
    if slim:
        # knee blade and a long pointed boot
        m.plate([(kx - 0.07, -0.08, 0.76), (kx - 0.075, -0.13, 0.86), (kx, -0.09, 1.04)], [(kx, -0.12, 0.66), (kx, -0.175, 0.84), (kx, -0.09, 1.04)], [(kx + 0.07, -0.08, 0.76), (kx + 0.075, -0.13, 0.86), (kx, -0.09, 1.04)], "gold", S, mir=True, n=13, thick=0.04)
        m.add(gem(0.03, 0.06, 0.07, 4, squash=0.6), E, S, loc=(kx, -0.17, 0.82), mir=True)
        m.add(sweep([(fx, 0.03, 0.3, 0.1, 0.12), (fx, 0.01, 0.2, 0.12, 0.17), (fx, -0.1, 0.1, 0.09, 0.1), (fx, -0.2, 0.01, 0.006, 0.006)], 9, sides=6, phase=0.5), "gold", F, mir=True, bevel=0)
        for side in (-1, 1):
            m.plate([(fx + side * 0.02, -0.09, 0.24), (fx + side * 0.03, -0.13, 0.11), (fx, -0.23, 0.0)], [(fx + side * 0.06, -0.07, 0.25), (fx + side * 0.07, -0.09, 0.11), (fx, -0.23, 0.0)], [(fx + side * 0.09, 0.04, 0.3), (fx + side * 0.075, 0.01, 0.12), (fx, -0.23, 0.0)], "gold", F, mir=True, n=11, thick=0.025, out=(side, -0.3, 0))
        m.plate([(fx - 0.03, 0.08, 0.24), (fx - 0.03, 0.12, 0.14), (fx, 0.2, 0.02)], [(fx, 0.1, 0.25), (fx, 0.15, 0.15), (fx, 0.2, 0.02)], [(fx + 0.03, 0.08, 0.24), (fx + 0.03, 0.12, 0.14), (fx, 0.2, 0.02)], "ceramic", F, mir=True, n=9, thick=0.02)
        m.add(gem(0.03, 0.07, 0.07, 4, squash=0.6), E, F, loc=(fx, -0.115, 0.19), rot=(-12, 0, 0), mir=True)
        return
    # knee: cut diamond around a crystal
    y = -0.12
    m.add(gem(0.165, 0.26, 0.24, 4, squash=0.55), "gold_dark", S, loc=(kx, y + 0.045, 0.82), mir=True, bevel=0.018)
    m.add(gem(0.14, 0.225, 0.2, 4, squash=0.7), "gold", S, loc=(kx, y, 0.82), mir=True, bevel=0.014)
    m.add(gem(0.075, 0.125, 0.115, 4, squash=0.45), "tech", S, loc=(kx, y - 0.062, 0.82), mir=True, bevel=0.006, panel=False)
    m.add(gem(0.06, 0.105, 0.095, 4, squash=0.75), E, S, loc=(kx, y - 0.07, 0.82), mir=True)
    # foot: domed cap with a port, three claws
    m.add(sweep([(fx, 0.17, 0.08, 0.15, 0.14), (fx, 0.05, 0.15, 0.3, 0.27), (fx, -0.12, 0.13, 0.33, 0.24), (fx, -0.26, 0.07, 0.2, 0.12)], 11, sides=6, phase=0.5, up=(0, 0, 1)), "gold", F, mir=True, bevel=0)
    m.add(gem(0.07, 0.05, 0.03, 6), "gold_dark", F, loc=(fx, -0.17, 0.212), rot=(28, 0, 0), mir=True, panel=False, bevel=0.006)
    m.add(gem(0.045, 0.05, 0.03, 6), E, F, loc=(fx, -0.176, 0.224), rot=(28, 0, 0), mir=True)
    for dx, dy, r, q in ((0.0, -0.24, 0, 1.3), (0.15, -0.15, 34, 1.15), (-0.14, -0.15, -30, 1.15)):
        at = dict(loc=(fx + dx, dy, 0), rot=(0, 0, r), mir=True, scale=q)
        m.add(sweep([(0, 0.12, 0.08, 0.1, 0.13), (0, 0.0, 0.095, 0.125, 0.14), (0, -0.075, 0.07, 0.1, 0.11)], 6, sides=6, phase=0.5, up=(0, 0, 1)), "gold", F, bevel=0, **at)
        m.add(sweep([(0, -0.04, 0.072, 0.082, 0.095), (0, -0.11, 0.066, 0.07, 0.085), (0, -0.21, 0.006, 0.008, 0.01)], 7, up=(0, 0, 1)), "ceramic", F, bevel=0, **at)


def arms(m, k):
    A, G = "arm_l", "fore_l"
    sx, ex, wx = 0.4 * k + 0.02, 0.54 * k + 0.04, 0.7 * k + 0.08
    m.add(sweep([(sx, 0.02, 1.98, 0.14 * k, 0.17 * k), (sx + 0.07, 0.03, 1.8, 0.145 * k, 0.17 * k), (ex, 0.04, 1.6, 0.1 * k, 0.11 * k)], 8, sides=8, phase=0.5), "tech", A, mir=True, bevel=0)
    for d, y, w in ((0.055, -0.02, 0.06), (0.02, -0.075, 0.055), (-0.045, -0.055, 0.05), (0.03, 0.07, 0.055)):
        muscle(m, A, (sx + d * k, 0.02 + y * k, 1.94, 0.02, 0.02), (sx + 0.07 + d * k, 0.03 + y * k, 1.79, w * k, w * k), (ex + d * 0.6 * k, 0.04 + y * 0.7 * k, 1.63, 0.018, 0.018))
    m.add(lathe([(0, -0.05), (0.055, -0.05), (0.07, -0.03), (0.07, 0.03), (0.055, 0.05), (0, 0.05)], 16), "gold_dark", G, loc=(ex, 0.04, 1.6), rot=(90, 0, 20), scale=(k, k, 1.5 * k), mir=True, bevel=0.006)
    m.add(gem(0.032, 0.025, 0.02, 12), E, G, loc=(ex - 0.005, 0.04 - 0.08 * k, 1.6), rot=(90, 0, 10), mir=True)
    m.add(sweep([(ex, 0.04, 1.6, 0.08 * k, 0.09 * k), (ex + (wx - ex) * 0.4, 0.0, 1.47, 0.12 * k, 0.12 * k), (wx - 0.01, -0.07, 1.29, 0.065, 0.065)], 7, sides=8, phase=0.5), "tech", G, mir=True, bevel=0)
    # gauntlet: outer shell with a blade past the elbow, inner shell
    mx = (ex + wx) / 2
    m.plate([(ex + 0.05 * k, -0.06 * k, 1.58), (mx + 0.05 * k, -0.12 * k, 1.44), (wx + 0.01, -0.13, 1.27)], [(ex + 0.13 * k, 0.05, 1.74), (mx + 0.15 * k, -0.02, 1.46), (wx + 0.05, -0.1, 1.24)], [(ex + 0.07 * k, 0.12 * k, 1.64), (mx + 0.09 * k, 0.09 * k, 1.44), (wx + 0.03, -0.01, 1.28)],
            "gold", G, mir=True, n=15, thick=0.035, inlay=E, inner=0.72, span=(0.25, 0.75))
    m.plate([(ex - 0.03 * k, -0.05 * k, 1.55), (mx - 0.05 * k, -0.11 * k, 1.44), (wx - 0.04, -0.12, 1.28)], [(ex + 0.02, -0.1 * k, 1.56), (mx + 0.01, -0.155 * k, 1.44), (wx - 0.01, -0.145, 1.27)], [(ex + 0.055 * k, -0.05 * k, 1.56), (mx + 0.055 * k, -0.11 * k, 1.44), (wx + 0.02, -0.12, 1.28)], "gold_dark", G, mir=True, n=11, thick=0.03)
    # hand: knuckle plate and claw fingers around the blade emitter
    m.add(gem(0.055, 0.05, 0.06, 6), "tech", G, loc=(wx - 0.005, -0.085, 1.255), mir=True, bevel=0.01, panel=False)
    for d, y in ((-0.045, -0.02), (-0.015, -0.045), (0.02, -0.045)):
        m.add(sweep([(wx + d, -0.09 + y, 1.25, 0.028, 0.028), (wx + d * 1.3 - 0.015, -0.13 + y, 1.18, 0.028, 0.028), (wx + d * 1.1 - 0.005, -0.12 + y, 1.09, 0.004, 0.004)], 5, sides=6), "tech_light", G, mir=True, bevel=0)
    m.add(lathe([(0, -0.02), (0.045, -0.02), (0.06, 0.0), (0.06, 0.03), (0.045, 0.05), (0, 0.05)], 16), "gold", G, loc=(wx + 0.015, -0.085, 1.25), rot=(200, -20, 0), mir=True, bevel=0.005)


def diamond(m, bone, z, r, y):
    """Crystal in a layered golden diamond frame on the front."""
    m.add(gem(r * 1.45, r * 1.95, r * 1.95, 4, squash=0.4), "gold", bone, loc=(0, y + 0.03, z), bevel=0.01, panel=False)
    m.add(gem(r * 1.0, r * 1.4, r * 1.4, 4, squash=0.5), "tech", bone, loc=(0, y + 0.004, z), bevel=0.006, panel=False)
    m.add(gem(r * 0.84, r * 1.22, r * 1.22, 4, squash=0.7), E, bone, loc=(0, y - 0.01, z))
    m.add(gem(r * 0.36, r * 0.62, r * 0.62, 4, squash=1.75), "energy_core", bone, loc=(0, y - 0.01, z))


def jewel(m, bone, at, r, h, yaw=0, tilt=0, roll=0, mir=False):
    """Long oval crystal in a golden setting, facing the front."""
    p = dict(loc=at, rot=(tilt, roll, yaw), mir=mir)
    m.add(gem(r * 1.6, h * 1.4, h * 1.4, 8, squash=0.55), "gold", bone, bevel=0.007, panel=False, **p)
    front = (at[0] + math.sin(math.radians(yaw)) * r * 0.45, at[1] - math.cos(math.radians(yaw)) * r * 0.45, at[2])
    m.add(gem(r, h, h, 8, squash=0.75), E, bone, **{**p, "loc": front})


def blades(m, length=1.0, width=1.0, x=0.0):
    """Energy blades from the wrists, outwards and down: broad ridged blade, white core, ragged barbs."""
    wx = m.bones["blade_l"][0][0]
    a, b = Vector((wx + 0.02, -0.09, 1.24)), Vector((wx + 0.45 * length, -0.2, 1.24 - 1.02 * length))
    d = (b - a).normalized()
    side = d.cross(Vector((0, -1, 0))).normalized()  # in the plane of the blade
    if side.x < 0:
        side.negate()

    def p(t, o=0.0, y=0.0):
        return tuple(a.lerp(b, t) + side * o * width + Vector((0, y, 0)))
    B = "blade_l"
    for y in (-1, 1):  # front and back half: sharp edges, raised middle
        m.add(leaf([p(0, -0.04), p(0.12, -0.085), p(0.3, -0.055), p(0.55, -0.06), p(1)], [p(0, 0, y * 0.03), p(0.12, 0, y * 0.036), p(0.3, 0.005, y * 0.032), p(0.55, 0.0, y * 0.026), p(1)],
                   [p(0, 0.045), p(0.12, 0.075), p(0.3, 0.09), p(0.55, 0.055), p(1)], n=21, thick=0.01, rim=0.2, sunk=0, puff=0.0, out=(0, y, 0)), E, B, mir=True)
    m.add(sweep([(*p(0.0), 0.025, 0.08), (*p(0.35), 0.03, 0.074), (*p(0.8), 0.004, 0.02)], 7), "energy_core", B, mir=True)
    for k0, k1, k2, o1, o2 in ((0.36, 0.22, 0.06, 0.11, 0.17), (0.6, 0.47, 0.34, 0.07, 0.115), (0.44, 0.3, 0.16, -0.08, -0.125), (0.72, 0.62, 0.52, -0.045, -0.075)):
        m.add(sweep([(*p(k0, o1 * 0.3), 0.05, 0.022), (*p(k1, o1), 0.045, 0.02), (*p(k2, o2), 0.003, 0.003)], 6), E, B, mir=True)


def head(m, apex=2.74, mat="ceramic", wide=1.0):
    """Dark skull with a glowing mask under a cut, pointed hood."""
    H = "head"
    m.add(sweep([(0, 0.03, 2.06, 0.13, 0.15), (0, 0.02, 2.22, 0.2, 0.22), (0, 0.04, 2.4, 0.14, 0.18)], 7, sides=8, phase=0.5), "tech", H, bevel=0)
    w = wide
    # mask: two cheek blades that meet in a long chin, burning eyes
    m.plate([(0.0, -0.17, 2.33), (0.0, -0.185, 2.2), (0, -0.15, 2.03)], [(0.035, -0.17, 2.32), (0.045, -0.165, 2.19), (0, -0.15, 2.03)], [(0.09, -0.12, 2.35), (0.085, -0.115, 2.19), (0, -0.15, 2.03)], E, H, mir=True, n=11, thick=0.03, out=(0.3, -1, 0), sunk=0)
    m.plate([(0.025, -0.186, 2.235), (0.06, -0.175, 2.262), (0.1, -0.125, 2.31)], [(0.03, -0.198, 2.25), (0.065, -0.186, 2.28), (0.1, -0.125, 2.31)], [(0.03, -0.19, 2.268), (0.062, -0.18, 2.3), (0.1, -0.125, 2.31)], "energy_core", H, mir=True, n=7, thick=0.02, sunk=0, out=(0.3, -1, 0))
    m.plate([(0.05, -0.15, 2.18), (0.09, -0.12, 2.12), (0.03, -0.15, 2.0)], [(0.075, -0.15, 2.2), (0.115, -0.115, 2.13), (0.03, -0.15, 2.0)], [(0.1, -0.1, 2.28), (0.14, -0.05, 2.16), (0.03, -0.15, 2.0)], "tech_light", H, mir=True, n=9, thick=0.025, out=(0.6, -0.8, 0))
    # hood: golden rim around a bright cut field, both halves meet in a sharp keel
    top = (0, -0.02, apex)
    m.plate([(0.0, -0.225, 2.26), (0.0, -0.24, 2.4), (0.0, -0.14, 2.4 + (apex - 2.4) * 0.5), top], [(0.07 * w, -0.2, 2.29), (0.1 * w, -0.165, 2.4), (0.045 * w, -0.1, 2.4 + (apex - 2.4) * 0.5), top],
            [(0.2 * w, -0.09, 2.2), (0.17 * w, -0.01, 2.36), (0.075 * w, -0.01, 2.4 + (apex - 2.4) * 0.5), top], mat, H, mir=True, n=17, thick=0.03, out=(0.6, -0.8, 0.1), rim=0.08, puff=0.05)
    m.plate([(0.0, -0.25, 2.2), (0.08 * w, -0.2, 2.265), (0.225 * w, -0.1, 2.12)], [(0.0, -0.275, 2.25), (0.09 * w, -0.22, 2.3), (0.225 * w, -0.1, 2.12)], [(0.0, -0.24, 2.33), (0.1 * w, -0.185, 2.345), (0.225 * w, -0.1, 2.12)], "gold", H, mir=True, n=11, thick=0.03, out=(0.5, -0.8, 0))
    m.plate([(0.19 * w, -0.1, 2.06), (0.175 * w, -0.02, 2.36), (0.08 * w, -0.01, 2.4 + (apex - 2.4) * 0.5), top], [(0.25 * w, -0.05, 2.1), (0.2 * w, 0.03, 2.36), (0.085 * w, 0.03, 2.4 + (apex - 2.4) * 0.5), top],
            [(0.17 * w, 0.09, 2.06), (0.16 * w, 0.14, 2.34), (0.05 * w, 0.08, 2.4 + (apex - 2.4) * 0.5), top], "gold", H, mir=True, n=15, thick=0.03, out=(1, 0, 0))
    m.plate([(0.0, 0.2, 2.06), (0.0, 0.23, 2.34), (0.0, 0.11, 2.4 + (apex - 2.4) * 0.5), top], [(0.09 * w, 0.18, 2.06), (0.09 * w, 0.2, 2.34), (0.03 * w, 0.1, 2.4 + (apex - 2.4) * 0.5), top],
            [(0.17 * w, 0.09, 2.06), (0.16 * w, 0.13, 2.34), (0.05 * w, 0.075, 2.4 + (apex - 2.4) * 0.5), top], "gold_dark", H, mir=True, n=13, thick=0.03, out=(0.3, 1, 0))
    m.add(gem(0.03, 0.075, 0.075, 4, squash=0.7), "gold", H, loc=(0, -0.235, 2.42), rot=(-12, 0, 0), bevel=0.006, panel=False)
    m.add(gem(0.02, 0.055, 0.055, 4, squash=1.0), E, H, loc=(0, -0.247, 2.42), rot=(-12, 0, 0))


def collar(m, up, out=0.3, tip=0.34, width=1.0, crystals=True):
    """The big horns: from the breast crystal around the neck, S-shaped up to `up`."""
    pts = [(0.03, -0.27, 1.8, 0.05, 0.05), (0.17, -0.24, 1.93, 0.11 * width, 0.11), (out, -0.12, 2.14, 0.15 * width, 0.15), (out + 0.01, -0.04, 2.36, 0.14 * width, 0.14), (out - 0.05, -0.02, up - 0.26, 0.11 * width, 0.11), (tip, 0.0, up, 0.004, 0.004)]
    m.add(sweep(pts, 19, sides=6, phase=0.5), "gold", "chest", mir=True, bevel=0)
    m.plate([(0.05, 0.16, 2.0), (0.2, 0.18, 2.08), (out + 0.03, 0.04, 2.22)], [(0.06, 0.2, 2.08), (0.21, 0.2, 2.18), (out + 0.03, 0.04, 2.3)], [(0.05, 0.16, 2.16), (0.18, 0.15, 2.26), (out, 0.03, 2.34)], "gold_dark", "chest", mir=True, n=11, thick=0.04)
    if crystals:
        jewel(m, "chest", (out + 0.012, -0.135, 2.2), 0.032, 0.1, yaw=14, mir=True)
        jewel(m, "chest", (out - 0.035, -0.09, up - 0.3), 0.022, 0.07, yaw=8, mir=True)


def pauldron(m, reach=0.8, rise=0.0, layers=3, size=1.0, fan=24):
    """Shoulder: a fan of swept, pointed leaves; the upper one is the longest and lies on top."""
    A = "arm_l"
    sx = m.bones[A][0][0]
    for i in range(layers):
        long = (reach - sx + 0.14) * (1 - 0.17 * i)
        turn = math.radians(12 - fan * i)
        q = size * (1 - 0.1 * i)
        y0 = 0.02 + 0.018 * i

        def at(u, y, z):  # u along the leaf, z across it; the tip bends up by `rise`
            z += rise * u * u * (1 - 0.3 * i)
            return (sx - 0.14 + math.cos(turn) * u * long - math.sin(turn) * z, y0 + y * q, 2.03 - 0.055 * i + math.sin(turn) * u * long + math.cos(turn) * z)
        tip = at(1, 0, 0.0)
        low = [at(0, -0.13, -0.05), at(0.3, -0.19, -0.075 * q), at(0.65, -0.1, -0.06 * q), tip]
        top = [at(0, -0.1, 0.07), at(0.3, -0.13, 0.12 * q), at(0.65, -0.05, 0.075 * q), tip]
        back = [at(0, 0.16, 0.02), at(0.3, 0.2, 0.02), at(0.65, 0.1, -0.01), tip]
        m.plate(low, top, back, "gold_dark" if i == 1 else "gold", A, mir=True, n=17, thick=0.045, rim=0.12, puff=0.08)
    m.add(gem(0.03, 0.06, 0.05, 4), E, A, loc=(sx + 0.03, -0.185 * size, 2.0), mir=True)


def tail(m):
    pts = [(0, 0.2, 1.22), (0, 0.42, 1.1), (0, 0.58, 0.88), (0, 0.64, 0.64), (0, 0.6, 0.42), (0, 0.5, 0.26)]
    parent = "hips"
    for i in range(5):
        b = f"tail_{i + 1}"
        m.bone(b, pts[i], parent)
        parent = b
        w = 0.15 - 0.018 * i
        a, c = pts[i], pts[i + 1]
        lerp = lambda k: [a[j] + (c[j] - a[j]) * k for j in range(3)]
        m.add(sweep([(*a, w * 0.8, w * 0.8), (*c, w * 0.66, w * 0.66)], 3, sides=8, up=(1, 0, 0)), "tech", b, bevel=0)
        for k in (0.1, 0.43, 0.76):
            m.add(sweep([(*lerp(k), w * 1.2, w * 1.2), (*lerp(k + 0.12), w * 1.32, w * 1.32), (*lerp(k + 0.26), w * 1.0, w * 1.0)], 4, sides=6, up=(1, 0, 0)), "gold" if k < 0.4 else "tech_light", b, bevel=0)
        m.add(gem(0.022, 0.05, 0.05, 4), E, b, loc=[p + q for p, q in zip(lerp(0.24), (0, w * 0.62, w * 0.3))])
    T = dict(loc=(0, 0.46, 0.2), rot=(-28, 0, 0))
    m.add(gem(0.085, 0.13, 0.29, 4, squash=0.8), "gold", "tail_5", bevel=0.012, panel=False, **T)
    m.add(gem(0.05, 0.085, 0.19, 4, squash=1.6), E, "tail_5", **T)


def skirt(m, side=0.75, mat="ceramic", flare=0.16):
    """Hanging plates at the hips with a golden back layer."""
    k = m.bones["leg_l"][0][0]
    z = 1.36
    for q, mt, y in ((1.0, "gold", 0.0), (0.8, mat, -0.022)):
        a = [(k - 0.02, -0.15, z), (k + 0.02, -0.17, z - side * 0.45), (k + flare * 0.5, -0.05, z - side)]
        r = [(k + 0.08, -0.14, z + 0.02), (k + 0.13 + flare * 0.5, -0.13, z - side * 0.4), (k + flare * 0.5, -0.05, z - side)]
        b = [(k + 0.14, 0.02, z), (k + 0.15 + flare, 0.0, z - side * 0.38), (k + flare * 0.5, -0.05, z - side)]
        c = Vector((k + 0.07 + flare * 0.4, -0.1, z - side * 0.38))
        sh = lambda line: [tuple(c + (Vector(p) - c) * q + Vector((0.6 * -y, y, 0))) for p in line]
        m.plate(sh(a), sh(r), sh(b), mt, "leg_l", mir=True, n=17, thick=0.03, puff=0.06)


# --- animation -------------------------------------------------------------------------------

def both(name, rot, loc=(0, 0, 0), flip=1):
    """The same pose for the left bone and, mirrored, for the right one."""
    return {name + "_l": {"rot": rot, "loc": loc}, name + "_r": {"rot": (rot[0], -rot[1], -rot[2]), "loc": (-loc[0], loc[1], loc[2])}}


def tails(m, t, swing=9, curl=0.0, cycles=1):
    return {b: {"rot": (curl + 3 * sin(t, cycles, 0.1 * i), swing * sin(t, cycles, -0.12 * i) * 0.6, swing * sin(t, cycles, -0.12 * i))}
            for i, b in enumerate(b for b in m.bones if b.startswith("tail_"))}


def gait(m, t, stride, knee, bob, lean, arm, extra):
    p = {}
    for s, ph in (("_l", 0.0), ("_r", 0.5)):
        k = 1 if s == "_l" else -1
        sw = sin(t, 1, ph)
        p["leg" + s] = {"rot": (-stride * sw - lean * 0.5, 0, 0)}
        p["shin" + s] = {"rot": (6 + knee * max(0, sin(t, 1, ph + 0.27)) ** 1.3, 0, 0)}
        p["foot" + s] = {"rot": (stride * 0.45 * sw - knee * 0.35 * max(0, sin(t, 1, ph + 0.27)), 0, 0)}
        p["arm" + s] = {"rot": (arm * sw + lean * 0.8, -7 * k, 0)}
        p["fore" + s] = {"rot": (-16 - arm * 0.4 * (1 + sw), 0, 0)}
    p["hips"] = {"loc": (0, 0, -bob * 0.8 + bob * abs(sin(t, 1, 0.0))), "rot": (lean, 0, 5 * sin(t))}
    p["spine"] = {"rot": (lean * 0.3, 0, -5 * sin(t))}
    p["chest"] = {"rot": (0, 0, -5 * sin(t))}
    p["head"] = {"rot": (-lean * 1.1, 0, 5 * sin(t))}
    p["extra"] = extra(t)
    p.update(tails(m, t, 12, -lean * 0.6))
    return p


GUARD = {"arm_l": (-6, -9, 0), "arm_r": (-6, 9, 0), "fore_l": (-20, 0, 0), "fore_r": (-20, 0, 0), "leg_l": (-9, -4, 0), "leg_r": (7, 4, 0), "shin_l": (12, 0, 0), "shin_r": (9, 0, 0),
         "foot_l": (-3, 4, 0), "foot_r": (-14, -4, 0), "hips": (4, 0, 0), "spine": (4, 0, 0), "chest": (2, 0, 0), "head": (-8, 0, 0)}


def pose(over=None, drop=0.035):
    """GUARD plus changes; every value is a rotation, `hips_loc` moves the body."""
    over = dict(over or {})
    loc = over.pop("hips_loc", (0, 0, 0))
    r = {**GUARD, **over}
    p = {b: {"rot": v} for b, v in r.items()}
    p["hips"]["loc"] = (loc[0], loc[1], loc[2] - drop)
    return p


def timeline(t, *steps):
    """Blends whole poses: (time, pose dict)."""
    if t <= steps[0][0]:
        return steps[0][1]
    for (ta, a), (tb, b) in zip(steps, steps[1:]):
        if t <= tb:
            k = smooth(ta, tb, t)
            out = {}
            for bone in set(a) | set(b):
                pa, pb = a.get(bone, {}), b.get(bone, {})
                out[bone] = {c: tuple(x + (y - x) * k for x, y in zip(pa.get(c, (0, 0, 0)), pb.get(c, (0, 0, 0)))) for c in ("rot", "loc")}
            return out
    return steps[-1][1]


def animate(m, extra=None):
    extra = extra or (lambda t: {})

    @m.anim("idle", 3.0)
    def idle(t):
        p = pose(drop=0.035 + 0.012 * sin(t))
        p["chest"]["rot"] = (2 + 1.6 * sin(t), 0, 1.5 * sin(t, 1, 0.2))
        p["head"]["rot"] = (-8 - sin(t), 0, 4 * sin(t, 1, 0.3))
        for s, k in (("_l", 1), ("_r", -1)):
            p["arm" + s]["rot"] = (-6 + 2 * sin(t, 1, 0.1), -9 * k - 2 * k * sin(t), 0)
        p["extra"] = extra(t)
        p.update(tails(m, t))
        return p
    m.anim("walk", 1.0)(lambda t: gait(m, t, 26, 38, 0.05, 5, 20, extra))
    m.anim("sprint", 0.6)(lambda t: gait(m, t, 44, 74, 0.09, 20, 30, extra))

    def strike(name, seconds, wind, hit, end=None):
        def fn(t):
            p = timeline(t, (0, pose()), (0.32, pose(wind)), (0.5, pose(hit)), (0.64, pose(end or hit)), (1, pose()))
            p = {b: dict(v) for b, v in p.items()}
            p["extra"] = {}
            p.update(tails(m, t, 16))
            return p
        m.anim(name, seconds, loop=False)(fn)
    # One blade cuts wide across the front, the other stays tucked back, so that left and right are told
    # apart from the game camera. The torso turns with the striking arm.
    def slash(name, arm, off, k):  # k: 1 = the right arm, from his right to his left
        strike(name, 0.6, {"arm" + arm: (-84, 0, -88 * k), "fore" + arm: (-8, 0, -12 * k), "arm" + off: (22, -16 * k, 0), "fore" + off: (-34, 0, 0),
                           "chest": (-4, 0, -26 * k), "spine": (0, 0, -12 * k), "head": (-6, 0, 30 * k), "hips_loc": (0, 0.06, 0)},
               {"arm" + arm: (-72, 0, 34 * k), "fore" + arm: (-6, 0, 16 * k), "arm" + off: (44, -22 * k, 0), "fore" + off: (-30, 0, 0),
                "chest": (12, 0, 24 * k), "spine": (8, 0, 12 * k), "head": (-14, 0, -28 * k), "leg" + arm: (-28, 5 * k, 0), "hips_loc": (0, -0.16, -0.05)})
    slash("attack_a", "_r", "_l", 1)
    slash("attack_b", "_l", "_r", -1)
    strike("heavy", 0.95, {"arm_l": (-165, -14, 0), "arm_r": (-165, 14, 0), "fore_l": (-35, 0, 0), "fore_r": (-35, 0, 0), "chest": (-20, 0, 0), "spine": (-10, 0, 0), "head": (10, 0, 0), "hips_loc": (0, 0.05, 0.06)},
           {"arm_l": (-46, 6, 0), "arm_r": (-46, -6, 0), "fore_l": (-6, 0, 0), "fore_r": (-6, 0, 0), "chest": (30, 0, 0), "spine": (20, 0, 0), "head": (-34, 0, 0), "leg_l": (-46, -6, 0), "shin_l": (52, 0, 0), "leg_r": (20, 6, 0), "shin_r": (40, 0, 0), "hips_loc": (0, -0.14, -0.16)})

    @m.anim("cast", 1.0, loop=False)
    def cast(t):
        up = pose({"arm_l": (-120, -30, 0), "arm_r": (18, 32, 0), "fore_l": (-20, 0, 0), "chest": (-14, 0, 10), "head": (4, 0, -6), "hips_loc": (0, 0, 0.04)})
        p = timeline(t, (0, pose()), (0.35, up), (0.7, up), (1, pose()))
        p = {b: dict(v) for b, v in p.items()}
        k = pulse(0.2, 0.4, 0.6, 0.9, t)
        p["blade_l"] = {"scale": 1 + 0.3 * k}
        p["extra"] = {"scale": 1 + 0.25 * k, "loc": (0, 0, 0.08 * k)}
        p.update(tails(m, t, 14))
        return p

    @m.anim("hit", 0.35, loop=False)
    def hit(t):
        p = timeline(t, (0, pose()), (0.3, pose({"chest": (-18, 0, 10), "spine": (-8, 0, 0), "head": (-20, 0, -8), "arm_l": (10, -30, 0), "arm_r": (10, 30, 0), "hips_loc": (0, 0.08, 0)})), (1, pose()))
        return {**p, "extra": {}}

    @m.anim("death", 1.7, loop=False)
    def death(t):
        kneel = pose({"leg_l": (-62, -8, 0), "leg_r": (-8, 6, 0), "shin_l": (98, 0, 0), "shin_r": (96, 0, 0), "foot_l": (-30, 0, 0), "foot_r": (30, 0, 0), "chest": (22, 0, 0), "spine": (14, 0, 0), "head": (28, 0, 0),
                      "arm_l": (12, -8, 0), "arm_r": (12, 8, 0), "hips_loc": (0, 0, -0.42)})
        flat = pose({"hips": (86, 0, 0), "leg_l": (4, -8, 0), "leg_r": (-2, 8, 0), "shin_l": (8, 0, 0), "shin_r": (14, 0, 0), "foot_l": (50, 0, 0), "foot_r": (50, 0, 0), "chest": (4, 0, 0), "spine": (2, 0, 0), "head": (-16, 0, 26),
                     "arm_l": (-24, -46, 0), "arm_r": (-10, 40, 0), "fore_l": (-20, 0, 0), "fore_r": (-10, 0, 0), "hips_loc": (0, -0.34, -0.96)})
        p = timeline(t, (0, pose()), (0.12, pose({"chest": (-16, 0, 0), "head": (-18, 0, 0)})), (0.45, kneel), (0.55, kneel), (0.82, flat), (1, flat))
        p = {b: dict(v) for b, v in p.items()}
        off = 1 - smooth(0.4, 0.8, t)
        for s in ("blade_l", "blade_r", "extra"):
            p[s] = {"scale": off}
        p.update(tails(m, 0, 0, -10 * smooth(0.5, 0.9, t)))
        return p

    @m.anim("spawn", 1.4, loop=False)
    def spawn(t):
        crouch = pose({"leg_l": (-70, -10, 0), "leg_r": (-70, 10, 0), "shin_l": (100, 0, 0), "shin_r": (100, 0, 0), "foot_l": (-30, 0, 0), "foot_r": (-30, 0, 0), "spine": (26, 0, 0), "chest": (20, 0, 0), "head": (10, 0, 0), "hips_loc": (0, 0, -0.42)})
        roar = pose({"arm_l": (-20, -62, 0), "arm_r": (-20, 62, 0), "chest": (-20, 0, 0), "head": (-22, 0, 0)})
        p = timeline(t, (0, crouch), (0.25, crouch), (0.55, roar), (0.75, roar), (1, pose()))
        p = {b: dict(v) for b, v in p.items()}
        k = smooth(0.3, 0.55, t)
        for s in ("blade_l", "blade_r", "extra"):
            p[s] = {"scale": k}
        p.update(tails(m, t, 12))
        return p
    return m


# --- variants --------------------------------------------------------------------------------

def guardian():
    m = body("hunter_guardian")
    head(m, 2.7)
    collar(m, 3.02, out=0.34, tip=0.4, width=1.2)
    pauldron(m, 0.82)
    blades(m)
    tail(m)
    # moon on the shoulder and swept thigh blades
    m.crescent("arm_l", (0.62, 0.03, 2.08), (0.98, 0.03, 2.16), (0.84, 0.03, 2.5), 0.2, inlay=None)
    m.plate([(0.33, 0.02, 0.98), (0.44, 0.05, 1.12), (0.42, 0.08, 1.4)], [(0.37, 0.06, 0.94), (0.5, 0.09, 1.12), (0.42, 0.08, 1.4)], [(0.33, 0.12, 0.98), (0.42, 0.14, 1.12), (0.42, 0.08, 1.4)], "gold", "leg_l", mir=True, thick=0.04)
    return animate(m)


def specter():
    m = body("hunter_specter", slim=True, ribs=1)
    head(m, 2.68, wide=0.88)
    collar(m, 3.02, out=0.2, tip=0.13, width=0.72, crystals=False)
    pauldron(m, 0.78, rise=0.1, layers=3, size=0.8, fan=30)
    blades(m, 1.05, 0.8)
    # energy sickles behind the head
    for y in (-1, 1):
        m.add(leaf([(0.2, 0.1, 2.2), (0.36, 0.12, 2.5), (0.72, 0.1, 2.68)], [(0.24, 0.1 + y * 0.03, 2.2), (0.42, 0.12 + y * 0.03, 2.48), (0.72, 0.1, 2.68)], [(0.28, 0.1, 2.18), (0.5, 0.12, 2.44), (0.72, 0.1, 2.68)], out=(0, y, 0), thick=0.01, sunk=0), E, "chest", mir=True)
    skirt(m, 0.8, flare=0.1)
    # long cloth-like blade at the back
    m.plate([(0.1, 0.16, 1.36), (0.2, 0.26, 0.95), (0.3, 0.34, 0.5)], [(0.17, 0.18, 1.36), (0.28, 0.28, 0.98), (0.3, 0.34, 0.5)], [(0.24, 0.12, 1.36), (0.36, 0.22, 1.0), (0.3, 0.34, 0.5)], "ceramic", "hips", mir=True, thick=0.03, out=(0.4, 1, 0))
    return animate(m)


def archon():
    m = body("hunter_archon")
    head(m, 2.72, wide=1.05)
    collar(m, 2.72, out=0.28, tip=0.2, width=1.1, crystals=False)
    pauldron(m, 1.0, rise=0.05, layers=3, size=1.1)
    blades(m, 1.05, 1.1)
    m.crescent("arm_l", (0.94, 0.03, 1.72), (1.2, 0.03, 2.06), (0.98, 0.03, 2.54), 0.25, inner=0.65)
    # floating crown: two moons and a crystal
    m.crescent("extra", (0.42, 0.06, 2.48), (0.62, 0.06, 2.8), (0.2, 0.06, 3.1), 0.2, inner=0.72)
    m.add(gem(0.055, 0.08, 0.08, 6), E, "extra", loc=(0.42, 0.04, 2.52), mir=True)
    m.add(gem(0.06, 0.12, 0.13, 4), E, "extra", loc=(0, 0, 3.1))
    # wings on the thighs and a dark train between the legs
    m.plate([(0.28, -0.08, 0.9), (0.42, -0.07, 1.0), (0.46, 0.03, 1.36)], [(0.33, -0.06, 0.84), (0.5, -0.02, 1.02), (0.46, 0.03, 1.36)], [(0.34, 0.1, 0.92), (0.44, 0.08, 1.06), (0.46, 0.03, 1.36)], "gold", "leg_l", mir=True, thick=0.045)
    m.plate([(-0.1, 0.12, 1.24), (-0.12, 0.15, 0.8), (0, 0.17, 0.36)], [(0, 0.1, 1.24), (0, 0.12, 0.8), (0, 0.17, 0.36)], [(0.1, 0.12, 1.24), (0.12, 0.15, 0.8), (0, 0.17, 0.36)], "tech_light", "hips", thick=0.03, out=(0, -1, 0))
    return animate(m, lambda t: {"loc": (0, 0, 0.03 * sin(t, 1, 0.3)), "rot": (0, 0, 5 * sin(t))})


def phaseblade():
    m = body("hunter_phaseblade", slim=True, ribs=1)
    head(m, 2.7, wide=0.9)
    collar(m, 3.06, out=0.25, tip=0.17, width=0.85, crystals=False)
    pauldron(m, 0.74, rise=0.04, layers=3, size=0.85)
    blades(m, 1.08, 0.9)
    # great wing shields with their own energy blades
    m.crescent("arm_l", (0.97, 0.05, 1.42), (1.22, 0.05, 1.98), (0.68, 0.05, 2.66), 0.36, thick=0.08, inner=0.62)
    for y in (-1, 1):
        m.add(leaf([(1.03, 0.05, 1.78), (0.93, 0.05, 1.48), (0.99, 0.03, 1.02)], [(1.05, 0.05 + y * 0.02, 1.78), (1.0, 0.05 + y * 0.03, 1.46), (0.99, 0.03, 1.02)], [(1.07, 0.05, 1.78), (1.07, 0.05, 1.46), (0.99, 0.03, 1.02)], out=(0, y, 0), thick=0.01, sunk=0), E, "arm_l", mir=True)
    m.add(sweep([(0.9, 0.05, 1.9, 0.03, 0.03), (0.96, 0.05, 1.98, 0.08, 0.08), (1.08, 0.05, 2.0, 0.06, 0.06)], 6, sides=6), "tech_light", "arm_l", mir=True, bevel=0)
    skirt(m, 0.46, flare=0.1)
    return animate(m)


def conduit():
    m = body("hunter_conduit", ribs=1)
    head(m, 2.98, wide=0.9, mat="gold")
    collar(m, 2.62, out=0.26, tip=0.3, width=0.8, crystals=False)
    pauldron(m, 0.82, layers=3, size=0.9)
    blades(m, 1.0, 0.9)
    m.bones["extra"] = ((0, 0.16, 2.62), "chest")
    at = dict(loc=(0, 0.16, 2.62), rot=(80, 0, 0))
    m.add(ring(0.44, 0.03, 0.045, 40), E, "extra", **at)
    for a in (-22, 158):
        m.add(lathe([(0.39, -0.03), (0.44, -0.05), (0.5, 0), (0.44, 0.05), (0.39, 0.03), (0.385, 0), (0.39, -0.03)], 8, a, a + 44), "gold", "extra", bevel=0.01, panel=False, **at)
    m.crescent("arm_l", (0.98, 0.04, 1.56), (1.2, 0.04, 1.98), (0.94, 0.04, 2.44), 0.28, thick=0.07, inner=0.62)
    for y in (-1, 1):
        m.add(leaf([(1.03, 0.04, 1.82), (0.93, 0.04, 1.54), (0.98, 0.02, 1.1)], [(1.05, 0.04 + y * 0.02, 1.82), (1.0, 0.04 + y * 0.03, 1.52), (0.98, 0.02, 1.1)], [(1.07, 0.04, 1.82), (1.07, 0.04, 1.52), (0.98, 0.02, 1.1)], out=(0, y, 0), thick=0.01, sunk=0), E, "arm_l", mir=True)
    m.add(sweep([(0.92, 0.05, 1.9, 0.03, 0.03), (0.98, 0.05, 1.98, 0.08, 0.08), (1.08, 0.05, 1.99, 0.06, 0.06)], 6, sides=6), "tech_light", "arm_l", mir=True, bevel=0)
    skirt(m, 0.66, flare=0.2)
    m.plate([(-0.03, -0.17, 1.2), (-0.035, -0.2, 0.9), (0, -0.16, 0.46)], [(0, -0.19, 1.2), (0, -0.225, 0.9), (0, -0.16, 0.46)], [(0.03, -0.17, 1.2), (0.035, -0.2, 0.9), (0, -0.16, 0.46)], E, "hips", thick=0.02, sunk=0)
    return animate(m, lambda t: {"rot": (0, 0, 0), "loc": (0, 0, 0.025 * sin(t)), "scale": 1 + 0.03 * sin(t, 2)})


ALL = [guardian, specter, archon, phaseblade, conduit]
