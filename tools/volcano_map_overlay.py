#!/usr/bin/env python3
"""Draw the Volcano map's collision / data shapes on top of its art (WP-38 B).

Reads game/maps/volcano_map/volcano_map.tscn (map coordinates 0..3840 x 0..2560, the art is
map.png at x2.5) and writes build/reports/volcano_map_overlay.png at the art's own resolution:

  magenta  Obstacles (cliffs, cliff faces, ramp rails, gate posts, lava, map border)
  green    Plateaus (walkable plateau tops, data only)
  yellow   Ramps (data only)
  cyan     Gate cells (48 px build cells of each ramp's Wall row)
  white    Spawns / ShopSpot / Loot markers

  python tools/volcano_map_overlay.py [--scale 2]
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SCENE = ROOT / "game/maps/volcano_map/volcano_map.tscn"
ART = ROOT / "assets/sprites/maps/volcano_map/map.png"
OUT = ROOT / "build/reports/volcano_map_overlay.png"
ART_SCALE = 2.5  # map.png is shown at x2.5 in the scene
CELL = 64.0      # ConstructionManager.CELL_SIZE
# The build grid's origin is the map's top-left corner (Unit.MAP_BOUNDS.position).

NODE_RE = re.compile(r'^\[node name="([^"]+)" type="([^"]+)"(?: parent="([^"]*)")?')
POLY_RE = re.compile(r"^polygon = PackedVector2Array\(([^)]*)\)")
POS_RE = re.compile(r"^position = Vector2\(([-0-9.e]+), ([-0-9.e]+)\)")
GATE_RE = re.compile(r"^metadata/gate_cells = (.*)$")


def parse_scene(text: str) -> list[dict]:
    nodes: list[dict] = []
    current: dict | None = None
    for line in text.splitlines():
        m = NODE_RE.match(line)
        if m:
            name, kind, parent = m.groups()
            path = name if parent in (None, ".") else f"{parent}/{name}"
            current = {"name": name, "type": kind, "path": path, "pos": (0.0, 0.0)}
            nodes.append(current)
            continue
        if current is None:
            continue
        m = POLY_RE.match(line)
        if m:
            nums = [float(v) for v in m.group(1).split(",") if v.strip()]
            current["polygon"] = list(zip(nums[0::2], nums[1::2]))
        m = POS_RE.match(line)
        if m:
            current["pos"] = (float(m.group(1)), float(m.group(2)))
        m = GATE_RE.match(line)
        if m:
            current["gate_cells"] = [tuple(int(v) for v in pair) for pair in re.findall(r"Vector2i\((-?\d+), (-?\d+)\)", m.group(1))]
    return nodes


def offset_of(nodes: list[dict], path: str) -> tuple[float, float]:
    """Sum of positions along the node path (shapes are authored with parent offsets)."""
    by_path = {n["path"]: n for n in nodes}
    x = y = 0.0
    parts = path.split("/")
    for i in range(1, len(parts) + 1):
        node = by_path.get("/".join(parts[:i]))
        if node:
            x += node["pos"][0]
            y += node["pos"][1]
    return x, y


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scale", type=float, default=1.0, help="output scale relative to map.png")
    args = parser.parse_args()
    nodes = parse_scene(SCENE.read_text(encoding="utf-8"))
    art = Image.open(ART).convert("RGBA")
    out_scale = args.scale
    if out_scale != 1.0:
        art = art.resize((int(art.width * out_scale), int(art.height * out_scale)), Image.LANCZOS)
    k = out_scale / ART_SCALE  # map units -> output pixels
    layer = Image.new("RGBA", art.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)

    def pts(node: dict) -> list[tuple[float, float]]:
        ox, oy = offset_of(nodes, node["path"])
        return [((x + ox) * k, (y + oy) * k) for x, y in node["polygon"]]

    for node in nodes:
        if "polygon" not in node:
            continue
        top = node["path"].split("/")[0]
        if top == "Obstacles":
            draw.polygon(pts(node), fill=(255, 0, 255, 90), outline=(255, 80, 255, 255))
        elif top == "Plateaus":
            draw.polygon(pts(node), fill=(40, 255, 80, 45), outline=(60, 255, 90, 255))
        elif top == "Ramps":
            draw.polygon(pts(node), fill=(255, 230, 40, 70), outline=(255, 230, 40, 255))
    for node in nodes:
        for cell in node.get("gate_cells", []):
            x0, y0 = cell[0] * CELL * k, cell[1] * CELL * k
            draw.rectangle([x0, y0, x0 + CELL * k, y0 + CELL * k], fill=(40, 230, 255, 120), outline=(40, 230, 255, 255))
    for node in nodes:
        if node["type"] == "Marker2D":
            x, y = offset_of(nodes, node["path"])
            r = 6
            draw.ellipse([x * k - r, y * k - r, x * k + r, y * k + r], fill=(255, 255, 255, 230))
            draw.text((x * k + 8, y * k - 6), node["name"], fill=(255, 255, 255, 255))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.alpha_composite(art, layer).save(OUT)
    print(f"overlay -> {OUT}")


if __name__ == "__main__":
    main()
