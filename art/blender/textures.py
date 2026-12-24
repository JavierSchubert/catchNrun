"""Tileable stone and lava images (numpy only): python textures.py -> textures/*.jpg"""
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).parent / "textures"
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


def stone(name, seed, colour, count, spread):
    rng = np.random.default_rng(seed)
    gap, ids, n = cells(rng, count, 0.05)
    edge = np.clip(gap / 0.022, 0, 1)
    height = edge ** 0.5 * 0.8 + noise(rng, 1.4) * 0.35 + rng.uniform(0, 0.25, n)[ids]
    tone = 1 + rng.uniform(-spread, spread, n)[ids] + (noise(rng, 1.8) - 0.5) * 0.7 + (noise(rng, 0.6) - 0.5) * 0.35
    warm = (noise(rng, 2.0) - 0.45)[..., None] * np.array([0.10, 0.02, -0.03])
    rgb = np.array(colour) * (tone * (0.42 + 0.58 * edge))[..., None] + warm * np.array(colour)[0] * 2
    light = np.clip((np.roll(height, 3, (0, 1)) - height) * -0.9, -0.3, 0.4)
    save(name, rgb * (1 + light)[..., None])
    save(name + "_n", normal(height, 5.0))


def magma():
    rng = np.random.default_rng(7)
    gap, ids, n = cells(rng, 49, 0.08)
    crust = np.clip((gap - 0.006) / 0.075, 0, 1) * (0.75 + 0.5 * noise(rng, 1.5))
    heat = 1 - np.clip(crust, 0, 1) * (0.86 + rng.uniform(-0.12, 0.1, n)[ids])
    stops = [0, 0.18, 0.45, 0.75, 1]
    ramp = np.array([(0.30, 0.03, 0.01), (0.62, 0.09, 0.01), (0.95, 0.27, 0.02), (1.0, 0.56, 0.08), (1.0, 0.86, 0.36)])
    save("magma", np.dstack([np.interp(heat, stops, ramp[:, c]) for c in range(3)]))


if __name__ == "__main__":
    stone("ground", 3, (0.235, 0.215, 0.225), 144, 0.13)
    stone("slate", 5, (0.40, 0.355, 0.345), 196, 0.10)
    magma()
