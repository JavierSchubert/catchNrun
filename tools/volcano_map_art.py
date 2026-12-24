#!/usr/bin/env python3
"""Build the Volcano map art from the painted source: the ground plus one image per map part.

Source: assets/sprites/maps/volcano_map/map_painted.png (1536x1024, the original painting, never
edited; its import is "skip", so it never ships in a build).
Parts: assets/maps/volcano_map/parts/*.tscn (plateaus with ramp, lava pools, the lava spire). Each
part's metadata/art_origin says where its (0, 0) sat in the painting; its polygons (Top, Ramp,
Body) say what to cut.

Output:
  assets/sprites/maps/volcano_map/ground.png            GROUND_SIZE, shown at x1.2 over the whole
        map (PlateauMap.SIZE, 4608x3072): the lowland everywhere. Every part's area (plateau +
        cliff face + shadow, lava pit + glow, spire) is repainted as plain ground. The map is
        1.2x wider than the painting: the ground stretches, the parts keep their size.
  assets/sprites/maps/volcano_map/parts/<part>.png      UPSCALE x the source, shown at x1.25: the
        part, cut with a soft edge
  assets/sprites/maps/volcano_map/parts/<part>_heat.png lava parts: glow mask (lava.gdshader)
  and the Art sprite position inside every part scene.

Steps (deterministic, fixed seed):
  1. Remove the decorative rock piles and the three corner spires (no collision; separate assets
     later). Holes are filled with a lowland patch from elsewhere, Poisson-blended.
  2. Cut masks per part, then repaint the ground under all of them the same way (big holes are
     filled in pieces).
  3. Upscale x2 (Lanczos), sharpen, add fine detail (grain, scorch / ash, hairline cracks, gravel;
     plateau tops get grain and light cracks).

  python tools/volcano_map_art.py [--debug]   (--debug also writes masks / the cleaned source)
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from volcano_map_scene import PARTS_DIR, Part, load_part  # noqa: E402

SRC = ROOT / "assets/sprites/maps/volcano_map/map_painted.png"
OUT_DIR = ROOT / "assets/sprites/maps/volcano_map"
GROUND = OUT_DIR / "ground.png"
PART_ART = OUT_DIR / "parts"
REPORTS = ROOT / "build/reports"
ART_SCALE = 2.5  # source px -> map units
UPSCALE = 2
MAP_SIZE = (4608, 3072)  # PlateauMap.SIZE (map units)
GROUND_SIZE = (3840, 2560)  # ground.png px: shown at MAP_SIZE / GROUND_SIZE = x1.2
SEED = 3801

# Decorative props to remove, in source px: centre x, centre y, radius x, radius y.
ROCKS = [
    (468, 50, 60, 42), (530, 212, 50, 40), (688, 326, 50, 40), (180, 412, 50, 40),
    (530, 412, 50, 38), (995, 465, 48, 37), (1412, 380, 52, 38), (1458, 50, 60, 42),
    (575, 590, 50, 38), (790, 632, 47, 36), (515, 712, 47, 36), (435, 885, 68, 46),
    (1132, 935, 62, 44),
    # corner spires (no collision)
    (92, 74, 70, 62), (114, 878, 84, 80), (1420, 866, 84, 78),
]

# Cut settings in source px. Plateaus: the cliff face hangs CLIFF_DROP below the top outline.
CLIFF_DROP = 36
FEATHER = {"plateau": 18, "lava": 22, "spire": 26}


def load_parts() -> list[Part]:
    parts = []
    for scene in sorted(PARTS_DIR.glob("*.tscn")):
        origin, polygons, art, art_offset = load_part(scene)
        parts.append(Part(scene.stem, "", scene, origin, (1.0, 1.0), origin, polygons, None, art_offset))
    return parts


def kind_of(part: Part) -> str:
    if "Top" in part.polygons:
        return "plateau"
    return "spire" if "spire" in part.name else "lava"


def poly_mask(size: tuple[int, int], polys: list[list[tuple[float, float]]], scale: float) -> np.ndarray:
    img = Image.new("L", size, 0)
    draw = ImageDraw.Draw(img)
    for poly in polys:
        draw.polygon([(x * scale, y * scale) for x, y in poly], fill=255)
    return np.array(img)


def disk(r: int) -> np.ndarray:
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def part_core(part: Part, src: np.ndarray) -> np.ndarray:
    """What belongs to the part (source px, uint8 0/255), before the soft edge."""
    h, w = src.shape[:2]
    k = 1.0 / ART_SCALE
    kind = kind_of(part)
    if kind == "plateau":
        top = poly_mask((w, h), [part.to_painting(part.polygons["Top"]), part.to_painting(part.polygons["Ramp"])], k)
        core = top.copy()
        for d in range(1, CLIFF_DROP + 1):  # extrude down: the cliff face below the rim
            core[d:] |= top[:-d]
        return cv2.dilate(core, disk(12))  # + the ambient shadow around the cliff foot
    body = poly_mask((w, h), [part.to_painting(part.polygons["Body"])], k)
    if kind == "spire":
        up = body.copy()
        for d in range(1, 28):  # the spike reaches above its collision outline
            up[:-d] |= body[d:]
        return cv2.dilate(up, disk(10))
    # Lava: the painted pool (bright lava + the dark pit walls around it) near the collision shape.
    region = cv2.dilate(body, disk(60)) > 0
    f = src.astype(np.float32) / 255.0
    lava = (f[..., 0] > 0.62) & (f[..., 1] > 0.22) & region
    lava = cv2.morphologyEx(lava.astype(np.uint8) * 255, cv2.MORPH_CLOSE, disk(7))
    contours, _ = cv2.findContours(lava, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    filled = np.zeros_like(lava)
    for c in contours:
        if cv2.contourArea(c) > 400:
            cv2.drawContours(filled, [c], -1, 255, -1)
    return cv2.dilate(filled, disk(16))  # pit walls, rim and the glow spilling over it


def soft_alpha(core: np.ndarray, feather: int) -> np.ndarray:
    """1 inside the core, fading to 0 over `feather` px outside it (float32)."""
    dist = cv2.distanceTransform((core == 0).astype(np.uint8), cv2.DIST_L2, 5)
    a = np.clip(1.0 - dist / float(feather), 0.0, 1.0)
    return (a * a * (3.0 - 2.0 * a)).astype(np.float32)


def rock_mask(size: tuple[int, int], grow: float = 1.0) -> np.ndarray:
    img = Image.new("L", size, 0)
    draw = ImageDraw.Draw(img)
    for x, y, rx, ry in ROCKS:
        draw.ellipse([x - rx * grow, y - ry * grow, x + rx * grow, y + ry * grow], fill=255)
    return np.array(img)


# ---------------------------------------------------------------------------------------------
# 1. Rock removal


def clean_blocked(parts_area: np.ndarray, hot_spots: np.ndarray, h: int, w: int) -> np.ndarray:
    """Where no fill patch may be taken from: the parts (with their glow), the rocks, the border."""
    blocked = parts_area | rock_mask((w, h), 1.5) | hot_spots
    blocked = cv2.dilate(blocked, np.ones((21, 21), np.uint8))
    blocked[:12, :] = blocked[-12:, :] = 255
    blocked[:, :12] = blocked[:, -12:] = 255
    return blocked > 0


def remove_rocks(src: np.ndarray, rng: np.random.Generator, blocked: np.ndarray) -> np.ndarray:
    h, w = src.shape[:2]
    out = src.copy()
    for x, y, rx, ry in ROCKS:
        hole = np.zeros((h, w), np.uint8)
        cv2.ellipse(hole, (x, y), (int(rx * 1.12), int(ry * 1.12)), 0, 0, 360, 255, -1)
        # A smooth pre-fill first: a big hole is patched in halves, and the Poisson blend of
        # one half must not pull the prop's glow in from the other half.
        out = cv2.inpaint(out, hole, 9, cv2.INPAINT_TELEA)
        out = fill_hole(src, out, blocked, hole, rng, (x, y))
    return out


def fill_hole(src: np.ndarray, out: np.ndarray, blocked: np.ndarray, hole: np.ndarray,
              rng: np.random.Generator, label: tuple[int, int], depth: int = 0) -> np.ndarray:
    """Fill `hole` (full-size mask) in `out` with the best-matching clean patch of `src`.
    A hole too big for any clean patch is filled in two halves (left/top first)."""
    h, w = hole.shape
    ys, xs = np.nonzero(hole)
    m = 18  # ring + blend margin
    x0, y0 = max(xs.min() - m, 1), max(ys.min() - m, 1)
    x1, y1 = min(xs.max() + m + 1, w - 1), min(ys.max() + m + 1, h - 1)
    pw, ph = x1 - x0, y1 - y0
    local = hole[y0:y1, x0:x1]
    ring = (cv2.dilate(local, np.ones((15, 15), np.uint8)) > 0) & (local == 0)
    # Only the hole (plus the blend margin) is copied: that part of the source must be clean.
    copied = cv2.dilate(local, np.ones((13, 13), np.uint8)) > 0
    target = cv2.cvtColor(np.ascontiguousarray(out[y0:y1, x0:x1]), cv2.COLOR_RGB2LAB).astype(np.float32)[ring]
    lab = _lab_cache(src)
    best, best_score = None, np.inf
    for _ in range(20000):
        sx = int(rng.integers(0, w - pw))
        sy = int(rng.integers(0, h - ph))
        if blocked[sy:sy + ph, sx:sx + pw][copied].any():
            continue
        diff = lab[sy:sy + ph, sx:sx + pw][ring] - target
        diff -= diff.mean(axis=0)  # lighting is matched by the Poisson blend
        score = float((diff ** 2).sum())
        if score < best_score:
            best, best_score = (sx, sy), score
    if best is None:
        if depth >= 7:
            raise SystemExit(f"no clean patch for the hole at {label}")
        first = np.zeros_like(hole)
        if xs.max() - xs.min() >= ys.max() - ys.min():
            cut = (xs.min() + xs.max()) // 2
            first[:, :cut] = hole[:, :cut]
        else:
            cut = (ys.min() + ys.max()) // 2
            first[:cut, :] = hole[:cut, :]
        second = np.where(first > 0, 0, hole).astype(np.uint8)
        out = fill_hole(src, out, blocked, first, rng, label, depth + 1)
        return fill_hole(src, out, blocked, second, rng, label, depth + 1)
    sx, sy = best
    canvas = np.zeros_like(out)
    canvas[y0:y1, x0:x1] = src[sy:sy + ph, sx:sx + pw]
    full_mask = np.zeros((h, w), np.uint8)
    full_mask[y0:y1, x0:x1] = cv2.dilate(local, np.ones((9, 9), np.uint8))
    # seamlessClone centres the mask's bounding box on `center`.
    mys, mxs = np.nonzero(full_mask)
    center = ((mxs.min() + mxs.max() + 1) // 2, (mys.min() + mys.max() + 1) // 2)
    return cv2.seamlessClone(canvas, out, full_mask, center, cv2.NORMAL_CLONE)


_LAB: dict[int, np.ndarray] = {}


def _lab_cache(src: np.ndarray) -> np.ndarray:
    if id(src) not in _LAB:
        _LAB[id(src)] = cv2.cvtColor(src, cv2.COLOR_RGB2LAB).astype(np.float32)
    return _LAB[id(src)]


# ---------------------------------------------------------------------------------------------
# 3. Detail


def value_noise(shape: tuple[int, int], cell: float, rng: np.random.Generator, octaves: int = 4) -> np.ndarray:
    """Fractal value noise in [0, 1], `cell` = px per lattice cell of the first octave."""
    h, w = shape
    total = np.zeros(shape, np.float32)
    amp, norm = 1.0, 0.0
    for _ in range(octaves):
        gh, gw = int(h / cell) + 3, int(w / cell) + 3
        grid = rng.random((gh, gw)).astype(np.float32)
        layer = cv2.resize(grid, (int(gw * cell), int(gh * cell)), interpolation=cv2.INTER_CUBIC)
        oy, ox = int(rng.integers(0, int(cell))), int(rng.integers(0, int(cell)))
        total += layer[oy:oy + h, ox:ox + w] * amp
        norm += amp
        amp *= 0.5
        cell = max(cell / 2.0, 1.0)
    total /= norm
    lo, hi = np.percentile(total, 1), np.percentile(total, 99)
    return np.clip((total - lo) / (hi - lo), 0.0, 1.0)


def crack_field(shape: tuple[int, int], spacing: float, rng: np.random.Generator) -> np.ndarray:
    """Distance (px) to the nearest wobbly Voronoi edge: small = on a crack."""
    h, w = shape
    count = int(w * h / spacing ** 2)
    seeds = rng.random((count, 2)) * [w, h]
    tree = cKDTree(seeds)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    warp = spacing * 0.22
    xx += (value_noise(shape, spacing * 0.6, rng, 3) - 0.5) * 2 * warp
    yy += (value_noise(shape, spacing * 0.6, rng, 3) - 0.5) * 2 * warp
    d, _ = tree.query(np.stack([xx.ravel(), yy.ravel()], axis=1), k=2, workers=-1)
    return ((d[:, 1] - d[:, 0]) * 0.5).reshape(h, w).astype(np.float32)


def soft(mask: np.ndarray, blur: int) -> np.ndarray:
    m = (mask > 0).astype(np.float32)
    return cv2.GaussianBlur(m, (0, 0), blur) if blur > 0 else m


def add_detail(img: np.ndarray, rng: np.random.Generator, masks: dict[str, np.ndarray]) -> np.ndarray:
    """`masks` (uint8 at img size): "terrain" = no lowland detail there, "plateau" = plateau tops,
    "lava" = glowing cracks nearby. All zero = lowland everywhere (the ground)."""
    h, w = img.shape[:2]
    terrain = masks["terrain"]
    # Lowland: everything but terrain, kept off the lava glow and the cliff skirts.
    lowland = soft(cv2.dilate(terrain, np.ones((25, 25), np.uint8)) == 0, 6)
    # Plateau tops: inside the plateau polygon, away from the rim stones.
    top = soft(cv2.erode(masks["plateau"], np.ones((45, 45), np.uint8)), 6)
    near_lava = soft(cv2.dilate(masks["lava"], np.ones((161, 161), np.uint8)), 50)

    f = img.astype(np.float32) / 255.0
    shape = (h, w)

    # Large-scale scorch (darker) and ash (greyer) patches break up the flat lowland.
    scorch = value_noise(shape, 260, rng, 4)
    ash = value_noise(shape, 180, rng, 4)
    shade = 1.0 + (scorch - 0.5) * 0.22 * lowland
    f *= shade[..., None]
    grey = f.mean(axis=2, keepdims=True)
    ash_amt = (np.clip((ash - 0.62) / 0.3, 0, 1) * 0.35 * lowland)[..., None]
    f = f * (1 - ash_amt) + (grey * 1.05 + 0.015) * ash_amt

    # Fine grain on lowland and plateau tops.
    grain = value_noise(shape, 3, rng, 2) - 0.5
    grain2 = value_noise(shape, 9, rng, 2) - 0.5
    surface = np.clip(lowland + top, 0, 1)
    f *= (1.0 + (grain * 0.10 + grain2 * 0.08) * surface)[..., None]

    # Hairline cracks: patchy Voronoi edges; the ones near lava (and a few others) glow.
    edge = crack_field(shape, 95, rng)
    line = np.clip(1.0 - edge / 1.6, 0, 1)
    halo = np.clip(1.0 - edge / 6.0, 0, 1) ** 2
    patch = np.clip((value_noise(shape, 220, rng, 3) - 0.5) / 0.18, 0, 1)
    crack_amt = patch * np.clip(lowland + top * 0.6, 0, 1)
    # Warm dark-red cracks, not black: red is darkened less than green / blue.
    f *= 1.0 - (line * crack_amt)[..., None] * np.array([0.28, 0.36, 0.36], np.float32)
    f *= (1.0 - halo * 0.10 * crack_amt)[..., None]
    hot = np.clip(near_lava * 0.9 + np.clip((value_noise(shape, 300, rng, 2) - 0.7) / 0.2, 0, 1) * 0.6, 0, 1)
    glow_core = line * crack_amt * hot
    glow = cv2.GaussianBlur(glow_core, (0, 0), 3.0) * 1.6 + glow_core * 0.8
    f += glow[..., None] * np.array([1.0, 0.36, 0.06], np.float32) * 0.55

    # Small gravel: dark pebbles with a lit top edge, sparse, lowland only.
    f = scatter_gravel(f, lowland, rng)

    return (np.clip(f, 0, 1) * 255 + 0.5).astype(np.uint8)


def scatter_gravel(f: np.ndarray, lowland: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    h, w = lowland.shape
    density = value_noise((h, w), 200, rng, 3)
    count = int(w * h / 2600)
    dark = np.zeros((h, w), np.float32)
    lit = np.zeros((h, w), np.float32)
    xs = rng.random(count) * w
    ys = rng.random(count) * h
    for x, y in zip(xs, ys):
        ix, iy = int(x), int(y)
        if lowland[iy, ix] < 0.9 or rng.random() > density[iy, ix] ** 1.5:
            continue
        r = float(rng.choice([1.4, 1.8, 2.3, 3.0, 3.8], p=[0.32, 0.3, 0.2, 0.12, 0.06]))
        ax = (int(x), int(y))
        axes = (max(int(r * 1.3), 1), max(int(r), 1))
        cv2.ellipse(dark, ax, axes, float(rng.random() * 40 - 20), 0, 360, 1.0, -1, cv2.LINE_AA)
        cv2.ellipse(lit, (int(x - r * 0.3), int(y - r * 0.45)), (max(axes[0] - 1, 1), max(axes[1] - 1, 1)),
                    0, 190, 350, 1.0, 1, cv2.LINE_AA)
    shadow = cv2.GaussianBlur(np.roll(dark, (2, 1), axis=(0, 1)), (0, 0), 1.2)
    f *= (1.0 - shadow * 0.25)[..., None]
    f *= 1.0 - dark[..., None] * np.array([0.26, 0.33, 0.33], np.float32)
    f += (lit * 0.10)[..., None] * np.array([1.0, 0.75, 0.6], np.float32)
    return f


def upscale(img: np.ndarray, size: tuple[int, int] | None = None) -> np.ndarray:
    h, w = img.shape[:2]
    up = cv2.resize(img, size or (w * UPSCALE, h * UPSCALE), interpolation=cv2.INTER_LANCZOS4)
    blur = cv2.GaussianBlur(up, (0, 0), 1.6)
    return cv2.addWeighted(up, 1.45, blur, -0.45, 0)


def heat_mask(rgb: np.ndarray) -> np.ndarray:
    """Glow mask of lava (0..1): orange / yellow lava and its glowing seams, not the dark rock."""
    f = rgb.astype(np.float32) / 255.0
    hot = np.clip((f[..., 1] - 0.24) / 0.45, 0, 1) * np.clip((f[..., 0] - 0.55) / 0.3, 0, 1)
    return cv2.GaussianBlur(hot, (0, 0), 0.8)


def set_art_position(scene: Path, pos: tuple[float, float]) -> None:
    text = scene.read_text(encoding="utf-8")
    start = text.index('[node name="Art"')
    end = text.find("\n[node ", start)
    end = len(text) if end < 0 else end
    block = re.sub(r"(?m)^position = .*\n", "", text[start:end])
    line = f"position = Vector2({pos[0]:g}, {pos[1]:g})\n"
    block = block.replace("texture_filter = 4\n", "texture_filter = 4\n" + line, 1)
    with open(scene, "w", encoding="utf-8", newline="") as handle:
        handle.write(text[:start] + block + text[end:])


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--debug", action="store_true", help="also write the cleaned source and masks")
    args = parser.parse_args()
    rng = np.random.default_rng(SEED)
    src = np.array(Image.open(SRC).convert("RGB"))
    h, w = src.shape[:2]
    parts = load_parts()
    cores = {p.name: part_core(p, src) for p in parts}
    alphas = {p.name: soft_alpha(cores[p.name], FEATHER[kind_of(p)]) for p in parts}
    holes = {name: (a > 0.01).astype(np.uint8) * 255 for name, a in alphas.items()}
    parts_area = np.zeros((h, w), np.uint8)
    for hole in holes.values():
        parts_area |= hole
    ## Glowing spots (lava spill, hot cracks) never become fill patches: they would plant glow
    ## where the ground should be plain.
    hot_spots = ((heat_mask(src) > 0.35) * 255).astype(np.uint8)
    blocked = clean_blocked(parts_area, cv2.dilate(hot_spots, disk(8)), h, w)

    clean = remove_rocks(src, rng, blocked)
    ground_src = clean.copy()
    for p in parts:
        print(f"repainting the ground under {p.name} ...")
        hole = cv2.dilate(holes[p.name], disk(3))
        ground_src = cv2.inpaint(ground_src, hole, 9, cv2.INPAINT_TELEA)
        ground_src = fill_hole(clean, ground_src, blocked, hole, rng, p.name)

    # Full-resolution layers: the parts are cut from `full`, the ground is its own image.
    k = UPSCALE / ART_SCALE
    H, W = h * UPSCALE, w * UPSCALE
    tops = poly_mask((W, H), [p.to_painting(p.polygons["Top"]) for p in parts if kind_of(p) == "plateau"], k)
    ramps = poly_mask((W, H), [p.to_painting(p.polygons["Ramp"]) for p in parts if kind_of(p) == "plateau"], k)
    up_core = lambda m: cv2.resize(m, (W, H), interpolation=cv2.INTER_NEAREST)  # noqa: E731
    lava_up = np.zeros((H, W), np.uint8)
    terrain_up = tops | ramps
    for p in parts:
        core = up_core(cores[p.name])
        terrain_up |= core
        if kind_of(p) != "plateau":
            lava_up |= core
    full = add_detail(upscale(clean), np.random.default_rng(SEED + 1),
                      {"terrain": terrain_up, "plateau": tops, "lava": lava_up})
    zero = np.zeros(GROUND_SIZE[::-1], np.uint8)
    ground = add_detail(upscale(ground_src, GROUND_SIZE), np.random.default_rng(SEED + 2),
                        {"terrain": zero, "plateau": zero, "lava": zero})
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    PART_ART.mkdir(parents=True, exist_ok=True)
    Image.fromarray(ground).save(GROUND, optimize=True)
    print(f"ground -> {GROUND} ({GROUND_SIZE[0]}x{GROUND_SIZE[1]}, shown x{MAP_SIZE[0] / GROUND_SIZE[0]:g})")

    unit = ART_SCALE / UPSCALE  # map units per output px
    for p in parts:
        alpha = cv2.resize(alphas[p.name], (W, H), interpolation=cv2.INTER_LINEAR)
        ys, xs = np.nonzero(alpha > 0.004)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        if (x1 - x0) % 2:
            x1 += 1 if x1 < W else 0
            x0 -= 1 if (x1 - x0) % 2 else 0
        if (y1 - y0) % 2:
            y1 += 1 if y1 < H else 0
            y0 -= 1 if (y1 - y0) % 2 else 0
        rgba = np.dstack([full[y0:y1, x0:x1], (alpha[y0:y1, x0:x1] * 255 + 0.5).astype(np.uint8)])
        Image.fromarray(rgba, "RGBA").save(PART_ART / f"{p.name}.png", optimize=True)
        centre = ((x0 + x1) / 2 * unit, (y0 + y1) / 2 * unit)
        set_art_position(p.scene, (round(centre[0] - p.art_origin[0], 3), round(centre[1] - p.art_origin[1], 3)))
        if kind_of(p) != "plateau":
            heat = heat_mask(full[y0:y1, x0:x1]) * alpha[y0:y1, x0:x1]
            Image.fromarray((heat * 255 + 0.5).astype(np.uint8), "L").save(PART_ART / f"{p.name}_heat.png", optimize=True)
        print(f"{p.name} -> {x1 - x0}x{y1 - y0} px")
    if args.debug:
        REPORTS.mkdir(parents=True, exist_ok=True)
        Image.fromarray(clean).save(REPORTS / "volcano_map_clean.png")
        Image.fromarray(ground_src).save(REPORTS / "volcano_map_ground_src.png")
        Image.fromarray(parts_area).save(REPORTS / "volcano_map_parts_mask.png")
        print(f"debug -> {REPORTS}")


if __name__ == "__main__":
    main()
