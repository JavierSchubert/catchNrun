"""The five Hunters (Guardian, Specter, Archon, Phaseblade, Conduit) on one humanoid skeleton."""
import math

from kit import Model, box, gem, keys, lathe, prism, pulse, ring, rock, sin, smooth, sweep

E = "energy"


def body(name, slim=1.0, heavy=1.0):
    """Shared skeleton and base armour. slim scales limb width, heavy the leg armour."""
    m = Model(name, ground=True)
    m.bone("hips", (0, 0, 1.24))
    m.bone("spine", (0, 0.02, 1.4), "hips")
    m.bone("chest", (0, 0.02, 1.62), "spine")
    m.bone("head", (0, 0, 1.96), "chest")
    m.bone("arm_l", (0.42, 0.02, 1.86), "chest", mir=True)
    m.bone("fore_l", (0.52, 0.04, 1.5), "arm_l", mir=True)
    m.bone("blade_l", (0.66, -0.06, 1.24), "fore_l", mir=True)
    m.bone("leg_l", (0.2, 0, 1.2), "hips", mir=True)
    m.bone("shin_l", (0.27, -0.03, 0.8), "leg_l", mir=True)
    m.bone("foot_l", (0.29, 0.03, 0.2), "shin_l", mir=True)
    m.bone("extra", (0, 0.05, 2.2), "chest")
    s = slim
    # --- torso: dark muscle core with ribs of cable, golden rib cage, breast plates ---
    m.add(sweep([(0, 0.04, 1.2, 0.3 * s, 0.24), (0, 0.04, 1.38, 0.23 * s, 0.2), (0, 0.03, 1.6, 0.34 * s, 0.28), (0, 0.03, 1.86, 0.46 * s, 0.32), (0, 0.02, 2.0, 0.2, 0.2)], 9, sides=8, phase=0.5), "tech", "spine", bevel=0)
    for i in range(5):
        z = 1.3 + 0.055 * i
        m.add(ring(0.105 * s + 0.004 * i, 0.03, 0.028, 20, z=0), "tech_light", "spine", loc=(0, 0.035, z), scale=(1.12, 1, 1), bevel=0)
    for x in (0.045, 0.085):
        m.add(sweep([(x, -0.06, 1.28, 0.03, 0.03), (x * 1.3, -0.1, 1.42, 0.03, 0.03), (x * 1.7, -0.1, 1.62, 0.03, 0.03)], 5, sides=8), "tech_light", "spine", mir=True, bevel=0)
    for i, (z, w) in enumerate(((1.47, 0.19), (1.56, 0.235), (1.655, 0.285))):
        m.add(sweep([(0.015, -0.175 - 0.012 * i, z - 0.05, 0.075, 0.05), (w * 0.62 * s, -0.155, z - 0.005, 0.085, 0.05), (w * s, 0.0, z + 0.06, 0.07, 0.05), (w * 0.7 * s, 0.15, z + 0.1, 0.012, 0.012)], 8, up=(0, -1, 0.3)), "gold", "chest", mir=True, bevel=0)
    # breast plates: two layers
    plate = [(0.02, 1.7), (0.13, 1.645), (0.31 * s, 1.72), (0.4 * s, 1.9), (0.3 * s, 1.99), (0.12, 1.93)]
    m.add(prism(plate, 0.1), "gold_dark", "chest", loc=(0, -0.135, 0), rot=(-10, 0, 8), mir=True, bevel=0.02, pivot=True)
    plate = [(0.05, 1.75), (0.14, 1.7), (0.27 * s, 1.765), (0.33 * s, 1.88), (0.25 * s, 1.95), (0.12, 1.9)]
    m.add(prism(plate, 0.09, top=1.0), "gold", "chest", loc=(0, -0.185, 0), rot=(-10, 0, 12), mir=True, bevel=0.018, pivot=True)
    m.add(prism([(-0.3 * s, 1.7), (0.3 * s, 1.7), (0.36 * s, 1.94), (0, 2.04), (-0.36 * s, 1.94)], 0.12), "gold_dark", "chest", loc=(0, 0.17, 0), bevel=0.02)
    # spine: vertebrae with crystals and swept back plates
    for i, z in enumerate((1.36, 1.48, 1.6, 1.72, 1.84)):
        b = "chest" if z > 1.5 else "spine"
        y = 0.24 if z > 1.6 else 0.175
        m.add(prism([(-0.075, z - 0.05), (0, z - 0.075), (0.075, z - 0.05), (0.055, z + 0.035), (0, z + 0.06), (-0.055, z + 0.035)], 0.07), "gold", b, loc=(0, y - 0.01, 0), bevel=0.012)
        m.add(gem(0.026, 0.045, 0.05, 4, squash=0.8), E, b, loc=(0, y + 0.03, z))
    for z, w in ((1.66, 0.2), (1.8, 0.27)):
        m.add(sweep([(0.05, 0.25, z, 0.09, 0.05), (w * 0.7, 0.25, z + 0.07, 0.09, 0.05), (w * 1.15, 0.19, z + 0.2, 0.008, 0.008)], 6, up=(0, 1, 0)), "gold", "chest", mir=True, bevel=0)
    diamond(m, "chest", 1.78, 0.135, -0.27)
    jewel(m, "chest", (0, -0.235, 1.545), 0.05, 0.085)
    m.add(prism([(-0.085, 1.5), (0, 1.455), (0.085, 1.5), (0.06, 1.4), (0, 1.3), (-0.06, 1.4)], 0.08), "gold", "spine", loc=(0, -0.13, 0), bevel=0.012)
    m.add(sweep([(0.05, -0.12, 1.44, 0.05, 0.04), (0.13 * s, -0.09, 1.38, 0.055, 0.04), (0.19 * s, 0.0, 1.42, 0.01, 0.01)], 5, up=(0, 1, 0)), "gold", "spine", mir=True, bevel=0)
    # --- hips: layered belt, long centre plate ---
    m.add(prism([(-0.22 * s, 1.36), (-0.08, 1.31), (0, 1.38), (0.08, 1.31), (0.22 * s, 1.36), (0.17 * s, 1.18), (0.07, 1.07), (0, 0.9), (-0.07, 1.07), (-0.17 * s, 1.18)], 0.1), "gold_dark", "hips", loc=(0, -0.12, 0), rot=(-5, 0, 0), bevel=0.018, pivot=True)
    m.add(prism([(-0.1, 1.3), (0, 1.37), (0.1, 1.3), (0.085, 1.12), (0, 0.94), (-0.085, 1.12)], 0.08), "gold", "hips", loc=(0, -0.175, 0), rot=(-5, 0, 0), bevel=0.018, pivot=True)
    diamond(m, "hips", 1.235, 0.08, -0.245)
    m.add(prism([(-0.15 * s, 1.34), (0.15 * s, 1.34), (0.1, 1.08), (0, 0.98), (-0.1, 1.08)], 0.1), "gold_dark", "hips", loc=(0, 0.16, 0), bevel=0.02)
    m.add(sweep([(0.13 * s, -0.13, 1.2, 0.05, 0.12), (0.24 * s, -0.12, 1.3, 0.05, 0.12), (0.31 * s, -0.04, 1.47, 0.008, 0.012)], 6), "gold", "hips", mir=True, bevel=0)
    m.add(sweep([(0.24 * s, 0.0, 1.1, 0.1, 0.26), (0.35 * s, 0.02, 1.24, 0.08, 0.22), (0.36 * s, 0.05, 1.5, 0.008, 0.01)], 7), "gold", "hips", mir=True, bevel=0)
    # --- legs ---
    L, S, F = "leg_l", "shin_l", "foot_l"
    m.add(sweep([(0.19, 0.01, 1.2, 0.22 * s, 0.24), (0.25, 0, 1.0, 0.23 * s, 0.25), (0.27, 0.0, 0.78, 0.15 * s, 0.17)], 6, sides=8, phase=0.5), "tech", L, mir=True, bevel=0)
    for d in (-0.04, 0.0, 0.04):
        m.add(sweep([(0.16 + d * 0.4, -0.09 + abs(d) * 0.4, 1.14, 0.032, 0.032), (0.185 + d, -0.105, 0.98, 0.032, 0.032), (0.24 + d * 0.8, -0.085, 0.82, 0.032, 0.032)], 5, sides=8), "tech_light", L, mir=True, bevel=0)
    m.add(sweep([(0.27, -0.02, 1.26, 0.12 * heavy, 0.16), (0.36, -0.03, 1.1, 0.24 * heavy, 0.27), (0.36, -0.04, 0.95, 0.22 * heavy, 0.24), (0.31, -0.05, 0.84, 0.1, 0.12)], 8, sides=6, phase=0.5), "gold", L, mir=True, bevel=0)
    m.add(sweep([(0.4, 0.05, 0.92, 0.06, 0.16), (0.49 * heavy, 0.05, 1.08, 0.06, 0.16), (0.47 * heavy, 0.07, 1.32, 0.008, 0.012)], 7), "gold", L, mir=True, bevel=0)
    jewel(m, L, (0.37 * (0.5 + heavy / 2), -0.045 - 0.12 * heavy, 1.11), 0.045, 0.085, yaw=18, mir=True)
    m.add(sweep([(0.27, 0.02, 0.8, 0.15 * s, 0.16), (0.28, 0.04, 0.55, 0.18 * s, 0.2), (0.29, 0.03, 0.18, 0.18, 0.19)], 6, sides=8, phase=0.5), "tech", S, mir=True, bevel=0)
    # knee: large cut diamond around a crystal
    kn = -0.12
    m.add(gem(0.2 * heavy, 0.3, 0.33, 4, squash=0.5), "gold_dark", S, loc=(0.29, kn + 0.045, 0.8), mir=True, bevel=0.02)
    m.add(gem(0.165 * heavy, 0.245, 0.27, 4, squash=0.62), "gold", S, loc=(0.29, kn, 0.8), mir=True, bevel=0.016)
    m.add(gem(0.092, 0.145, 0.155, 4, squash=0.4), "tech", S, loc=(0.29, kn - 0.022 - 0.045 * heavy, 0.8), mir=True, bevel=0.008, panel=False)
    m.add(gem(0.075, 0.12, 0.13, 4, squash=0.62), E, S, loc=(0.29, kn - 0.032 - 0.045 * heavy, 0.8), mir=True)
    # boots: flared shin armour, side plates, back spur, ankle collar
    k = heavy
    m.add(sweep([(0.29, -0.03, 0.7, 0.2 * k, 0.2), (0.295, -0.02, 0.5, 0.25 * k, 0.25), (0.3, -0.01, 0.32, 0.29 * k, 0.31), (0.3, -0.02, 0.17, 0.4 * k, 0.42), (0.3, -0.02, 0.09, 0.42 * k, 0.45)], 9, sides=6, phase=0.5), "gold", S, mir=True, bevel=0)
    m.add(sweep([(0.4 * (0.6 + 0.4 * k), 0.02, 0.62, 0.02, 0.05), (0.43 * (0.6 + 0.4 * k), 0.03, 0.46, 0.05, 0.17), (0.45 * (0.6 + 0.4 * k), 0.02, 0.3, 0.05, 0.2), (0.49 * (0.6 + 0.4 * k), 0.02, 0.16, 0.02, 0.1)], 7), "gold_dark", S, mir=True, bevel=0)
    m.add(prism([(0.22, 0.6), (0.29, 0.5), (0.36, 0.6), (0.345, 0.3), (0.29, 0.2), (0.235, 0.3)], 0.05), "gold", S, loc=(0, -0.165 * (0.5 + 0.5 * k), 0), rot=(9, 0, 0), mir=True, bevel=0.012, pivot=True)
    m.add(sweep([(0.29, 0.12, 0.6, 0.12, 0.07), (0.3, 0.2, 0.42, 0.12, 0.07), (0.3, 0.32, 0.3, 0.008, 0.01)], 7), "gold", S, mir=True, bevel=0)
    m.add(gem(0.03, 0.07, 0.07, 4), E, S, loc=(0.295, 0.205, 0.47), mir=True)
    # feet: domed cap with ports, three thick talons with golden knuckles, heel
    m.add(lathe([(0, 0), (0.22, 0), (0.235, 0.05), (0.215, 0.11), (0.15, 0.18), (0.07, 0.215), (0, 0.22)], 16), "gold", F, loc=(0.3, -0.05, 0), scale=(k, 1.2 * k, 1), mir=True, bevel=0)
    m.add(lathe([(0.03, 0), (0.06, 0), (0.06, 0.03), (0.038, 0.036), (0.03, 0)], 16), "gold_dark", F, loc=(0.3, -0.215 * (0.4 + 0.6 * k), 0.13), rot=(58, 0, 0), mir=True, bevel=0)
    m.add(gem(0.036, 0.022, 0.02, 12), E, F, loc=(0.3, -0.222 * (0.4 + 0.6 * k), 0.142), rot=(58, 0, 0), mir=True)
    for dx, dy, r in ((0, -0.3, 0), (0.15, -0.21, 30), (-0.14, -0.21, -30)):
        at = dict(loc=(0.3 + dx * k, dy * (0.6 + 0.4 * k), 0), rot=(0, 0, r), mir=True)
        m.add(sweep([(0, 0.13, 0.075, 0.17, 0.17), (0, 0.02, 0.095, 0.16, 0.17), (0, -0.05, 0.085, 0.13, 0.14)], 5, sides=6, phase=0.5, up=(0, 0, 1)), "gold", F, bevel=0, **at)
        m.add(sweep([(0, 0.0, 0.08, 0.12, 0.13), (0, -0.09, 0.085, 0.105, 0.12), (0, -0.21, 0.014, 0.01, 0.014)], 6, up=(0, 0, 1)), "ceramic", F, bevel=0, **at)
    # --- arms ---
    A, G = "arm_l", "fore_l"
    m.add(sweep([(0.4, 0.02, 1.86, 0.17 * s, 0.18), (0.48, 0.03, 1.68, 0.17 * s, 0.18), (0.52, 0.04, 1.5, 0.12 * s, 0.13)], 6, sides=8, phase=0.5), "tech", A, mir=True, bevel=0)
    m.add(sweep([(0.47, -0.02, 1.84, 0.1, 0.18), (0.55, 0.0, 1.71, 0.12, 0.22), (0.57, 0.02, 1.58, 0.06, 0.12)], 7, sides=6, phase=0.5), "gold", A, mir=True, bevel=0)
    m.add(lathe([(0, -0.05), (0.085, -0.05), (0.1, -0.03), (0.1, 0.03), (0.085, 0.05), (0, 0.05)], 16), "gold_dark", G, loc=(0.52, 0.04, 1.5), rot=(90, 0, 20), scale=(1, 1, 2.0), mir=True, bevel=0.008)
    m.add(lathe([(0, 0), (0.05, 0), (0.04, 0.02), (0, 0.025)], 14), E, G, loc=(0.515, -0.055, 1.5), rot=(90, 0, 20), mir=True)
    m.add(sweep([(0.52, 0.04, 1.5, 0.1, 0.1), (0.6, -0.02, 1.34, 0.12, 0.12), (0.68, -0.08, 1.18, 0.08, 0.08)], 6, sides=8, phase=0.5), "tech", G, mir=True, bevel=0)
    for d in (-0.05, 0.05):
        m.add(sweep([(0.55, 0.0 + d, 1.44, 0.03, 0.03), (0.6, -0.07 + d, 1.3, 0.03, 0.03), (0.68, -0.09 + d * 0.8, 1.19, 0.03, 0.03)], 5, sides=8), "tech_light", G, mir=True, bevel=0)
    # gauntlet: broad shell, elbow blade, outer fin over the back of the hand
    m.add(sweep([(0.55, 0.07, 1.68, 0.02, 0.04), (0.6, 0.03, 1.54, 0.2, 0.22), (0.66, -0.01, 1.4, 0.24, 0.27), (0.71, -0.05, 1.27, 0.17, 0.2), (0.74, -0.08, 1.19, 0.1, 0.12)], 9, sides=6, phase=0.5), "gold", G, mir=True, bevel=0)
    m.add(sweep([(0.68, 0.03, 1.4, 0.07, 0.13), (0.77, 0.05, 1.53, 0.06, 0.12), (0.78, 0.09, 1.74, 0.006, 0.01)], 7), "gold", G, mir=True, bevel=0)
    m.add(sweep([(0.72, 0.02, 1.42, 0.05, 0.14), (0.83, -0.02, 1.27, 0.05, 0.13), (0.86, -0.08, 1.06, 0.006, 0.01)], 7), "gold_dark", G, mir=True, bevel=0)
    jewel(m, G, (0.655, -0.145, 1.42), 0.036, 0.075, yaw=12, tilt=-16, mir=True)
    # blade emitter and claw hand
    at = dict(loc=(0.72, -0.09, 1.2), rot=(200, -22, 0), mir=True)
    m.add(lathe([(0, -0.02), (0.07, -0.02), (0.095, 0.0), (0.095, 0.04), (0.075, 0.055), (0.075, 0.075), (0.085, 0.085), (0.065, 0.115), (0.05, 0.115), (0, 0.09)], 18), "gold", G, bevel=0.005, **at)
    m.add(ring(0.082, 0.016, 0.014, 20, z=0.065), E, G, **at)
    for d, y in ((-0.05, -0.02), (0.0, -0.045), (0.05, -0.02), (-0.075, 0.05)):
        m.add(sweep([(0.6 + d, -0.09 + y, 1.21, 0.036, 0.036), (0.585 + d * 1.2, -0.13 + y, 1.13, 0.034, 0.034), (0.6 + d, -0.13 + y, 1.03, 0.005, 0.005)], 6, sides=6), "tech_light", G, mir=True, bevel=0)
    m.add(gem(0.08, 0.07, 0.07, 6), "tech", G, loc=(0.61, -0.08, 1.23), mir=True, bevel=0.012)
    return m


def diamond(m, bone, z, r, y):
    """Crystal in a layered golden diamond frame on the front."""
    m.add(gem(r * 1.6, r * 2.05, r * 2.05, 4, squash=0.3), "gold_dark", bone, loc=(0, y + 0.06, z), bevel=0.012)
    m.add(gem(r * 1.35, r * 1.75, r * 1.75, 4, squash=0.42), "gold", bone, loc=(0, y + 0.035, z), bevel=0.012)
    m.add(gem(r * 0.92, r * 1.24, r * 1.24, 4, squash=0.45), "tech", bone, loc=(0, y + 0.012, z), bevel=0.006, panel=False)
    m.add(gem(r * 0.76, r * 1.06, r * 1.06, 4, squash=0.62), E, bone, loc=(0, y - 0.005, z))


def jewel(m, bone, at, r, h, yaw=0, tilt=0, roll=0, mir=False):
    """Long oval crystal in a golden setting, facing the front."""
    p = dict(loc=at, rot=(tilt, roll, yaw), mir=mir)
    m.add(gem(r * 1.75, h * 1.55, h * 1.55, 8, squash=0.55), "gold", bone, bevel=0.008, panel=False, **p)
    front = (at[0] + math.sin(math.radians(yaw)) * r * 0.45, at[1] - math.cos(math.radians(yaw)) * r * 0.45, at[2])
    m.add(gem(r, h, h, 8, squash=0.75), E, bone, **{**p, "loc": front})


def blades(m, length=1.0, width=1.0, curve=0.0):
    """Energy blades from the wrists, outwards and down: ridged blade, white core, ragged barbs."""
    def p(k, out=0.0, y=0.0):
        return (0.72 + 0.42 * k * length + curve * math.sin(math.pi * k) * 0.2 + out, -0.09 - 0.12 * k + y, 1.17 - 0.95 * k * length)
    B = "blade_l"
    w = width
    m.add(sweep([(*p(0), 0.06 * w, 0.05), (*p(0.1), 0.15 * w, 0.06), (*p(0.3), 0.17 * w, 0.055), (*p(0.62), 0.11 * w, 0.04), (*p(1), 0.004, 0.004)], 10), E, B, mir=True)
    m.add(sweep([(*p(0.0), 0.03, 0.075), (*p(0.35), 0.045, 0.072), (*p(0.8), 0.006, 0.02)], 7), "energy_core", B, mir=True)
    for k0, k1, k2, o1, o2, y in ((0.34, 0.2, 0.0, 0.12, 0.2, 0), (0.56, 0.42, 0.27, 0.075, 0.135, 0.01), (0.46, 0.3, 0.12, -0.1, -0.15, 0), (0.68, 0.56, 0.44, -0.06, -0.1, -0.01)):
        m.add(sweep([(*p(k0, o1 * 0.25, y), 0.08 * w, 0.03), (*p(k1, o1, y), 0.055 * w, 0.025), (*p(k2, o2, y), 0.004, 0.004)], 6), E, B, mir=True)


def head(m, crest=0.42, wide=1.0, mat="ceramic"):
    H = "head"
    m.add(sweep([(0, 0.03, 1.9, 0.15, 0.17), (0, 0.02, 2.04, 0.22, 0.24), (0, 0.03, 2.18, 0.14, 0.16)], 6, sides=8, phase=0.5), "tech", H, bevel=0)
    for d in (-1, 1):
        for i in range(3):
            m.add(sweep([(d * 0.05, 0.0 + i * 0.04, 1.9, 0.03, 0.03), (d * (0.13 + 0.01 * i), 0.02 + i * 0.04, 1.86, 0.03, 0.03), (d * 0.17, 0.05 + i * 0.04, 1.78, 0.03, 0.03)], 5, sides=8), "tech_light", "chest", bevel=0)
    # face: brow, cheek blades, long chin
    m.add(prism([(-0.08, 2.1), (0.08, 2.1), (0.07, 2.0), (0.03, 1.84), (0, 1.81), (-0.03, 1.84), (-0.07, 2.0)], 0.08), "tech_light", H, loc=(0, -0.13, 0), rot=(-8, 0, 0), bevel=0.016, pivot=True)
    m.add(prism([(-0.022, 2.08), (0.022, 2.08), (0.03, 1.95), (0.014, 1.83), (0, 1.8), (-0.014, 1.83), (-0.03, 1.95)], 0.05), mat, H, loc=(0, -0.175, 0), rot=(-8, 0, 0), bevel=0.012, pivot=True)
    m.add(prism([(0.04, 1.99), (0.095, 2.05), (0.105, 1.96), (0.06, 1.87), (0.03, 1.85)], 0.05), mat, H, loc=(0, -0.155, 0), rot=(-8, 0, 16), mir=True, bevel=0.01, pivot=True)
    m.add(prism([(0.018, 2.02), (0.085, 2.075), (0.08, 2.035), (0.028, 1.995)], 0.03), "energy_core", H, loc=(0, -0.185, 0), rot=(-8, 0, 10), mir=True, pivot=True)
    # hood: gold shell with a lighter field in front, crest and crown jewel
    top = 2.0 + crest
    hood = [(0, 2.1), (0.1 * wide, 2.075), (0.215 * wide, 1.97), (0.2 * wide, 2.15), (0.1 * wide, 2.03 + crest * 0.72), (0, top + 0.02)]
    m.add(prism(hood, 0.1), "gold", H, loc=(0, -0.1, 0), rot=(-14, 0, 14), mir=True, bevel=0.014, panel=False, pivot=True)
    field = [(0, 2.13), (0.1 * wide, 2.1), (0.18 * wide, 2.04), (0.17 * wide, 2.15), (0.085 * wide, 2.01 + crest * 0.68), (0, top - 0.03)]
    m.add(prism(field, 0.1), mat, H, loc=(0, -0.125, 0), rot=(-14, 0, 14), mir=True, bevel=0.01, pivot=True)
    m.add(prism([(-0.035, 2.12), (0, 2.05), (0.035, 2.12), (0.05, 2.2), (0.02, 2.3), (0, top + 0.04), (-0.02, 2.3), (-0.05, 2.2)], 0.06), "gold", H, loc=(0, -0.19, 0), rot=(-14, 0, 0), bevel=0.012, panel=False, pivot=True)
    jewel(m, H, (0, -0.225, 2.2), 0.026, 0.055, tilt=-14)
    m.add(sweep([(0, 0.02, top - 0.02, 0.05, 0.1), (0, 0.16, top - 0.08, 0.1, 0.16), (0, 0.23, 2.14, 0.16, 0.12), (0, 0.17, 1.96, 0.1, 0.06)], 8, sides=6, phase=0.5, up=(0, 1, 0.4)), "gold_dark", H, bevel=0)
    m.add(sweep([(0.12 * wide, 0.0, 2.22, 0.1, 0.2), (0.17 * wide, 0.05, 2.08, 0.08, 0.22), (0.14 * wide, 0.1, 1.94, 0.02, 0.08)], 6, sides=6, phase=0.5), "gold_dark", H, mir=True, bevel=0)


def pauldron(m, out=0.0, up=0.0, size=1.0):
    A = "arm_l"
    m.add(sweep([(0.3, 0.02, 2.0, 0.09, 0.26 * size), (0.47, 0.02, 2.05 + up * 0.3, 0.13, 0.38 * size), (0.64 + out * 0.5, 0.02, 1.95, 0.1, 0.3 * size), (0.75 + out * 0.6, 0.02, 1.82, 0.012, 0.08)], 9, sides=6, phase=0.5), "gold", A, mir=True, bevel=0)
    m.add(sweep([(0.34, 0.03, 1.9, 0.07, 0.28 * size), (0.53, 0.03, 1.92, 0.09, 0.32 * size), (0.65 + out * 0.4, 0.03, 1.77, 0.012, 0.1)], 7, sides=6, phase=0.5), "gold_dark", A, mir=True, bevel=0)
    m.add(sweep([(0.36, 0.03, 1.82, 0.05, 0.22 * size), (0.5, 0.03, 1.83, 0.07, 0.24 * size), (0.58, 0.03, 1.7, 0.012, 0.08)], 6, sides=6, phase=0.5), "gold", A, mir=True, bevel=0)
    jewel(m, A, (0.5, -0.15 * size - 0.02, 1.965), 0.038, 0.06, yaw=10, mir=True)
    m.add(gem(0.034, 0.06, 0.06, 6), E, A, loc=(0.52, -0.13 * size, 1.86), rot=(0, 60, 0), mir=True)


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


def skirt(m, mat="ceramic", length=0.75):
    for x, y, r in ((0.27, -0.12, 16), (0.3, 0.12, 150)):
        m.add(prism([(-0.09, 1.28), (0.09, 1.3), (0.12, 1.0), (0.05, 1.28 - length * 0.8), (0.0, 1.28 - length), (-0.07, 0.95)], 0.04), mat, "leg_l", loc=(x, y, 0), rot=(0, -9, r), mir=True, bevel=0.012, pivot=True)
    m.add(prism([(-0.08, 1.12), (0.08, 1.12), (0.07, 0.8), (0, 1.14 - length), (-0.07, 0.8)], 0.035), "gold", "hips", loc=(0, -0.2, 0), bevel=0.01)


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


GUARD = {"arm_l": (-14, -16, 0), "arm_r": (-14, 16, 0), "fore_l": (-34, 0, 0), "fore_r": (-34, 0, 0), "leg_l": (-12, -5, 0), "leg_r": (10, 5, 0), "shin_l": (16, 0, 0), "shin_r": (12, 0, 0),
         "foot_l": (-4, 5, 0), "foot_r": (-20, -5, 0), "hips": (4, 0, 0), "spine": (4, 0, 0), "chest": (2, 0, 0), "head": (-8, 0, 0)}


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
            p["arm" + s]["rot"] = (-14 + 2 * sin(t, 1, 0.1), -16 * k - 2 * k * sin(t), 0)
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
    strike("attack_a", 0.6, {"arm_r": (-70, 70, 30), "fore_r": (-60, 0, 0), "chest": (0, 0, -34), "spine": (0, 0, -14), "head": (-6, 0, 34), "hips_loc": (0, 0.06, 0)},
           {"arm_r": (-78, -18, -40), "fore_r": (-12, 0, 0), "chest": (14, 0, 34), "spine": (8, 0, 16), "head": (-14, 0, -36), "leg_r": (-22, 5, 0), "hips_loc": (0, -0.16, -0.04)})
    strike("attack_b", 0.6, {"arm_l": (-70, -70, -30), "fore_l": (-60, 0, 0), "chest": (0, 0, 34), "spine": (0, 0, 14), "head": (-6, 0, -34), "hips_loc": (0, 0.06, 0)},
           {"arm_l": (-78, 18, 40), "fore_l": (-12, 0, 0), "chest": (14, 0, -34), "spine": (8, 0, -16), "head": (-14, 0, 36), "leg_l": (-30, -5, 0), "hips_loc": (0, -0.16, -0.04)})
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

def horn(m, pts, bone="chest", n=11, mat="gold"):
    m.add(sweep(pts, n), mat, bone, mir=True, bevel=0)


def guardian():
    m = body("hunter_guardian")
    head(m)
    pauldron(m)
    blades(m)
    tail(m)
    # tall S-shaped collar horns with crystals
    horn(m, [(0.05, -0.25, 1.82, 0.08, 0.1), (0.2, -0.17, 1.94, 0.13, 0.16), (0.315, -0.04, 2.12, 0.15, 0.17), (0.27, 0.03, 2.38, 0.13, 0.14), (0.23, 0.04, 2.57, 0.1, 0.1), (0.33, 0.04, 2.8, 0.006, 0.006)], n=16)
    jewel(m, "chest", (0.315, -0.125, 2.15), 0.042, 0.11, yaw=8, roll=4, mir=True)
    jewel(m, "chest", (0.245, -0.025, 2.53), 0.026, 0.07, roll=6, mir=True)
    # crescent on the shoulder
    m.add(sweep([(0.56, 0.02, 1.98, 0.14, 0.2), (0.74, 0.02, 2.02, 0.12, 0.16), (0.8, 0.02, 2.16, 0.08, 0.1), (0.7, 0.02, 2.28, 0.006, 0.006)], 9), "gold", "arm_l", mir=True, bevel=0.018)
    return animate(m)


def specter():
    m = body("hunter_specter", slim=0.84, heavy=0.8)
    head(m, 0.62, 0.8)
    pauldron(m, -0.1, 0, 0.75)
    blades(m, 1.08, 0.8, -0.3)
    horn(m, [(0.2, 0.04, 1.94, 0.08, 0.12), (0.27, 0.05, 2.12, 0.08, 0.11), (0.2, 0.05, 2.4, 0.06, 0.08), (0.16, 0.05, 2.74, 0.006, 0.006)])
    m.add(sweep([(0.3, 0.06, 2.0, 0.09, 0.12), (0.5, 0.08, 2.2, 0.1, 0.1), (0.66, 0.08, 2.42, 0.07, 0.06), (0.62, 0.08, 2.6, 0.004, 0.004)], 9), E, "chest", mir=True)
    m.add(sweep([(0.44, 0.03, 2.0, 0.1, 0.14), (0.66, 0.05, 2.08, 0.08, 0.1), (0.86, 0.06, 2.24, 0.006, 0.006)], 7), "gold", "arm_l", mir=True, bevel=0.014)
    skirt(m, "ceramic", 0.95)
    m.add(sweep([(0.12, 0.2, 1.26, 0.12, 0.04), (0.24, 0.34, 0.9, 0.11, 0.035), (0.3, 0.34, 0.5, 0.07, 0.025), (0.24, 0.24, 0.2, 0.004, 0.004)], 9), "ceramic", "hips", mir=True, bevel=0.008)
    return animate(m)


def archon():
    m = body("hunter_archon", slim=1.08, heavy=1.2)
    head(m, 0.4, 1.1)
    pauldron(m, 0.1, 0.06, 1.2)
    blades(m, 1.0, 1.15)
    m.add(sweep([(0.5, 0.02, 2.0, 0.2, 0.3), (0.78, 0.02, 2.02, 0.18, 0.24), (0.96, 0.02, 1.84, 0.12, 0.16), (1.0, 0.02, 1.62, 0.008, 0.008)], 10), "gold", "arm_l", mir=True, bevel=0.022)
    m.add(gem(0.06, 0.1, 0.1, 6), E, "arm_l", loc=(0.72, -0.08, 2.0), mir=True)
    # floating crown: two hooks, orbs and a shard
    m.add(sweep([(0.3, 0.04, 2.14, 0.08, 0.1), (0.46, 0.04, 2.3, 0.11, 0.12), (0.44, 0.04, 2.54, 0.1, 0.11), (0.26, 0.04, 2.7, 0.006, 0.006)], 10), "gold", "extra", mir=True, bevel=0.016)
    m.add(gem(0.07, 0.08, 0.08, 8), E, "extra", loc=(0.33, 0.02, 2.42), mir=True)
    m.add(gem(0.07, 0.15, 0.13, 4), E, "extra", loc=(0, 0.02, 2.78))
    skirt(m, "gold_dark", 0.6)
    diamond(m, "chest", 1.8, 0.16, -0.26)
    return animate(m, lambda t: {"loc": (0, 0, 0.04 * sin(t)), "rot": (0, 0, 5 * sin(t, 1, 0.2))})


def phaseblade():
    m = body("hunter_phaseblade", slim=0.92, heavy=0.92)
    head(m, 0.52, 0.85)
    pauldron(m, 0, 0.1, 0.9)
    blades(m, 1.02, 0.95, 0.5)
    # huge wing-like shoulders
    m.add(sweep([(0.42, 0.06, 1.96, 0.16, 0.18), (0.72, 0.08, 2.1, 0.2, 0.14), (0.94, 0.08, 1.9, 0.18, 0.1), (1.0, 0.06, 1.6, 0.12, 0.06), (0.92, 0.04, 1.34, 0.006, 0.006)], 13), "gold", "arm_l", mir=True, bevel=0.018)
    m.add(sweep([(0.6, 0.02, 2.0, 0.07, 0.06), (0.8, 0.02, 1.94, 0.09, 0.05), (0.88, 0.01, 1.72, 0.06, 0.04), (0.85, 0.0, 1.52, 0.004, 0.004)], 8), E, "arm_l", mir=True)
    horn(m, [(0.22, 0.06, 1.96, 0.12, 0.14), (0.44, 0.08, 2.16, 0.12, 0.12), (0.46, 0.08, 2.46, 0.09, 0.09), (0.3, 0.06, 2.8, 0.006, 0.006)])
    skirt(m, "ceramic", 0.85)
    return animate(m)


def conduit():
    m = body("hunter_conduit", slim=0.95)
    head(m, 0.7, 0.9)
    pauldron(m, 0, 0.05, 1.0)
    blades(m)
    at = dict(loc=(0, 0.16, 2.36), rot=(74, 0, 0))
    m.add(ring(0.42, 0.045, 0.05, 40), "energy", "extra", **at)
    for a in (0, 90, 180, 270):
        m.add(ring(0.42, 0.1, 0.085, 6, a - 22, a + 22), "gold", "extra", bevel=0.012, **at)
    m.add(sweep([(0.6, 0.02, 2.02, 0.12, 0.2), (0.84, 0.02, 1.98, 0.13, 0.18), (0.94, 0.02, 1.74, 0.1, 0.12), (0.86, 0.02, 1.5, 0.006, 0.006)], 10), "gold", "arm_l", mir=True, bevel=0.018)
    m.add(gem(0.06, 0.12, 0.12, 6), E, "arm_l", loc=(0.78, -0.06, 1.88), mir=True)
    skirt(m, "ceramic", 0.8)
    m.bones["extra"] = ((0, 0.16, 2.36), "chest")
    return animate(m, lambda t: {"rot": (0, 0, 0), "loc": (0, 0, 0.025 * sin(t)), "scale": 1 + 0.03 * sin(t, 2)})


ALL = [guardian, specter, archon, phaseblade, conduit]
