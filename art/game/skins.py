"""Second colour set of the units: the light (gold, cyan) and the dark (Crimson Obsidian) skin.

  python3 art/game/skins.py            all units -> assets/models/units/textures/<name>_color[_other].webp
  python3 art/game/skins.py --check    only compares the method with the images build.mjs has baked

build.mjs bakes one colour image per unit (<name>_color.webp: Runners light, Hunters dark). This script reads the
colours of the other skin off the detailed model at the same places, so shape, layout, normal and surface image stay
shared. Written as <name>_color_dark.webp (Runners) and <name>_color_light.webp (Hunters). Run it after build.mjs,
then the Godot import. Needs numpy, scipy and Pillow.
"""
import io, json, struct, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[2]
VERSION = {"runner": "v2", "hunter": "v3"}  # as in build.mjs
OVER = 2  # drawn larger, then averaged
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def glb(path):
    data = path.read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    doc, blob = json.loads(data[20:20 + size]), data[28 + size:]

    def read(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        t, w = np.dtype(TYPES[a["componentType"]]), WIDTH[a["type"]]
        start, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", t.itemsize * w)
        raw = np.frombuffer(blob, np.uint8, (a["count"] - 1) * step + t.itemsize * w, start)
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], t.itemsize * w), (step, 1))
        return np.frombuffer(rows.tobytes(), t).reshape(a["count"], w)

    parts = []
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            a, glow = p["attributes"], doc["materials"][p.get("material", 0)]["name"].endswith("_glow")
            parts.append((read(a["POSITION"]), read(a["NORMAL"]), read(a["TEXCOORD_0"]), read(p["indices"]).reshape(-1, 3), glow))
    images = {}
    for image in doc.get("images", []):
        v = doc["bufferViews"][image["bufferView"]]
        at = v.get("byteOffset", 0)
        images[image["name"].rsplit("_", 1)[1]] = Image.open(io.BytesIO(blob[at:at + v["byteLength"]])).convert("RGB")
    return parts, images


def samples(part, spacing=0.008):
    """Points spread over the triangles, with their place in the image."""
    p, n, uv, tri, glow = part
    a, b, c = (p[tri[:, k]].astype(np.float64) for k in range(3))
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2
    count = np.maximum(1, np.ceil(area / spacing ** 2)).astype(int)
    which = np.repeat(np.arange(len(tri)), count)
    r = np.random.default_rng(1).random((len(which), 2))
    r[r.sum(1) > 1] = 1 - r[r.sum(1) > 1]
    w = np.column_stack([1 - r.sum(1), r])
    mix = lambda v: sum(v[tri[which, k]] * w[:, k:k + 1] for k in range(3))
    return mix(p), mix(n), mix(uv), np.full(len(which), glow)


def look_up(image, uv):
    px = np.asarray(image, np.float32)
    h, w = px.shape[:2]
    x, y = (uv[:, 0] % 1) * w - 0.5, (uv[:, 1] % 1) * h - 0.5
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - x0)[:, None], (y - y0)[:, None]
    at = lambda i, j: px[np.clip(j, 0, h - 1), np.clip(i, 0, w - 1)]
    return (at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx) * (1 - fy) + (at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx) * fy


def transfer(name, skins):
    """{skin: image} in the layout of the game model."""
    folder = ROOT / "art/models" / VERSION[name.split("_")[0]] / "units"
    high, images = glb(folder / f"{name}.glb")
    images["crimson"] = Image.open(folder / f"{name}_crimson.jpg").convert("RGB")
    (p, n, uv, tri, _), = glb(ROOT / f"assets/models/units/{name}.glb")[0]
    surface = Image.open(ROOT / f"assets/models/units/textures/{name}_surface.webp").convert("RGB")
    size = Image.open(ROOT / f"assets/models/units/textures/{name}_color.webp").width * OVER
    lit = np.asarray(surface.resize((size, size), Image.BILINEAR))[..., 0] > 127
    place, normal, seen = np.zeros((size, size, 3)), np.zeros((size, size, 3)), np.zeros((size, size), bool)
    for t in tri:
        q = uv[t].astype(np.float64) * size - 0.5
        lo, hi = np.maximum(np.floor(q.min(0)).astype(int), 0), np.minimum(np.ceil(q.max(0)).astype(int) + 1, size)
        if (hi <= lo).any():
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        e1, e2 = q[1] - q[0], q[2] - q[0]
        det = e1[0] * e2[1] - e1[1] * e2[0]
        if abs(det) < 1e-9:
            continue
        dx, dy = x - q[0, 0], y - q[0, 1]
        v, w = (dx * e2[1] - dy * e2[0]) / det, (dy * e1[0] - dx * e1[1]) / det
        inside = (v >= -0.02) & (w >= -0.02) & (v + w <= 1.02)
        j, i = y[inside], x[inside]
        s = np.column_stack([1 - v[inside] - w[inside], v[inside], w[inside]])
        place[j, i], normal[j, i], seen[j, i] = s @ p[t], s @ n[t], True
    points = [np.concatenate(k) for k in zip(*(samples(part) for part in high))]
    found = np.zeros((seen.sum(), 2))
    where, facing, glows = place[seen], normal[seen], lit[seen]
    for glow in (False, True):
        mine, theirs = glows == glow, points[3] == glow
        if not mine.any() or not theirs.any():
            continue
        sp, sn, suv = points[0][theirs], points[1][theirs], points[2][theirs]
        # near and facing the same way: the normal counts as distance
        tree = cKDTree(np.column_stack([sp, sn * 0.03]))
        found[mine] = suv[tree.query(np.column_stack([where[mine], facing[mine] * 0.03]), workers=1)[1]]
    fill = distance_transform_edt(~seen, return_distances=False, return_indices=True)
    out = {}
    for skin in skins:
        px = np.zeros((size, size, 3), np.float32)
        px[seen] = look_up(images[skin], found)
        px = px[fill[0], fill[1]]
        half = px.reshape(size // OVER, OVER, size // OVER, OVER, 3).mean((1, 3))
        out[skin] = np.clip(half + 0.5, 0, 255).astype(np.uint8)
    return out, seen[::OVER, ::OVER]


def one(name):
    runner = name.startswith("runner")
    other, suffix, shipped = ("crimson", "dark", "original") if runner else ("original", "light", "crimson")
    out, seen = transfer(name, [other, shipped])
    textures = ROOT / "assets/models/units/textures"
    known = np.asarray(Image.open(textures / f"{name}_color.webp").convert("RGB"), np.float32)
    error = np.abs(known - out[shipped])[seen].mean()
    if "--check" not in sys.argv:
        Image.fromarray(out[other]).save(textures / f"{name}_color_{suffix}.webp", quality=90, method=6)
    return f"{name}: {error:.1f} of 255 away from the baked image"


if __name__ == "__main__":
    names = sorted(p.stem for p in (ROOT / "assets/models/units").glob("*.glb"))
    with ProcessPoolExecutor(4) as pool:
        for line in pool.map(one, names):
            print(line, flush=True)
