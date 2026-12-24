"""The five Runner drones (Core, Arc, Shield, Orbit, Spire). They hover: the root bone is on the ground."""
import math

from kit import Model, box, gem, keys, lathe, prism, pulse, ring, sin, smooth, sweep


def chassis(name):
    m = Model(name, ground=False)
    m.bone("body", (0, 0, 0.62))
    m.bone("pod_l", (0.3, 0.06, 0.62), "body", mir=True)
    m.bone("fin", (0, 0.05, 0.78), "body")
    m.bone("thruster", (0, 0.03, 0.42), "body")
    m.bone("extra", (0, 0.05, 0.75), "body")
    B = "body"
    # hull and eye (looks along -Y)
    m.add(sweep([(0, -0.27, 0.58, 0.36, 0.36), (0, -0.08, 0.62, 0.46, 0.44), (0, 0.16, 0.66, 0.4, 0.36), (0, 0.38, 0.72, 0.16, 0.14)], 8, sides=8, up=(0, 0, 1), phase=0.5), "tech", B, bevel=0)
    for x, z in ((0.13, 0.5), (0.17, 0.56), (0.19, 0.63)):
        m.add(sweep([(x, -0.2, z, 0.035, 0.035), (x + 0.07, 0.0, z + 0.01, 0.035, 0.035), (x + 0.02, 0.24, z + 0.05, 0.035, 0.035)], 6, sides=8, up=(0, 0, 1)), "tech_light", B, mir=True, bevel=0)
    eye = dict(loc=(0, -0.24, 0.57), rot=(90, 0, 0))
    m.add(lathe([(0.15, 0), (0.2, -0.02), (0.222, 0.05), (0.21, 0.12), (0.17, 0.15), (0.15, 0.12), (0.15, 0)], 24), "tech_light", B, bevel=0.006, **eye)
    for q in range(4):
        m.add(lathe([(0.19, 0.02), (0.238, 0.03), (0.234, 0.12), (0.2, 0.158), (0.178, 0.155), (0.19, 0.02)], 8, q * 90 + 14, q * 90 + 76), "gold", B, bevel=0.007, **eye)
    m.add(lathe([(0, 0.04), (0.16, 0.04), (0.16, 0.1), (0.148, 0.115), (0.145, 0.07), (0, 0.06)], 24), "tech", B, bevel=0, **eye)
    m.add(ring(0.128, 0.022, 0.03, 24, z=0.1), "energy", B, **eye)
    for q in range(8):
        m.add(ring(0.103, 0.012, 0.03, 4, q * 45 + 6, q * 45 + 39, z=0.095), "energy", B, **eye)
    m.add(lathe([(0, 0.08), (0.088, 0.085), (0.08, 0.115), (0.055, 0.14), (0.028, 0.152), (0, 0.156)], 20), "energy_core", B, **eye)
    # hood: centre keel over two swept brow shells, cheek blades and chin fangs
    m.add(sweep([(0, -0.42, 0.75, 0.09, 0.03), (0, -0.28, 0.84, 0.2, 0.1), (0, -0.04, 0.9, 0.3, 0.14), (0, 0.24, 0.88, 0.28, 0.14), (0, 0.5, 0.8, 0.03, 0.03)], 10, sides=6, up=(0, 0, 1)), "gold", B, bevel=0)
    m.add(sweep([(0.05, -0.41, 0.78, 0.05, 0.05), (0.18, -0.3, 0.79, 0.12, 0.09), (0.25, -0.06, 0.8, 0.15, 0.1), (0.2, 0.2, 0.8, 0.13, 0.08), (0.1, 0.42, 0.78, 0.01, 0.01)], 10, up=(0, 0, 1)), "gold", B, mir=True, bevel=0)
    m.add(sweep([(0.19, -0.36, 0.72, 0.03, 0.04), (0.25, -0.26, 0.63, 0.07, 0.1), (0.23, -0.18, 0.48, 0.08, 0.13), (0.13, -0.24, 0.32, 0.05, 0.09), (0.05, -0.3, 0.24, 0.006, 0.01)], 10, up=(0, -1, 0)), "gold", B, mir=True, bevel=0)
    m.add(sweep([(0.2, -0.06, 0.52, 0.06, 0.2), (0.15, -0.02, 0.4, 0.07, 0.18), (0.05, -0.06, 0.26, 0.01, 0.02)], 7), "gold_dark", B, mir=True, bevel=0)
    m.add(prism([(-0.12, 0.41), (0, 0.35), (0.12, 0.41), (0.075, 0.25), (0, 0.13), (-0.075, 0.25)], 0.07), "gold", B, loc=(0, -0.25, 0), rot=(-20, 0, 0), bevel=0.014, pivot=True)
    m.add(gem(0.022, 0.05, 0.05, 4), "energy", B, loc=(0, -0.3, 0.3), rot=(-20, 0, 0))
    m.add(gem(0.03, 0.06, 0.08, 4, squash=0.7), "energy", B, loc=(0, -0.33, 0.87), rot=(62, 0, 0))
    # rear: exhaust grille
    for i in range(4):
        m.add(ring(0.15 - 0.025 * i, 0.02, 0.03, 18), "tech_light" if i % 2 else "gold_dark", B, loc=(0, 0.26 + 0.045 * i, 0.68 + 0.015 * i), rot=(80, 0, 0), bevel=0)
    # thruster: collar, vanes, crystal
    m.add(lathe([(0, 0.47), (0.11, 0.47), (0.15, 0.43), (0.15, 0.39), (0.1, 0.35), (0.085, 0.36), (0, 0.38)], 20), "tech_light", B, loc=(0, 0.03, 0), bevel=0.005)
    m.add(ring(0.15, 0.025, 0.022, 20, z=0.41), "gold", B, loc=(0, 0.03, 0), bevel=0)
    for q in range(4):
        a = math.radians(45 + 90 * q)
        c, s = math.cos(a), math.sin(a)
        m.add(sweep([(c * 0.13, s * 0.13 + 0.03, 0.42, 0.05, 0.05), (c * 0.14, s * 0.14 + 0.03, 0.3, 0.045, 0.05), (c * 0.07, s * 0.07 + 0.03, 0.17, 0.006, 0.006)], 6, up=(c, s, 0)), "gold", B, bevel=0)
    m.add(gem(0.125, 0.06, 0.43, 6, squash=0.8), "energy", "thruster", loc=(0, 0.03, 0.37), rot=(0, 0, 45))
    m.add(gem(0.045, 0.04, 0.47, 6), "energy_core", "thruster", loc=(0, 0.03, 0.36))
    return m


def pods(m, r=0.19, x=0.3):
    P = "pod_l"
    m.add(sweep([(0.1, 0.1, 0.78, 0.14, 0.07), (0.24, 0.1, 0.86, 0.17, 0.08), (x + 0.07, 0.08, 0.81, 0.16, 0.07), (x + 0.15, 0.1, 0.68, 0.02, 0.02)], 9, up=(0, 0, 1)), "gold", "body", mir=True, bevel=0)
    m.add(lathe([(0, 0), (0.09, 0), (0.1, 0.03), (0.08, 0.05), (0.1, 0.07), (0.09, 0.12), (0, 0.12)], 16), "tech_light", "body", loc=(x - 0.14, 0.06, 0.62), rot=(0, 90, 0), mir=True, bevel=0)
    at = dict(loc=(x, 0.06, 0.62), rot=(0, 90, -8), mir=True, scale=r / 0.19)
    m.add(lathe([(0.12, 0), (0.17, -0.025), (0.198, 0.02), (0.2, 0.1), (0.17, 0.14), (0.14, 0.13), (0.12, 0)], 24), "gold_dark", P, bevel=0.005, **at)
    for q in range(3):
        m.add(lathe([(0.17, -0.02), (0.216, 0.015), (0.216, 0.11), (0.172, 0.168), (0.152, 0.155), (0.17, -0.02)], 10, q * 120 + 8, q * 120 + 112), "gold", P, bevel=0.007, **at)
    m.add(lathe([(0.05, 0.02), (0.14, 0.02), (0.14, 0.14), (0.128, 0.145), (0.12, 0.09), (0.085, 0.06), (0.05, 0.05), (0.05, 0.02)], 24), "tech", P, bevel=0, **at)
    m.add(ring(0.113, 0.02, 0.035, 24, z=0.128), "energy", P, **at)
    m.add(ring(0.072, 0.012, 0.03, 20, z=0.075), "energy", P, **at)
    for q in range(6):
        a = math.radians(60 * q)
        m.add(sweep([(math.cos(a) * 0.045, math.sin(a) * 0.045, 0.06, 0.02, 0.02), (math.cos(a) * 0.12, math.sin(a) * 0.12, 0.1, 0.016, 0.02)], 3, sides=6, up=(0, 0, 1)), "tech_light", P, bevel=0, **at)


def animate(m, extra=None):
    """extra(t): pose of the variant's own moving part for looping animations."""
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
        return {"body": {"loc": (0, 0, -0.34 * fall + bounce), "rot": (30 * fall, 62 * fall, 70 * smooth(0.05, 0.6, t))}, "thruster": {"scale": 1 - off},
                "pod_l": {"loc": (0.1 * fall, 0, -0.04 * fall), "rot": (50 * fall, 0, 0)}, "pod_r": {"loc": (-0.05 * fall, 0, 0), "rot": (-30 * fall, 0, 0)},
                "fin": {"rot": (-14 * fall, 0, 0)}, "extra": {"scale": 1 - off}}

    @m.anim("spawn", 1.0, loop=False)
    def spawn(t):
        k = smooth(0, 0.8, t)
        return {"body": {"loc": (0, 0, 0.9 * (1 - k)), "rot": (0, 0, 360 * k), "scale": keys(t, (0, 0.0), (0.6, 1.1), (1, 1.0))}, "pod_l": {}, "pod_r": {}, "thruster": {"scale": (1, 1, 1.8 - 0.8 * k)}, "fin": {}, "extra": {}}
    return m


def side_fins(m):
    m.add(sweep([(0.13, 0.02, 0.82, 0.05, 0.16), (0.19, 0.08, 0.98, 0.04, 0.13), (0.17, 0.22, 1.12, 0.008, 0.01)], 6, up=(0, 1, 0)), "gold", "fin", mir=True, bevel=0.012)


def tail_blades(m):
    m.add(sweep([(0.4, 0.2, 0.62, 0.03, 0.1), (0.44, 0.4, 0.63, 0.025, 0.07), (0.44, 0.6, 0.6, 0.004, 0.004)], 5, up=(0, 0, 1)), "energy", "pod_l", mir=True)
    m.add(sweep([(0.3, 0.0, 0.84, 0.1, 0.05), (0.4, 0.2, 0.88, 0.1, 0.05), (0.38, 0.44, 0.84, 0.07, 0.04), (0.3, 0.6, 0.74, 0.01, 0.01)], 8, up=(0, 0, 1)), "gold", "body", mir=True, bevel=0.014)


def core():
    m = chassis("runner_core")
    pods(m)
    tail_blades(m)
    side_fins(m)
    # shark fin: ridged blade, darker shell around its foot, light strip on the leading edge
    m.add(sweep([(0, 0.13, 0.82, 0.2, 0.52), (0, 0.18, 0.98, 0.15, 0.46), (0, 0.28, 1.16, 0.1, 0.36), (0, 0.44, 1.32, 0.06, 0.22), (0, 0.72, 1.46, 0.006, 0.02)], 12), "gold", "fin", bevel=0)
    m.add(sweep([(0.05, 0.02, 0.86, 0.07, 0.2), (0.075, 0.12, 1.02, 0.05, 0.2), (0.05, 0.3, 1.18, 0.006, 0.02)], 8), "gold", "fin", mir=True, bevel=0)
    m.add(sweep([(0, -0.15, 0.88, 0.05, 0.05), (0, -0.055, 1.02, 0.055, 0.06), (0, 0.1, 1.2, 0.045, 0.05), (0, 0.34, 1.37, 0.006, 0.01)], 10), "energy", "fin")
    m.add(sweep([(0.07, 0.3, 0.9, 0.1, 0.18), (0.09, 0.4, 0.98, 0.06, 0.14), (0.07, 0.62, 1.08, 0.006, 0.01)], 7), "gold_dark", "fin", mir=True, bevel=0)
    return animate(m)


def arc():
    m = chassis("runner_arc")
    pods(m, 0.15, 0.27)
    side_fins(m)
    # two open arcs over the hull, swept blades at the sides
    m.add(sweep([(0.1, 0.1, 0.84, 0.13, 0.15), (0.28, 0.14, 1.0, 0.12, 0.14), (0.33, 0.12, 1.24, 0.1, 0.12), (0.2, 0.06, 1.42, 0.07, 0.08), (0.05, 0.02, 1.47, 0.008, 0.008)], 12), "gold", "fin", mir=True, bevel=0.016)
    m.add(sweep([(0.2, 0.05, 1.04, 0.04, 0.07), (0.255, 0.05, 1.2, 0.04, 0.07), (0.19, 0.0, 1.34, 0.008, 0.01)], 7), "energy", "fin", mir=True)
    m.add(sweep([(0.38, -0.06, 0.78, 0.12, 0.05), (0.5, 0.06, 0.66, 0.13, 0.05), (0.52, 0.14, 0.46, 0.09, 0.04), (0.42, 0.14, 0.28, 0.008, 0.008)], 9, up=(1, 0, 0.3)), "gold", "pod_l", mir=True, bevel=0.012)
    m.add(sweep([(0.46, 0.18, 0.66, 0.08, 0.03), (0.52, 0.32, 0.52, 0.07, 0.025), (0.46, 0.4, 0.34, 0.006, 0.006)], 6, up=(1, 0, 0.3)), "energy", "pod_l", mir=True)
    m.add(prism([(-0.14, 0.86), (0.0, 1.06), (0.2, 1.02), (0.36, 0.88)], 0.12, axis="x"), "gold", "fin", bevel=0.025)
    return animate(m)


def shield():
    m = chassis("runner_shield")
    pods(m, 0.17)
    side_fins(m)
    m.add(prism([(-0.12, 0.84), (-0.04, 1.08), (0.1, 1.34), (0.2, 1.4), (0.28, 1.1), (0.36, 0.86)], 0.2, axis="x"), "gold", "fin", bevel=0.045)
    m.add(prism([(-0.13, 0.9), (-0.06, 1.08), (0.04, 1.24), (0.0, 1.0)], 0.07, axis="x"), "energy", "fin", loc=(0, -0.02, 0))
    m.add(sweep([(0.42, 0.0, 0.8, 0.12, 0.08), (0.56, 0.02, 0.92, 0.1, 0.07), (0.6, 0.04, 1.06, 0.01, 0.01)], 6), "gold", "body", mir=True, bevel=0.014)
    m.add(sweep([(0.42, 0.02, 0.56, 0.12, 0.09), (0.58, -0.02, 0.5, 0.08, 0.06), (0.7, -0.06, 0.4, 0.006, 0.006)], 5, up=(0, 1, 0)), "energy", "pod_l", mir=True)
    at = dict(loc=(0, 0.12, 0.92), rot=(90, 0, 0))
    for a0, a1 in ((14, 42), (46, 76), (104, 134), (138, 166)):
        m.add(ring(0.62, 0.1, 0.03, 5, a0, a1), "energy", "extra", **at)
        m.add(ring(0.555, 0.025, 0.055, 5, a0 + 1, a1 - 1), "gold", "extra", bevel=0.006, **at)
    return animate(m, lambda t: {"rot": (0, 7 * sin(t), 0), "loc": (0, 0, 0.03 * sin(t, 1, 0.3)), "scale": 1 + 0.03 * sin(t, 2)})


def orbit():
    m = chassis("runner_orbit")
    pods(m, 0.16, 0.28)
    side_fins(m)
    # hook-shaped mast
    m.add(sweep([(0, 0.14, 0.84, 0.13, 0.2), (0, 0.12, 1.06, 0.11, 0.17), (0, 0.04, 1.28, 0.1, 0.13), (0, -0.12, 1.4, 0.09, 0.1), (0, -0.28, 1.36, 0.02, 0.02)], 11, up=(1, 0, 0)), "gold", "fin", bevel=0.018)
    m.add(gem(0.05, 0.1, 0.1, 4), "energy", "fin", loc=(0, -0.05, 1.18))
    at = dict(loc=(0, 0.04, 0.94), rot=(-10, 6, 0))
    m.add(ring(0.6, 0.03, 0.03, 40), "energy", "extra", **at)
    for a in (20, 140, 260):
        m.add(lathe([(0.56, -0.05), (0.66, -0.035), (0.68, 0), (0.66, 0.035), (0.56, 0.05), (0.56, -0.05)], 8, a, a + 62), "gold", "extra", bevel=0.01, **at)
        m.add(box(0.05, 0.09, 0.1), "tech", "extra", loc=(0.61 * math.cos(math.radians(a + 31)), 0.04 + 0.61 * math.sin(math.radians(a + 31)), 0.89), rot=(0, 0, a + 31), bevel=0.01)
    return animate(m, lambda t: {"rot": (0, 0, 120 * t)})


def spire():
    m = chassis("runner_spire")
    m.add(sweep([(0, 0.06, 0.8, 0.3, 0.3), (0, 0.06, 1.0, 0.2, 0.22), (0, 0.05, 1.3, 0.12, 0.14), (0, 0.04, 1.75, 0.008, 0.008)], 8), "gold", "fin", bevel=0.024)
    m.add(sweep([(0, -0.07, 0.94, 0.06, 0.05), (0, -0.05, 1.16, 0.06, 0.06), (0, 0.0, 1.46, 0.008, 0.01)], 6), "energy", "fin")
    m.add(sweep([(0.12, 0.05, 0.86, 0.1, 0.13), (0.22, 0.05, 1.02, 0.08, 0.1), (0.2, 0.05, 1.24, 0.008, 0.008)], 6), "gold", "fin", mir=True, bevel=0.014)
    # shell wings that end in claws
    m.add(sweep([(0.14, 0.04, 0.78, 0.18, 0.2), (0.36, 0.02, 0.86, 0.18, 0.2), (0.56, 0.0, 0.74, 0.15, 0.16), (0.6, -0.04, 0.54, 0.1, 0.1), (0.5, -0.08, 0.36, 0.008, 0.008)], 12), "gold", "pod_l", mir=True, bevel=0.02)
    m.add(sweep([(0.24, 0.0, 0.62, 0.1, 0.14), (0.38, -0.02, 0.62, 0.1, 0.12), (0.42, -0.05, 0.46, 0.07, 0.07), (0.34, -0.07, 0.32, 0.006, 0.006)], 9), "gold_dark", "pod_l", mir=True, bevel=0.014)
    m.add(sweep([(0.4, -0.11, 0.8, 0.05, 0.04), (0.53, -0.12, 0.68, 0.05, 0.04), (0.555, -0.12, 0.52, 0.01, 0.01)], 7), "energy", "pod_l", mir=True)
    for a in (0, 180):
        m.add(ring(0.3, 0.03, 0.03, 12, a + 25, a + 155), "energy", "extra", loc=(0, 0.05, 1.22))
    return animate(m, lambda t: {"rot": (0, 0, 180 * t), "loc": (0, 0, 0.06 * sin(t))})


ALL = [core, arc, shield, orbit, spire]
