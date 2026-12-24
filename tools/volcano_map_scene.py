#!/usr/bin/env python3
"""Read the composed Volcano map: volcano_map.tscn + its part scenes (docs/volcano_map.README.md).

The map scene instances parts (assets/maps/volcano_map/parts/*.tscn) under Plateaus/, Lava/ and
Props/. Each part is authored in its own coordinates around (0, 0); the instance's position and
scale place it on the map (no rotation). metadata/art_origin on a part's root is where (0, 0) sat in
the original painting: the art tool cuts the part's image there.

  load_map()      -> MapData with every polygon in map coordinates (0..4608 x 0..3072)
  compose_art(k)  -> the map image (ground + parts) at k output px per map unit, like the game draws it
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SCENE = ROOT / "assets/maps/volcano_map/volcano_map.tscn"
PARTS_DIR = ROOT / "assets/maps/volcano_map/parts"
ART_SCALE = 1.25  # map units per pixel of the part images (the ground has its own scale)
PART_GROUPS = ("Lava", "Props", "Plateaus")

Point = tuple[float, float]

NODE_RE = re.compile(r'^\[node name="([^"]+)"(?: type="([^"]+)")?(?: parent="([^"]*)")?(?: instance=ExtResource\("([^"]+)"\))?')
EXT_RE = re.compile(r'^\[ext_resource type="([^"]+)"(?: uid="[^"]*")? path="res://([^"]+)" id="([^"]+)"\]')
VEC_RE = r"Vector2\(([-0-9.e]+), ([-0-9.e]+)\)"


def res_path(rel: str) -> Path:
    return ROOT / rel


def parse_tscn(text: str) -> tuple[dict[str, str], list[dict]]:
    """ext_resource id -> res path (relative), and the nodes in file order with their properties."""
    ext: dict[str, str] = {}
    nodes: list[dict] = []
    current: dict | None = None
    for line in text.splitlines():
        m = EXT_RE.match(line)
        if m:
            ext[m.group(3)] = m.group(2)
            continue
        m = NODE_RE.match(line)
        if m:
            name, kind, parent, inst = m.groups()
            ## Godot node paths: the root has no parent, its children have parent ".".
            path = "." if parent is None else (name if parent == "." else f"{parent}/{name}")
            current = {"name": name, "type": kind or "", "parent": parent, "path": path, "instance": inst,
                       "pos": (0.0, 0.0), "scale": (1.0, 1.0), "meta": {}}
            nodes.append(current)
            continue
        if current is None or line.startswith("["):
            if line.startswith("["):
                current = None
            continue
        if line.startswith("polygon = PackedVector2Array("):
            nums = [float(v) for v in line[len("polygon = PackedVector2Array("):-1].split(",") if v.strip()]
            current["polygon"] = list(zip(nums[0::2], nums[1::2]))
        elif m := re.match(r"^position = " + VEC_RE, line):
            current["pos"] = (float(m.group(1)), float(m.group(2)))
        elif m := re.match(r"^scale = " + VEC_RE, line):
            current["scale"] = (float(m.group(1)), float(m.group(2)))
        elif line.startswith("rotation = "):
            current["rotation"] = float(line.split("=")[1])
        elif line.startswith("metadata/"):
            key, value = line[len("metadata/"):].split(" = ", 1)
            current["meta"][key] = value
        elif line.startswith("texture = ExtResource("):
            current["texture"] = line.split('"')[1]
    return ext, nodes


def offset_in(nodes: list[dict], path: str) -> Point:
    """Sum of the positions of the ancestors of `path` (and the node itself) inside one scene."""
    by_path = {n["path"]: n for n in nodes}
    x = y = 0.0
    parts = path.split("/")
    for i in range(1, len(parts) + 1):
        node = by_path.get("/".join(parts[:i]))
        if node:
            x += node["pos"][0]
            y += node["pos"][1]
    return x, y


def parse_vec(text: str) -> Point:
    m = re.search(VEC_RE, text)
    return float(m.group(1)), float(m.group(2))


def parse_cells(text: str) -> list[tuple[int, int]]:
    return [(int(a), int(b)) for a, b in re.findall(r"Vector2i\((-?\d+), (-?\d+)\)", text)]


@dataclass
class Part:
    name: str  # instance name in the map, e.g. Plateau1
    group: str  # Plateaus / Lava / Props
    scene: Path  # the part scene file
    position: Point  # instance position (map units)
    scale: Point
    art_origin: Point  # where the part's (0, 0) sits in the original painting (map units)
    polygons: dict[str, list[Point]]  # local polygons: "Top", "Ramp", "Body" (shape parent name)
    art: Path | None  # the part image
    art_offset: Point  # Art sprite position inside the part
    meta: dict[str, str] = field(default_factory=dict)  # instance metadata (gate_*)

    def to_map(self, poly: list[Point]) -> list[Point]:
        px, py = self.position
        sx, sy = self.scale
        return [(px + x * sx, py + y * sy) for x, y in poly]

    def to_painting(self, poly: list[Point]) -> list[Point]:
        ox, oy = self.art_origin
        return [(ox + x, oy + y) for x, y in poly]


@dataclass
class MapData:
    parts: list[Part]
    obstacles: dict[str, list[list[Point]]]  # map-scene Obstacles/<body> -> polygons (border, generated)
    markers: dict[str, Point]
    ground: Path
    ground_scale: Point = (1.25, 1.25)  # the Ground sprite's scale (map units per ground.png px)

    def plateaus(self) -> list[Part]:
        return [p for p in self.parts if p.group == "Plateaus"]

    def hazards(self) -> list[list[Point]]:
        """Lava pools and props (map coordinates)."""
        return [p.to_map(p.polygons["Body"]) for p in self.parts if "Body" in p.polygons]


def load_part(scene: Path) -> tuple[Point, dict[str, list[Point]], str | None, Point]:
    ext, nodes = parse_tscn(scene.read_text(encoding="utf-8"))
    root = nodes[0]
    origin = parse_vec(root["meta"].get("art_origin", "Vector2(0, 0)"))
    polygons: dict[str, list[Point]] = {}
    art, art_offset = None, (0.0, 0.0)
    for node in nodes:
        if "polygon" in node:
            ox, oy = offset_in(nodes, node["path"])
            polygons[node["parent"]] = [(x + ox, y + oy) for x, y in node["polygon"]]
        if node["name"] == "Art" and "texture" in node:
            art = ext[node["texture"]]
            art_offset = node["pos"]
    return origin, polygons, art, art_offset


def load_map(scene: Path = SCENE) -> MapData:
    ext, nodes = parse_tscn(scene.read_text(encoding="utf-8"))
    parts: list[Part] = []
    obstacles: dict[str, list[list[Point]]] = {}
    markers: dict[str, Point] = {}
    ground, ground_scale = None, (1.25, 1.25)
    for node in nodes:
        parent = node["parent"] or ""
        if node["instance"] and parent in PART_GROUPS:
            if "rotation" in node:
                raise SystemExit(f"{node['path']}: parts must not be rotated (only moved / scaled)")
            path = res_path(ext[node["instance"]])
            origin, polygons, art, art_offset = load_part(path)
            parts.append(Part(node["name"], parent, path, node["pos"], node["scale"], origin, polygons,
                              res_path(art) if art else None, art_offset, node["meta"]))
        elif "polygon" in node and parent.startswith("Obstacles/"):
            ox, oy = offset_in(nodes, node["path"])
            obstacles.setdefault(parent.split("/")[1], []).append([(x + ox, y + oy) for x, y in node["polygon"]])
        elif node["type"] == "Marker2D":
            markers[node["name"]] = offset_in(nodes, node["path"])
        elif node["name"] == "Ground" and "texture" in node:
            ground = res_path(ext[node["texture"]])
            ground_scale = node["scale"]
    return MapData(parts, obstacles, markers, ground, ground_scale)


def compose_art(k: float, data: MapData | None = None) -> Image.Image:
    """The map as the game draws it (ground, then lava, props, plateaus) at k px per map unit."""
    data = data or load_map()
    ground = Image.open(data.ground).convert("RGBA")
    size = (round(ground.width * data.ground_scale[0] * k), round(ground.height * data.ground_scale[1] * k))
    canvas = ground.resize(size, Image.LANCZOS)
    for group in PART_GROUPS:
        for part in data.parts:
            if part.group != group or part.art is None or not part.art.exists():
                continue
            img = Image.open(part.art).convert("RGBA")
            w = img.width * ART_SCALE * part.scale[0] * k
            h = img.height * ART_SCALE * part.scale[1] * k
            cx = (part.position[0] + part.art_offset[0] * part.scale[0]) * k
            cy = (part.position[1] + part.art_offset[1] * part.scale[1]) * k
            img = img.resize((max(round(w), 1), max(round(h), 1)), Image.LANCZOS)
            canvas.alpha_composite(img, (round(cx - w / 2), round(cy - h / 2)))
    return canvas
