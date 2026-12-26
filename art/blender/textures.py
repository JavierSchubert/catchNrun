"""Tileable stone and lava images (numpy only): python textures.py [names...] -> textures_v3/*.jpg
(textures/ belongs to the models of version 2.)"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).parent / "textures_v3"
SIZE = 1024


def noise(rng, power, n=SIZE):
    """Periodic noise with a 1/f^power spectrum, 0..1."""
    f = np.fft.fft2(rng.standard_normal((n, n)))
    k = np.hypot(*np.meshgrid(np.fft.fftfreq(n), np.fft.fftfreq(n)))
    k[0, 0] = 1
    a = np.real(np.fft.ifft2(f / k ** power))
    a -= a.mean()
    return np.clip(0.5 + a / (6 * a.std()), 0, 1)


def cells(rng, count, warp, n=SIZE):
    """Periodic Voronoi: gap distance F2 - F1 and the id of the nearest seed."""
    side = int(np.sqrt(count))
    gx, gy = np.meshgrid(np.arange(side), np.arange(side))
    seeds = (np.stack([gx.ravel(), gy.ravel()], 1) + rng.uniform(0.08, 0.92, (side * side, 2))) / side
    y, x = np.meshgrid(np.arange(n) / n, np.arange(n) / n, indexing="ij")
    x = x + (noise(rng, 1.6) - 0.5) * warp
    y = y + (noise(rng, 1.6) - 0.5) * warp
    f1 = np.full((n, n), 9.0, np.float32)
    f2 = f1.copy()
    ids = np.zeros((n, n), int)
    for i, (sx, sy) in enumerate(seeds):
        dx, dy = np.abs(x - sx) % 1, np.abs(y - sy) % 1
        d = np.hypot(np.minimum(dx, 1 - dx), np.minimum(dy, 1 - dy)).astype(np.float32)
        near = d < f1
        f2 = np.where(near, f1, np.minimum(f2, d))
        ids[near] = i
        f1 = np.where(near, d, f1)
    return f2 - f1, ids, side * side


def save(name, a):
    OUT.mkdir(exist_ok=True)
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(OUT / f"{name}.jpg", quality=88)


def normal(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    v = np.dstack([-dx, dy, np.ones_like(dx)])
    return v / np.linalg.norm(v, axis=2, keepdims=True) * 0.5 + 0.5


def stone(name, seed, colour, slabs, spread, rubble=0.5, joint=0.012):
    """Worn cobbles: rounded stones with narrow joints, hairline cracks in some, light from the upper left."""
    rng = np.random.default_rng(seed)
    gap, ids, n = cells(rng, slabs, 0.045)
    small, sid, k = cells(rng, slabs * 9, 0.06)
    pits, fibre = noise(rng, 0.9), noise(rng, 1.5)
    chip = np.clip((gap + (pits - 0.5) * joint) / joint, 0, 1)
    dome = np.clip(gap / (joint * 3.2), 0, 1) ** 0.5  # rounded shoulders
    slab = chip * chip * (3 - 2 * chip)
    hair = np.clip((small + (pits - 0.5) * 0.010) / 0.0075, 0, 1)
    hair = 1 - (1 - hair) * np.clip((noise(rng, 1.7) - 0.47) * 7, 0, 1) * rubble  # only in patches
    level = rng.uniform(0, 0.35, n)[ids] + rng.uniform(0, 0.10, k)[sid] * (1 - hair * 0.3)
    height = slab * 0.55 + dome * 0.65 + hair * 0.22 + fibre * 0.55 + pits * 0.35 + level
    lit = np.clip((height - np.roll(height, (4, 4), (0, 1))) * 1.1, -0.32, 0.42)
    fine = np.clip((height - np.roll(height, (1, 1), (0, 1))) * 1.6, -0.25, 0.3)
    tone = 1 + rng.uniform(-spread, spread, n)[ids] + (noise(rng, 1.9) - 0.5) * 0.55 + (fibre - 0.5) * 0.28 + (pits - 0.5) * 0.14
    shade = tone * (0.42 + 0.40 * slab + 0.18 * dome) * (0.68 + 0.32 * hair) * (1 + lit) * (1 + fine)
    warm = (noise(rng, 2.0) - 0.46)[..., None] * np.array([0.42, 0.10, -0.10])
    save(name, np.array(colour) * shade[..., None] * (1 + warm))
    save(name + "_n", normal(height, 4.5))


def rock():
    """Light grey, chiselled stone for columns and boulders; the material tints it."""
    rng = np.random.default_rng(11)
    gap, ids, n = cells(rng, 25, 0.16)
    facets = rng.uniform(-1, 1, (n, 2))
    y, x = np.meshgrid(np.arange(SIZE) / SIZE, np.arange(SIZE) / SIZE, indexing="ij")
    planes = np.sin(2 * np.pi * x) * facets[ids, 0] * 0.12 + np.sin(2 * np.pi * y) * facets[ids, 1] * 0.12
    crack = np.clip(gap / 0.014, 0, 1) ** 0.6
    keep = np.clip((noise(rng, 1.7) - 0.42) * 6, 0, 1)
    crack = 1 - (1 - crack) * keep
    pits, fibre = noise(rng, 0.8), noise(rng, 1.35)
    height = planes + crack * 0.35 + fibre * 0.9 + pits * 0.4
    lit = np.clip((height - np.roll(height, (3, 3), (0, 1))) * 1.6, -0.35, 0.5)
    tone = 0.80 + rng.uniform(-0.10, 0.10, n)[ids] + (fibre - 0.5) * 0.55 + (pits - 0.5) * 0.3
    warm = (noise(rng, 2.0) - 0.5)[..., None] * np.array([0.20, 0.04, -0.10])
    save("rock", (tone * (0.4 + 0.6 * crack) * (1 + lit))[..., None] * (1 + warm))
    save("rock_n", normal(height, 5.0))


def vein():
    """Inside of a crystal: bright fractures and clouds."""
    rng = np.random.default_rng(19)
    gap, ids, n = cells(rng, 25, 0.12)
    line = np.exp(-gap / 0.012)
    cloud = noise(rng, 1.8)
    v = 0.38 + 0.5 * (cloud - 0.3) + rng.uniform(-0.12, 0.16, n)[ids] + 0.55 * line
    save("vein", np.dstack([v * 0.9 + 0.35 * line, v + 0.08, v + 0.12]))


def magma():
    rng = np.random.default_rng(7)
    gap, ids, n = cells(rng, 49, 0.08)
    crust = np.clip((gap - 0.003) / 0.046, 0, 1) * (0.75 + 0.5 * noise(rng, 1.5))
    heat = 1 - np.clip(crust, 0, 1) * (0.86 + rng.uniform(-0.12, 0.1, n)[ids])
    stops = [0, 0.22, 0.45, 0.72, 1]
    ramp = np.array([(0.52, 0.07, 0.01), (0.84, 0.20, 0.01), (1.0, 0.36, 0.02), (1.0, 0.62, 0.10), (1.0, 0.92, 0.42)])
    save("magma", np.dstack([np.interp(heat, stops, ramp[:, c]) for c in range(3)]))


def drifts(name, seed, low, high, waves=0.0, grain=0.25, strength=3.0):
    """Loose ground (snow, sand): soft mounds, `waves` = share of wind ripples, fine grain."""
    rng = np.random.default_rng(seed)
    y, x = np.meshgrid(np.arange(SIZE) / SIZE, np.arange(SIZE) / SIZE, indexing="ij")
    soft, middle, fine = noise(rng, 1.9), noise(rng, 1.5), noise(rng, 0.7)
    bend = (noise(rng, 2.0) - 0.5) * 7 + (middle - 0.5) * 2.5
    ripple = (0.5 + 0.5 * np.sin(2 * np.pi * (x * 3 + y * 17) + bend)) ** 1.6 * np.clip((soft - 0.3) * 3, 0.15, 1)
    height = soft * 1.6 + middle * 0.9 + ripple * waves + fine * grain
    lit = np.clip((height - np.roll(height, (5, 5), (0, 1))) * 1.5, -0.25, 0.25)
    share = np.clip(0.5 + (soft - 0.5) * 1.1 + lit * 1.2 + (ripple - 0.4) * waves * 0.5 + (fine - 0.5) * grain, 0, 1)[..., None]
    save(name, np.array(low) * (1 - share) + np.array(high) * share)
    save(name + "_n", normal(height, strength))


def ice():
    """Frozen lake: deep blue, white cracks, patches of blown snow."""
    rng = np.random.default_rng(31)
    gap, _, _ = cells(rng, 16, 0.10)
    small, _, _ = cells(rng, 121, 0.08)
    cloud = noise(rng, 1.8)
    line = np.exp(-gap / 0.004) + 0.45 * np.exp(-small / 0.003) * np.clip((cloud - 0.42) * 5, 0, 1)
    frost = np.clip((noise(rng, 1.7) - 0.6) * 5, 0, 1) * 0.6
    share = np.clip(line * 0.75 + frost + (cloud - 0.5) * 0.35, 0, 1)[..., None]
    save("winter_ice", np.array((0.20, 0.47, 0.66)) * (1 - share) + np.array((0.90, 0.96, 1.0)) * share)


def water():
    """Clear pool: turquoise with a net of light."""
    rng = np.random.default_rng(37)
    gap, _, _ = cells(rng, 64, 0.16)
    wide, _, _ = cells(rng, 25, 0.2)
    net = np.exp(-gap / 0.014) * 0.55 + np.exp(-wide / 0.02) * 0.3
    share = np.clip(net + (noise(rng, 1.9) - 0.5) * 0.4, 0, 1)[..., None]
    save("oasis_water", np.array((0.03, 0.42, 0.50)) * (1 - share) + np.array((0.55, 0.95, 0.90)) * share)


if __name__ == "__main__":
    from multiprocessing import Pool
    jobs = [(stone, ("ground", 3, (0.265, 0.238, 0.25), 144, 0.12, 0.35)), (stone, ("slate", 5, (0.37, 0.325, 0.32), 121, 0.10, 0.3)), (magma, ()), (rock, ()), (vein, ()),
            (drifts, ("winter_ground", 41, (0.32, 0.41, 0.55), (0.50, 0.59, 0.71), 0.10)), (drifts, ("winter_slate", 43, (0.58, 0.66, 0.77), (0.77, 0.80, 0.86), 0.05)), (ice, ()),
            (drifts, ("oasis_ground", 47, (0.55, 0.38, 0.22), (0.74, 0.55, 0.34), 0.5)), (stone, ("oasis_slate", 53, (0.86, 0.68, 0.46), 81, 0.07, 0.3)), (water, ())]
    jobs = [job for job in jobs if len(sys.argv) < 2 or (job[1][0] if job[1] else job[0].__name__).startswith(tuple(sys.argv[1:]))]
    with Pool(3) as pool:
        for r in [pool.apply_async(f, a) for f, a in jobs]:
            r.get()
