"""The five Runner drones (Core, Arc, Shield, Orbit, Spire). They hover: the root bone is on the ground."""
import math

from kit import Model, box, gem, keys, lathe, leaf, pulse, ring, sin, smooth, sweep


E = "energy"


def chassis(name):
    m = Model(name, ground=False)
    m.bone("body", (0, 0, 0.66))
    m.bone("pod_l", (0.36, 0.04, 0.68), "body", mir=True)
    m.bone("fin", (0, 0.05, 0.92), "body")
    m.bone("thruster", (0, 0.02, 0.44), "body")
    m.bone("extra", (0, 0.05, 0.85), "body")
    B = "body"
    # dark, segmented hull
    m.add(sweep([(0, -0.26, 0.64, 0.38, 0.38), (0, -0.06, 0.68, 0.5, 0.48), (0, 0.18, 0.72, 0.44, 0.38), (0, 0.42, 0.78, 0.16, 0.14)], 8, sides=8, up=(0, 0, 1), phase=0.5), "tech", B, bevel=0)
    for y, r in ((0.02, 0.255), (0.12, 0.24), (0.22, 0.205), (0.31, 0.15)):
        m.add(ring(r - 0.02, 0.035, 0.045, 20), "tech_light", B, loc=(0, y, 0.68 + 0.13 * (y - 0.02)), rot=(82, 0, 0), bevel=0)
    m.add(ring(0.085, 0.03, 0.04, 16), E, B, loc=(0, 0.4, 0.765), rot=(80, 0, 0))
    # eye (looks along -Y): thick ring, blue iris rings, burning core
    eye = dict(loc=(0, -0.27, 0.64), rot=(90, 0, 0))
    m.add(lathe([(0, 0), (0.235, 0), (0.25, 0.05), (0.235, 0.13), (0.205, 0.165), (0.185, 0.15), (0.18, 0.09), (0, 0.07)], 32), "tech_light", B, bevel=0, **eye)
    m.add(ring(0.176, 0.016, 0.03, 32, z=0.14), "energy_core", B, **eye)
    m.add(lathe([(0, 0.075), (0.165, 0.085), (0.15, 0.115), (0.12, 0.12), (0, 0.1)], 32), "energy_deep", B, **eye)
    m.add(ring(0.112, 0.014, 0.03, 28, z=0.13), E, B, **eye)
    for q in range(4):
        m.add(ring(0.138, 0.01, 0.026, 5, q * 90 + 12, q * 90 + 58, z=0.125), E, B, **eye)
    m.add(lathe([(0, 0.1), (0.075, 0.115), (0.066, 0.14), (0.045, 0.158), (0.02, 0.166), (0, 0.168)], 24), "energy_core", B, **eye)
    # mask: two hard-edged halves around the eye that meet in a long chin
    kw = dict(mir=True, cut=True, thick=0.09, rim=0.1, sunk=0.12, out=(0.25, -1, 0))
    m.plate([(0.012, -0.4, 0.875), (0.13, -0.41, 0.845), (0.215, -0.4, 0.74), (0.232, -0.4, 0.64)], [(0.012, -0.43, 0.945), (0.17, -0.43, 0.9), (0.28, -0.41, 0.76), (0.29, -0.4, 0.62)],
            [(0.012, -0.31, 0.985), (0.2, -0.27, 0.95), (0.35, -0.24, 0.78), (0.36, -0.22, 0.61)], "gold", B, **kw)
    m.plate([(0.24, -0.37, 0.6), (0.21, -0.38, 0.5), (0.1, -0.38, 0.4), (0.0, -0.36, 0.33)], [(0.3, -0.37, 0.58), (0.255, -0.385, 0.45), (0.13, -0.385, 0.33), (0.0, -0.36, 0.23)],
            [(0.34, -0.2, 0.57), (0.31, -0.2, 0.42), (0.17, -0.25, 0.28), (0.0, -0.31, 0.16)], "gold", B, **kw)
    # shells: crown over the hull, flanks, jaw
    m.plate([(0.0, -0.3, 0.995), (0.0, -0.02, 1.06), (0.0, 0.26, 1.0), (0.0, 0.56, 0.9)], [(0.12, -0.28, 0.98), (0.15, -0.02, 1.02), (0.13, 0.26, 0.96), (0.0, 0.56, 0.9)], [(0.21, -0.25, 0.92), (0.3, -0.02, 0.9), (0.24, 0.24, 0.84), (0.0, 0.56, 0.88)], "gold", B, mir=True, cut=True, thick=0.06, rim=0.1, sunk=0.15, out=(0.4, 0, 1))
    m.plate([(0.24, -0.16, 0.5), (0.24, 0.06, 0.52), (0.16, 0.3, 0.64)], [(0.29, -0.16, 0.44), (0.27, 0.08, 0.46), (0.16, 0.3, 0.64)], [(0.17, -0.14, 0.34), (0.15, 0.06, 0.4), (0.16, 0.3, 0.64)], "gold_dark", B, mir=True, cut=True, thick=0.05, out=(0.8, 0, -0.6))
    m.add(gem(0.035, 0.05, 0.09, 4, squash=0.7), E, B, loc=(0, -0.425, 0.925), rot=(12, 0, 0))
    # lower spike: collar, golden claws, big cut crystal
    m.add(lathe([(0, 0.48), (0.13, 0.48), (0.17, 0.44), (0.17, 0.4), (0.12, 0.36), (0, 0.38)], 8), "tech_light", B, loc=(0, 0.0, 0), bevel=0.006)
    for s in (-1, 1):
        m.plate([(s * 0.03, -0.2, 0.36), (s * 0.05, -0.2, 0.3), (s * 0.08, -0.17, 0.2)], [(s * 0.1, -0.19, 0.38), (s * 0.1, -0.19, 0.3), (s * 0.08, -0.17, 0.2)], [(s * 0.17, -0.08, 0.4), (s * 0.15, -0.1, 0.3), (s * 0.08, -0.17, 0.2)], "gold", B, cut=True, thick=0.03, out=(s, -1, 0))
        m.plate([(s * 0.17, 0.02, 0.44), (s * 0.15, 0.04, 0.3), (s * 0.08, 0.06, 0.16)], [(s * 0.17, 0.09, 0.44), (s * 0.15, 0.09, 0.3), (s * 0.08, 0.06, 0.16)], [(s * 0.12, 0.16, 0.44), (s * 0.1, 0.13, 0.3), (s * 0.08, 0.06, 0.16)], "gold_dark", B, cut=True, thick=0.03, out=(s, 0.6, 0))
    m.add(gem(0.24, 0.05, 0.74, 4, squash=0.9), E, "thruster", loc=(0, 0.02, 0.4), rot=(6, 0, 0))
    m.add(gem(0.07, 0.03, 0.67, 4, squash=3.1), "energy_core", "thruster", loc=(0, 0.02, 0.38), rot=(6, 0, 0))
    return m


def shoulder(m, x=0.36):
    """Joint and golden arch between hull and pod."""
    m.add(lathe([(0, 0), (0.1, 0), (0.115, 0.03), (0.09, 0.05), (0.115, 0.07), (0.115, 0.1), (0.09, 0.12), (0, 0.12)], 16), "tech_light", "body", loc=(x - 0.12, 0.04, 0.68), rot=(0, 90, 0), mir=True, bevel=0)
    m.plate([(0.24, -0.16, 0.93), (x + 0.02, -0.17, 0.94), (x + 0.15, -0.12, 0.84)], [(0.22, 0.03, 0.99), (x + 0.03, 0.03, 1.01), (x + 0.21, 0.04, 0.86)], [(0.24, 0.22, 0.91), (x + 0.02, 0.24, 0.92), (x + 0.15, 0.2, 0.82)], "gold", "body", mir=True, cut=True, thick=0.05, out=(0.1, 0, 1))


def pods(m, r=0.25, x=0.36):
    """Ring engines: broad bezel, glowing ring, dark bore."""
    P = "pod_l"
    shoulder(m, x)
    at = dict(loc=(x, 0.04, 0.68), rot=(0, 90, -8), mir=True, scale=r / 0.25)
    m.add(lathe([(0.12, 0), (0.2, -0.02), (0.24, 0.02), (0.24, 0.12), (0.2, 0.16), (0.12, 0.13), (0.12, 0)], 32), "tech", P, bevel=0, **at)
    for q in range(2):
        m.add(lathe([(0.205, -0.03), (0.262, 0.0), (0.275, 0.07), (0.262, 0.14), (0.215, 0.185), (0.198, 0.17), (0.205, -0.03)], 14, q * 180 + 97, q * 180 + 263), "gold", P, bevel=0.008, **at)
    m.add(ring(0.172, 0.034, 0.05, 36, z=0.155), E, P, **at)
    m.add(ring(0.172, 0.012, 0.055, 36, z=0.16), "energy_core", P, **at)
    m.add(lathe([(0, 0.04), (0.14, 0.04), (0.15, 0.17), (0.135, 0.175), (0.12, 0.1), (0, 0.08)], 32), "tech_light", P, bevel=0, **at)
    m.add(ring(0.07, 0.014, 0.03, 24, z=0.095), E, P, **at)
    m.add(box(0.07, 0.05, 0.05), "gold_dark", P, loc=(x + 0.13 * r / 0.25, -0.2 * r / 0.25, 0.68), rot=(0, 0, -8), mir=True, bevel=0.01)


def animate(m, extra=None):
    """extra(t): pose of the variant's own moving part for looping animations."""
    m.raise_by(0.3)  # room for the crystal below the hull
    extra = extra or (lambda t: {})

    def base(t, bob=0.04, lean=0.0, flame=0.12):
        p = {"body": {"loc": (0, 0, bob * sin(t)), "rot": (lean + 1.5 * sin(t, 1, 0.25), 2 * sin(t, 1, 0.1), 0)},
             "pod_l": {"rot": (6 * sin(t, 1, 0.2), 0, 0)}, "pod_r": {"rot": (6 * sin(t, 1, 0.2), 0, 0)},
             "thruster": {"scale": (1, 1, 1 + flame * sin(t, 4))}, "fin": {"rot": (2 * sin(t, 1, 0.4), 0, 0)}}
        p["extra"] = extra(t)
        return p
    m.anim("idle", 2.4)(lambda t: base(t))

    @m.anim("move", 0.8)
    def move(t):
        p = base(t, 0.025, 17, 0.2)
        for s in ("pod_l", "pod_r"):
            p[s] = {"rot": (-24 + 4 * sin(t, 2), 0, 0)}
        p["thruster"] = {"rot": (28, 0, 0), "scale": (0.9, 0.9, 1.35 + 0.2 * sin(t, 4))}
        p["fin"] = {"rot": (6 + 2 * sin(t, 2), 0, 0)}
        return p

    @m.anim("dodge", 0.45, loop=False)
    def dodge(t):
        k = pulse(0, 0.3, 0.6, 1, t)
        return {"body": {"rot": (20 * k, 360 * smooth(0, 1, t), 0), "loc": (0, 0, 0.14 * k), "scale": 1 - 0.12 * k}, "thruster": {"scale": (1, 1, 1 + 1.2 * k)},
                "pod_l": {"loc": (-0.05 * k, 0, 0)}, "pod_r": {"loc": (0.05 * k, 0, 0)}, "fin": {}, "extra": {}}

    @m.anim("build", 1.2)
    def build(t):
        p = base(t, 0.03, 20)
        p["body"]["rot"] = (20 + 3 * sin(t, 2), 5 * sin(t), 9 * sin(t))
        for s, k in (("pod_l", 1), ("pod_r", -1)):
            p[s] = {"rot": (360 * t, 0, 0), "loc": (0.04 * k * (0.5 + 0.5 * sin(t, 2)), 0, 0)}
        p["thruster"] = {"scale": (1 + 0.2 * sin(t, 3), 1 + 0.2 * sin(t, 3), 1 + 0.25 * sin(t, 3))}
        return p

    @m.anim("hit", 0.35, loop=False)
    def hit(t):
        k = 1 - t
        return {"body": {"rot": (-22 * k * smooth(0, 0.2, t), 14 * k * sin(t, 2), 0), "loc": (0, 0.1 * pulse(0, 0.2, 0.3, 1, t), 0)}, "pod_l": {}, "pod_r": {}, "thruster": {"scale": 1 - 0.4 * k * smooth(0, 0.2, t)}, "fin": {}, "extra": {}}

    @m.anim("death", 1.5, loop=False)
    def death(t):
        fall = min(1, max(0, (t - 0.12) / 0.4)) ** 2
        bounce = 0.09 * pulse(0.52, 0.62, 0.62, 0.74, t)
        off = smooth(0.1, 0.3, t)
        return {"body": {"loc": (0, 0, -0.46 * fall + bounce), "rot": (30 * fall, 62 * fall, 70 * smooth(0.05, 0.6, t))}, "thruster": {"scale": 1 - off},
                "pod_l": {"loc": (0.1 * fall, 0, -0.04 * fall), "rot": (50 * fall, 0, 0)}, "pod_r": {"loc": (-0.05 * fall, 0, 0), "rot": (-30 * fall, 0, 0)},
                "fin": {"rot": (-14 * fall, 0, 0)}, "extra": {"scale": 1 - off}}

    @m.anim("spawn", 1.0, loop=False)
    def spawn(t):
        k = smooth(0, 0.8, t)
        return {"body": {"loc": (0, 0, 0.9 * (1 - k)), "rot": (0, 0, 360 * k), "scale": keys(t, (0, 0.0), (0.6, 1.1), (1, 1.0))}, "pod_l": {}, "pod_r": {}, "thruster": {"scale": (1, 1, 1.8 - 0.8 * k)}, "fin": {}, "extra": {}}
    return m


def fin(m, edge, ridge, back, bone="fin", mat="gold", inlay=None, **kw):
    """Cut blade in the middle plane, the same on both sides. The lines hold (y, z); ridge also x."""
    m.plate([(0, y, z) for y, z in edge], [(x, y, z) for x, y, z in ridge], [(0, y, z) for y, z in back], mat, bone, mir=True, cut=True, out=(1, 0, 0.1), inlay=inlay, **{"thick": 0.03, "rim": 0.1, "sunk": 0.2, **kw})


def tail_blades(m):
    m.add(leaf([(0.42, 0.24, 0.74), (0.5, 0.44, 0.74), (0.56, 0.78, 0.64)], [(0.45, 0.24, 0.69), (0.53, 0.42, 0.67), (0.56, 0.78, 0.64)], [(0.42, 0.24, 0.62), (0.5, 0.42, 0.6), (0.56, 0.78, 0.64)], out=(1, 0, 0), thick=0.02, sunk=0), E, "pod_l", mir=True)
    m.plate([(0.26, 0.1, 0.96), (0.42, 0.3, 1.0), (0.62, 0.66, 0.94)], [(0.33, 0.06, 0.98), (0.52, 0.28, 1.0), (0.62, 0.66, 0.94)], [(0.42, 0.04, 0.9), (0.6, 0.28, 0.9), (0.62, 0.66, 0.94)], "gold", "body", mir=True, thick=0.03, out=(0.3, 0, 1))


def core():
    m = chassis("runner_core")
    pods(m)
    tail_blades(m)
    # shark fin of two cut blades with a glowing seam between them
    fin(m, [(-0.2, 0.98), (-0.08, 1.26), (0.2, 1.56), (0.78, 1.86)], [(0.13, 0.08, 0.98), (0.12, 0.16, 1.24), (0.07, 0.38, 1.5), (0, 0.78, 1.86)], [(0.42, 0.96), (0.46, 1.16), (0.58, 1.38), (0.78, 1.86)], thick=0.06)
    fin(m, [(0.3, 0.9), (0.38, 1.1), (0.7, 1.3)], [(0.05, 0.42, 0.9), (0.04, 0.5, 1.06), (0, 0.7, 1.3)], [(0.54, 0.9), (0.58, 1.02), (0.7, 1.3)], mat="gold_dark")
    m.add(sweep([(0, -0.24, 0.98, 0.06, 0.05), (0, -0.115, 1.27, 0.055, 0.05), (0, 0.14, 1.545, 0.04, 0.04), (0, 0.44, 1.71, 0.004, 0.006)], 9), E, "fin")
    m.plate([(0.09, -0.12, 1.0), (0.1, 0.04, 1.16), (0.06, 0.36, 1.34)], [(0.15, 0.0, 1.0), (0.14, 0.12, 1.12), (0.06, 0.36, 1.34)], [(0.13, 0.2, 0.98), (0.12, 0.26, 1.1), (0.06, 0.36, 1.34)], "gold", "fin", mir=True, cut=True, thick=0.03, out=(1, 0, 0.2))
    return animate(m)


def arc():
    m = chassis("runner_arc")
    shoulder(m, 0.33)
    m.add(gem(0.15, 0.12, 0.1, 8), "tech", "pod_l", loc=(0.4, 0.04, 0.68), rot=(0, 90, 0), mir=True, bevel=0.012)
    m.add(ring(0.12, 0.03, 0.03, 8, z=0.0), E, "pod_l", loc=(0.45, 0.04, 0.68), rot=(0, 90, 0), mir=True)
    # two broad horns that nearly close over the hull, claws at the sides
    m.crescent("fin", (0.14, 0.12, 0.92), (0.46, 0.1, 1.3), (0.1, 0.02, 1.74), 0.24, thick=0.08, inner=0.6, span=(0.25, 0.85))
    m.crescent("pod_l", (0.42, 0.06, 1.12), (0.68, -0.02, 0.7), (0.34, -0.2, 0.2), 0.24, thick=0.08, face=(0.35, 1, 0), inner=0.68)
    m.add(leaf([(0.56, 0.16, 0.78), (0.7, 0.26, 0.56), (0.6, 0.34, 0.22)], [(0.6, 0.14, 0.76), (0.77, 0.24, 0.54), (0.6, 0.34, 0.22)], [(0.6, 0.22, 0.78), (0.76, 0.32, 0.54), (0.6, 0.34, 0.22)], out=(1, 0, 0), thick=0.015, sunk=0), E, "pod_l", mir=True)
    fin(m, [(-0.2, 1.0), (-0.1, 1.16), (0.24, 1.3)], [(0.07, 0.0, 1.0), (0.05, 0.06, 1.12), (0, 0.24, 1.3)], [(0.26, 0.98), (0.26, 1.08), (0.24, 1.3)])
    return animate(m)


def shield():
    m = chassis("runner_shield")
    pods(m, 0.2)
    fin(m, [(-0.18, 0.98), (-0.12, 1.24), (0.02, 1.62)], [(0.11, 0.04, 0.98), (0.1, 0.08, 1.24), (0, 0.02, 1.62)], [(0.32, 0.96), (0.34, 1.16), (0.02, 1.62)], thick=0.05)
    # star-shaped side claws and a crystal thorn on each pod
    m.crescent("body", (0.34, 0.0, 1.12), (0.68, 0.02, 1.02), (0.78, 0.0, 0.66), 0.17, thick=0.06, inlay=None)
    m.plate([(0.42, -0.06, 1.0), (0.42, -0.04, 1.14), (0.5, 0.0, 1.32)], [(0.48, -0.08, 0.98), (0.48, -0.05, 1.12), (0.5, 0.0, 1.32)], [(0.56, 0.0, 0.98), (0.54, 0.02, 1.12), (0.5, 0.0, 1.32)], "gold", "body", mir=True, cut=True, out=(0, -1, 0))
    m.add(gem(0.085, 0.34, 0.06, 4), E, "pod_l", loc=(0.5, 0.0, 0.66), rot=(0, 104, -14), mir=True)
    # two cracked crystal shields over the hull
    at = dict(loc=(0, 0.1, 1.0), rot=(90, 0, 0))
    for a0, a1 in ((22, 72), (108, 158)):
        m.add(ring(0.74, 0.24, 0.045, 12, a0, a1), E, "extra", **at)
        m.add(ring(0.855, 0.02, 0.06, 12, a0, a1), "energy_core", "extra", **at)
        for a, b, c in ((0.25, 0.1, 0.5), (0.65, 0.45, 0.85)):
            q = [math.radians(a0 + (a1 - a0) * k) for k in (a, b, c)]
            m.add(sweep([(math.cos(q[1]) * 0.63, 0.1, 1.0 + math.sin(q[1]) * 0.63, 0.01, 0.055), (math.cos(q[0]) * 0.75, 0.1, 1.0 + math.sin(q[0]) * 0.75, 0.016, 0.055), (math.cos(q[2]) * 0.84, 0.1, 1.0 + math.sin(q[2]) * 0.84, 0.01, 0.055)], 4), "energy_core", "extra")
    return animate(m, lambda t: {"rot": (0, 7 * sin(t), 0), "loc": (0, 0, 0.03 * sin(t, 1, 0.3)), "scale": 1 + 0.03 * sin(t, 2)})


def orbit():
    m = chassis("runner_orbit")
    pods(m, 0.19, 0.33)
    fin(m, [(-0.1, 1.0), (0.12, 1.16), (0.46, 1.24)], [(0.07, 0.12, 1.0), (0.05, 0.22, 1.1), (0, 0.46, 1.24)], [(0.32, 0.98), (0.36, 1.06), (0.46, 1.24)], mat="gold_dark")
    # floating mast: pointed below, hooked above, lamp in the hook
    fin(m, [(0.04, 1.14), (-0.1, 1.34), (-0.08, 1.62), (-0.2, 1.78), (-0.44, 1.8)], [(0, 0.04, 1.14), (0.11, 0.03, 1.36), (0.1, 0.06, 1.64), (0.09, -0.12, 1.86), (0.06, -0.44, 1.84)], [(0.04, 1.14), (0.16, 1.36), (0.18, 1.7), (-0.06, 1.95), (-0.44, 1.9)], thick=0.05)
    m.add(gem(0.045, 0.1, 0.1, 6, squash=0.7), E, "fin", loc=(0, -0.1, 1.46))
    m.add(box(0.1, 0.06, 0.1), E, "fin", loc=(0, -0.46, 1.79), bevel=0)
    # ring with golden horns
    at = dict(loc=(0, 0.04, 1.08), rot=(-20, 10, 0))
    m.add(ring(0.66, 0.028, 0.034, 56), E, "extra", **at)
    m.add(ring(0.655, 0.01, 0.04, 56), "energy_core", "extra", **at)
    for a in (-60, 60, 180):
        pts = []
        for k, w in ((0, 0.13), (0.12, 0.15), (0.4, 0.12), (0.75, 0.07), (1, 0.006)):
            q = math.radians(a + 74 * k)
            pts.append((math.cos(q) * 0.67, math.sin(q) * 0.67, 0.0, w, w * 0.8))
        m.add(sweep(pts, 12, up=(0, 0, 1)), "gold", "extra", bevel=0, **at)
        q = math.radians(a - 3)
        v, f = box(0.12, 0.07, 0.09)
        m.add(([(x + 0.67, y, z - 0.045) for x, y, z in v], f), "tech_light", "extra", bevel=0.01, loc=at["loc"], rot=(-20 * math.cos(q) + 10 * math.sin(q), 10 * math.cos(q) + 20 * math.sin(q), math.degrees(q)))
    return animate(m, lambda t: {"rot": (0, 0, 120 * t)})


def spire():
    m = chassis("runner_spire")
    shoulder(m, 0.34)
    # needle: cut blade with a glowing groove, standing in a collar
    for y in (-1, 1):
        m.plate([(0.0, y * 0.05 + 0.04, 1.02), (0.02, y * 0.12 + 0.04, 1.24), (0.018, y * 0.07 + 0.04, 1.6), (0, 0.04, 2.1)], [(0.06, y * 0.09 + 0.04, 1.02), (0.12, y * 0.14 + 0.04, 1.24), (0.075, y * 0.08 + 0.04, 1.6), (0, 0.04, 2.1)], [(0.05, 0.04, 1.02), (0.22, 0.04, 1.24), (0.13, 0.04, 1.6), (0, 0.04, 2.1)], "gold", "fin", mir=True, cut=True, thick=0.04, out=(0.3, y, 0))
        m.add(gem(0.05, 0.2, 0.16, 4, squash=0.6), E, "fin", loc=(0, 0.04 + y * 0.125, 1.24))
    m.add(sweep([(0, 0.04, 1.1, 0.035, 0.2), (0, 0.04, 1.5, 0.035, 0.18), (0, 0.04, 2.06, 0.004, 0.006)], 6), E, "fin")
    m.crescent("fin", (0.08, 0.02, 0.98), (0.26, 0.02, 1.08), (0.32, 0.02, 1.32), 0.12, thick=0.06, inlay=None)
    # wings: dark joint, blue seam, great claw
    m.add(lathe([(0, 0), (0.13, 0), (0.15, 0.04), (0.12, 0.08), (0.12, 0.14), (0, 0.14)], 8), "tech", "pod_l", loc=(0.36, 0.03, 0.68), rot=(0, 90, 0), mir=True, bevel=0.012)
    m.crescent("pod_l", (0.4, 0.0, 1.08), (0.54, -0.02, 0.7), (0.4, -0.04, 0.3), 0.13, thick=0.06, inlay=None, mat="gold_dark")
    m.crescent("pod_l", (0.5, 0.0, 1.22), (0.8, -0.03, 0.74), (0.5, -0.08, 0.1), 0.26, thick=0.1, inlay=None)
    m.add(sweep([(0.56, -0.02, 0.98, 0.03, 0.05), (0.635, -0.03, 0.72, 0.05, 0.08), (0.55, -0.05, 0.42, 0.01, 0.02)], 8), E, "pod_l", mir=True)
    m.plate([(0.68, -0.1, 0.84), (0.8, -0.1, 0.8), (1.0, -0.03, 0.72)], [(0.7, -0.15, 0.74), (0.82, -0.12, 0.72), (1.0, -0.03, 0.72)], [(0.68, -0.1, 0.62), (0.8, -0.1, 0.64), (1.0, -0.03, 0.72)], "gold", "pod_l", mir=True, cut=True, thick=0.04, out=(0, -1, 0))
    for a in (0, 180):
        m.add(ring(0.34, 0.028, 0.03, 14, a + 25, a + 155), E, "extra", loc=(0, 0.05, 1.5))
    return animate(m, lambda t: {"rot": (0, 0, 180 * t), "loc": (0, 0, 0.06 * sin(t))})


ALL = [core, arc, shield, orbit, spire]
