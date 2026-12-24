#!/usr/bin/env python3
"""Place the painted map border (rim stones, the massive south wall) around the Volcano map.

Source: assets/sprites/maps/volcano_map/cliff_border_overlay.png, one painted frame around a
transparent centre (docs/volcano_map.README.md §3). Its rim stones run along MAP_RECT: that
rectangle is laid onto the map edge (0..PlateauMap.SIZE). The frame is ~80 % transparent, so it is
cut into four strips (north, south, west, east) that keep only its painted band. That keeps it
small in video memory, which matters in the web build.

Output:
  assets/sprites/maps/volcano_map/border/<side>.png   the strips (+ .import: lossy WebP, mipmaps)
  volcano_map.tscn: the `Border` node (scale + offset onto the map) with one Sprite2D per strip.

  python tools/volcano_map_border.py      (after replacing or repainting the source)
"""
from __future__ import annotations

import re
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets/sprites/maps/volcano_map"
SRC = ART / "cliff_border_overlay.png"
OUT = ART / "border"
SCENE = ROOT / "assets/maps/volcano_map/volcano_map.tscn"
MAP_SIZE = (4608.0, 3072.0)  # PlateauMap.SIZE
## The map edge in source px (left, top, right, bottom): the middle of the rim stone rows.
MAP_RECT = (158.0, 58.0, 3978.0, 2603.0)
ALPHA_MIN = 2  # alpha below this counts as transparent when finding the painted band
MARGIN = 8  # px kept beyond the band
BORDER_Z = -8  # above ground (-10) and parts (-9), below units and buildings

IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{res}"

[params]

compress/mode=1
compress/high_quality=false
compress/lossy_quality=0.85
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def band(alpha: np.ndarray) -> dict[str, tuple[int, int, int, int]]:
    """Crop rects (x0, y0, x1, y1) of the four painted strips."""
    h, w = alpha.shape
    left, top, right, bottom = (int(v) for v in MAP_RECT)
    mid_x = alpha[:, left + 200:right - 200].max(axis=1) > ALPHA_MIN
    mid_y = alpha[top + 200:bottom - 200, :].max(axis=0) > ALPHA_MIN
    rows = np.nonzero(mid_x)[0]
    cols = np.nonzero(mid_y)[0]
    north_end = min(int(rows[rows < h // 2].max()) + MARGIN + 1, h)
    south_start = max(int(rows[rows > h // 2].min()) - MARGIN, 0)
    west_end = min(int(cols[cols < w // 2].max()) + MARGIN + 1, w)
    east_start = max(int(cols[cols > w // 2].min()) - MARGIN, 0)
    return {
        "north": (0, 0, w, north_end),
        "south": (0, south_start, w, h),
        "west": (0, north_end, west_end, south_start),
        "east": (east_start, north_end, w, south_start),
    }


def fmt(v: float) -> str:
    r = round(v, 4)
    return str(int(r)) if r == int(r) else str(r)


def write_scene(crops: dict[str, tuple[int, int, int, int]]) -> None:
    left, top, right, bottom = MAP_RECT
    scale = ((MAP_SIZE[0] / (right - left)) + (MAP_SIZE[1] / (bottom - top))) / 2.0
    # The rect's centre lands on the map centre.
    ox = MAP_SIZE[0] / 2.0 - (left + right) / 2.0 * scale
    oy = MAP_SIZE[1] / 2.0 - (top + bottom) / 2.0 * scale
    text = SCENE.read_text(encoding="utf-8")
    text = re.sub(r'(?m)^\[ext_resource type="Texture2D"[^\n]*id="border_[a-z]+"\]\n', "", text)
    ext = "".join(f'[ext_resource type="Texture2D" path="res://assets/sprites/maps/volcano_map/border/{side}.png" id="border_{side}"]\n'
                  for side in crops)
    first_sub = re.search(r"(?m)^\[(sub_resource|node) ", text)
    text = text[:first_sub.start()].rstrip("\n") + "\n" + ext + "\n" + text[first_sub.start():]
    # Drop the old Border block (the node and its children).
    head = text[:text.index("[node ")]
    blocks = re.split(r"(?m)^(?=\[node )", text[len(head):])
    keep = [b for b in blocks if not (b.startswith('[node name="Border" ') or 'parent="Border"' in b.split("\n", 1)[0])]
    text = head + "".join(keep)
    block = (f'[node name="Border" type="Node2D" parent="."]\nz_index = {BORDER_Z}\n'
             f'position = Vector2({fmt(ox)}, {fmt(oy)})\nscale = Vector2({fmt(scale)}, {fmt(scale)})\n'
             f'metadata/map_rect = Rect2({fmt(left)}, {fmt(top)}, {fmt(right - left)}, {fmt(bottom - top)})\n\n')
    for side, (x0, y0, _x1, _y1) in crops.items():
        block += (f'[node name="{side.capitalize()}" type="Sprite2D" parent="Border"]\ntexture_filter = 4\n'
                  f'position = Vector2({x0}, {y0})\ntexture = ExtResource("border_{side}")\ncentered = false\n\n')
    anchor = '[node name="Obstacles" type="Node2D" parent="."]'
    text = text.replace(anchor, block + anchor, 1)
    with open(SCENE, "w", encoding="utf-8", newline="") as handle:
        handle.write(text)
    print(f"Border: scale {scale:.5f}, offset ({ox:.1f}, {oy:.1f})")


def main() -> None:
    img = Image.open(SRC).convert("RGBA")
    alpha = np.array(img)[..., 3]
    crops = band(alpha)
    OUT.mkdir(parents=True, exist_ok=True)
    for side, rect in crops.items():
        path = OUT / f"{side}.png"
        img.crop(rect).save(path, optimize=True)
        imp = path.with_name(path.name + ".import")
        if not imp.exists():
            imp.write_text(IMPORT.format(res=path.relative_to(ROOT).as_posix()), encoding="utf-8")
        print(f"{side}: {rect[2] - rect[0]}x{rect[3] - rect[1]} px at ({rect[0]}, {rect[1]})")
    write_scene(crops)


if __name__ == "__main__":
    main()
