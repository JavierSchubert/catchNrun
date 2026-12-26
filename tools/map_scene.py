#!/usr/bin/env python3
"""Read a composed match map: <name>_map.tscn + its part scenes (docs/volcano_map.README.md, docs/maps.README.md).

The map scene instances parts (assets/maps/<name>_map/parts/*.tscn) under Plateaus/, Lava/ (lava,
ice, water) and Props/. Each part is authored in its own coordinates around (0, 0); the instance's position and
scale place it on the map (no rotation). The scene holds shapes only; the visible map is the 3D
model built from them (art/blender/terrain.py).

  load_map()  -> MapData with every polygon in map coordinates (0..map size)
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PART_GROUPS = ("Lava", "Props", "Plateaus")

Point = tuple[float, float]


def scene_of(name: str) -> Path:
    """Scene file of a map by its short name: volcano, winter, oasis."""
    return ROOT / f"assets/maps/{name}_map/{name}_map.tscn"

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


def parse_cells(text: str) -> list[tuple[int, int]]:
    return [(int(a), int(b)) for a, b in re.findall(r"Vector2i\((-?\d+), (-?\d+)\)", text)]


@dataclass
class Part:
    name: str  # instance name in the map, e.g. Plateau1
    group: str  # Plateaus / Lava / Props
    scene: Path  # the part scene file
    position: Point  # instance position (map units)
    scale: Point
    polygons: dict[str, list[Point]]  # local polygons: "Top", "Ramp", "Body" (shape parent name)
    meta: dict[str, str] = field(default_factory=dict)  # instance metadata (gate_*)

    def to_map(self, poly: list[Point]) -> list[Point]:
        px, py = self.position
        sx, sy = self.scale
        return [(px + x * sx, py + y * sy) for x, y in poly]


@dataclass
class MapData:
    parts: list[Part]
    obstacles: dict[str, list[list[Point]]]  # map-scene Obstacles/<body> -> polygons (border, generated)
    markers: dict[str, Point]

    def size(self) -> Point:
        """Width and height of the map: the inner edges of its East and South border."""
        return min(x for x, _ in self.obstacles["East"][0]), min(y for _, y in self.obstacles["South"][0])

    def plateaus(self) -> list[Part]:
        return [p for p in self.parts if p.group == "Plateaus"]

    def hazards(self) -> list[list[Point]]:
        """Lava pools and props (map coordinates)."""
        return [p.to_map(p.polygons["Body"]) for p in self.parts if "Body" in p.polygons]


def load_part(scene: Path) -> dict[str, list[Point]]:
    _ext, nodes = parse_tscn(scene.read_text(encoding="utf-8"))
    polygons: dict[str, list[Point]] = {}
    for node in nodes:
        if "polygon" in node:
            ox, oy = offset_in(nodes, node["path"])
            polygons[node["parent"]] = [(x + ox, y + oy) for x, y in node["polygon"]]
    return polygons


def load_map(name: str = "volcano") -> MapData:
    ext, nodes = parse_tscn(scene_of(name).read_text(encoding="utf-8"))
    parts: list[Part] = []
    obstacles: dict[str, list[list[Point]]] = {}
    markers: dict[str, Point] = {}
    for node in nodes:
        parent = node["parent"] or ""
        if node["instance"] and parent in PART_GROUPS:
            if "rotation" in node:
                raise SystemExit(f"{node['path']}: parts must not be rotated (only moved / scaled)")
            path = res_path(ext[node["instance"]])
            parts.append(Part(node["name"], parent, path, node["pos"], node["scale"], load_part(path), node["meta"]))
        elif "polygon" in node and parent.startswith("Obstacles/"):
            ox, oy = offset_in(nodes, node["path"])
            obstacles.setdefault(parent.split("/")[1], []).append([(x + ox, y + oy) for x, y in node["polygon"]])
        elif node["type"] == "Marker2D":
            markers[node["name"]] = offset_in(nodes, node["path"])
    return MapData(parts, obstacles, markers)
