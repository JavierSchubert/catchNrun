#!/usr/bin/env python3
"""Draw a match map's collision / data shapes on top of its picture (WP-38 B).

Reads assets/maps/<name>_map/<name>_map.tscn with its parts (tools/map_scene.py), draws them over the
minimap picture of the 3D map (assets/pictures/minimap_<name>.webp, plain grey while there is none)
and writes build/reports/map_overlay_<name>.png at 0.4 px per map unit:

  magenta  obstacles (lava, spire, cliff rim / band, ramp rails, map border)
  green    plateau tops (data only)
  yellow   ramps (data only)
  cyan     gate cells (64 px build cells of each ramp's Wall line)
  white    Spawns / ShopSpot / Deposits markers

  python tools/map_overlay.py [winter] [--scale 2]
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from map_scene import load_map, parse_cells  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
CELL = 64.0  # ConstructionManager.CELL_SIZE; the build grid starts at the map's top-left corner
BASE = 0.4  # output px per map unit at --scale 1


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("map", nargs="?", default="volcano")
    parser.add_argument("--scale", type=float, default=1.0, help="output scale (1 = 0.4 px per map unit)")
    args = parser.parse_args()
    k = BASE * args.scale
    data = load_map(args.map)
    out, picture = ROOT / f"build/reports/map_overlay_{args.map}.png", ROOT / f"assets/pictures/minimap_{args.map}.webp"
    size = tuple(round(v * k) for v in data.size())
    art = Image.open(picture).convert("RGBA").resize(size, Image.LANCZOS) if picture.exists() else Image.new("RGBA", size, (70, 70, 70, 255))
    layer = Image.new("RGBA", art.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)

    def pts(poly):
        return [(x * k, y * k) for x, y in poly]

    obstacles = [p for polys in data.obstacles.values() for p in polys] + data.hazards()
    for poly in obstacles:
        draw.polygon(pts(poly), fill=(255, 0, 255, 90), outline=(255, 80, 255, 255))
    for part in data.plateaus():
        draw.polygon(pts(part.to_map(part.polygons["Top"])), fill=(40, 255, 80, 45), outline=(60, 255, 90, 255))
        draw.polygon(pts(part.to_map(part.polygons["Ramp"])), fill=(255, 230, 40, 70), outline=(255, 230, 40, 255))
        for cell in parse_cells(part.meta.get("gate_cells", "")):
            x0, y0 = cell[0] * CELL * k, cell[1] * CELL * k
            draw.rectangle([x0, y0, x0 + CELL * k, y0 + CELL * k], fill=(40, 230, 255, 120), outline=(40, 230, 255, 255))
    for name, (x, y) in data.markers.items():
        r = 6
        draw.ellipse([x * k - r, y * k - r, x * k + r, y * k + r], fill=(255, 255, 255, 230))
        draw.text((x * k + 8, y * k - 6), name, fill=(255, 255, 255, 255))
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.alpha_composite(art, layer).save(out)
    print(f"overlay -> {out}")


if __name__ == "__main__":
    main()
