#!/usr/bin/env python3
"""Lay out a new match map: writes assets/maps/<name>_map/ (scene + parts) from a layout below.

  python tools/new_map.py winter      (needs no Godot; then see docs/maps.README.md for the next steps)

This is only the start of a map. Afterwards the scene is the source of truth and can be edited in
Godot (docs/volcano_map.README.md section 3); running this again throws such edits away.

A layout names the plateaus (middle, half size, direction of the ramp in degrees: 0 = east,
90 = south), the pools (lakes, water), the piece in the middle and the props (round obstacles).
Shapes are drawn from a fixed random seed; a plateau whose ramp gate would not work with 2-3
Walls is shifted and turned a little until it does. Spawns, the shop and the mineral deposits are placed on free lowland.
"""
from __future__ import annotations

import math
import random
import sys
from multiprocessing import Pool
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from map_scene import Point, scene_of  # noqa: E402
from map_terrain import band_pieces, gate, main as build_terrain, mouth_of, point_in_poly, poly_line, rails, rim_pieces  # noqa: E402

SIZE = (5760, 3840)
CENTRE = (SIZE[0] / 2, SIZE[1] / 2)
RAMP_WIDTH, RAMP_LENGTH = 212.0, 252.0
SHOP = (CENTRE[0], CENTRE[1] + 300)
HUNTER = (CENTRE[0], CENTRE[1] - 330)
SPAWN_RADIUS = (1010, 640)  # half axes of the ellipse the Runners start on
RUNNERS = 7  # eight players: one Hunter
DEPOSITS = 14
## Free ground kept between two things (px). The Hunter is 80 wide and cliffs have an 80 px band.
GAP = 250.0
PROP_GAP = 130.0

LAYOUTS = {
    "winter": {
        "seed": 24,
        "centre": ("ChristmasTree", 118),
        "pool": "FrozenLake",
        "plateaus": [
            ((930, 740), (430, 270), 55), ((2880, 560), (470, 235), 90), ((4850, 760), (420, 280), 130),
            ((760, 1960), (350, 270), 0), ((5010, 1930), (360, 280), 180),
            ((960, 3110), (430, 265), -60), ((2880, 3290), (480, 235), -90), ((4800, 3110), (440, 260), -125),
        ],
        "pools": [((1880, 350), (240, 135)), ((3880, 3490), (250, 135)), ((1900, 2790), (200, 130)), ((3890, 1100), (210, 130))],
        "props": {"FirTree": (38, 33), "Snowman": (32, 10), "CandyCane": (20, 10)}  # no presents: those are the mineral deposits,
    },
    "oasis": {
        "seed": 7,
        "centre": ("Obelisk", 120),
        "pool": "WaterPool",
        "plateaus": [
            ((780, 700), (380, 280), 45), ((2230, 600), (450, 250), 80), ((4840, 690), (430, 270), 115),
            ((830, 1960), (420, 260), -20), ((4930, 1880), (420, 260), 160),
            ((920, 3150), (430, 260), -65), ((3530, 3240), (450, 250), -100), ((4980, 3140), (380, 280), -135),
        ],
        "pools": [((3500, 360), (150, 230)), ((3790, 1180), (330, 140)), ((2260, 3480), (150, 230)), ((1970, 2660), (330, 140))],
        "props": {"Palm": (24, 22), "Cactus": (26, 16), "RuinColumn": (34, 10), "Boulder": (46, 9)},
    },
}


def blob(rng: random.Random, half: Point, points: int, rough: float) -> list[Point]:
    """A closed, uneven outline around (0, 0), clockwise on the screen."""
    result = []
    for i in range(points):
        angle = math.tau * (i + rng.uniform(-0.2, 0.2)) / points
        reach = rng.uniform(1 - rough, 1 + rough * 0.6)
        result.append((math.cos(angle) * half[0] * reach, math.sin(angle) * half[1] * reach))
    return result


def plateau(rng: random.Random, half: Point, degrees: float) -> tuple[list[Point], list[Point]]:
    """Top and ramp around (0, 0). The mouth of the ramp is an edge of the top."""
    d = (math.cos(math.radians(degrees)), math.sin(math.radians(degrees)))
    side = (-d[1], d[0])
    ## where the ramp leaves an ellipse a little smaller than the outline
    edge = 0.9 / math.hypot(d[0] / half[0], d[1] / half[1])

    def at(along: float, across: float) -> Point:
        return round(d[0] * along + side[0] * across, 1), round(d[1] * along + side[1] * across, 1)

    a, b = at(edge, -RAMP_WIDTH / 2), at(edge, RAMP_WIDTH / 2)
    top = []
    for x, y in blob(rng, half, 13, 0.17):
        along, across = x * d[0] + y * d[1], x * side[0] + y * side[1]
        if along > 0 and abs(across) < RAMP_WIDTH * 0.5 + 70:
            continue  # this point would stand in front of the ramp
        top.append((round(x, 1), round(y, 1)))
    top += [a, b]
    top.sort(key=lambda p: math.atan2(p[1], p[0]))
    return top, [a, b, at(edge + RAMP_LENGTH, RAMP_WIDTH / 2), at(edge + RAMP_LENGTH, -RAMP_WIDTH / 2)]


def moved(poly: list[Point], by: Point) -> list[Point]:
    return [(x + by[0], y + by[1]) for x, y in poly]


def works(top: list[Point], ramp: list[Point]) -> bool:
    """The checks of tools/map_terrain.py: the Hunter can climb it and 2-3 Walls stop him."""
    if (top.index(ramp[0]) + 1) % len(top) != top.index(ramp[1]):
        return False
    m = mouth_of(ramp, top)
    mouth = (ramp[m], ramp[(m + 1) % 4])
    try:
        gate(ramp, m, rim_pieces(top, mouth) + band_pieces(top, mouth, ramp) + rails(ramp, m), top)
    except (ValueError, SystemExit):
        return False
    return True


def working_plateau(seed: int, at: Point, half: Point, degrees: float) -> tuple[Point, list[Point], list[Point]] | None:
    """Middle, top, ramp. Whether the gate works depends on how the ramp lies on the build grid, so
    each try moves the plateau by less than a cell and turns the ramp a little."""
    rng = random.Random(seed)
    for _ in range(40):
        middle = at[0] + rng.randint(-32, 32), at[1] + rng.randint(-32, 32)
        top, ramp = plateau(rng, half, degrees + rng.uniform(-14, 14))
        if works(moved(top, middle), moved(ramp, middle)):
            return middle, top, ramp
    return None


def circle(at: Point, radius: float) -> list[Point]:
    return [(at[0] + math.cos(math.tau * i / 8) * radius, at[1] + math.sin(math.tau * i / 8) * radius) for i in range(8)]


def distance(p: Point, poly: list[Point]) -> float:
    if point_in_poly(p, poly):
        return 0.0
    best = math.inf
    for (ax, ay), (bx, by) in zip(poly, poly[1:] + poly[:1]):
        dx, dy = bx - ax, by - ay
        t = min(1.0, max(0.0, ((p[0] - ax) * dx + (p[1] - ay) * dy) / max(dx * dx + dy * dy, 1e-9)))
        best = min(best, math.hypot(p[0] - ax - dx * t, p[1] - ay - dy * t))
    return best


def between(a: list[Point], b: list[Point]) -> float:
    return min([distance(p, b) for p in a] + [distance(p, a) for p in b])


def snake(name: str) -> str:
    return "".join("_" + c.lower() if c.isupper() else c for c in name).strip("_")


def body(name: str, poly: list[Point]) -> str:
    return (f'[gd_scene format=3]\n\n[node name="{name}" type="Node2D"]\n\n[node name="Body" type="StaticBody2D" parent="."]\n'
            f'collision_layer = 2\ncollision_mask = 0\n\n[node name="Shape" type="CollisionPolygon2D" parent="Body"]\n{poly_line(poly)}\n')


def plateau_scene(name: str, top: list[Point], ramp: list[Point]) -> str:
    text = f'[gd_scene format=3]\n\n[node name="{name}" type="Node2D"]\n'
    for area, poly in (("Top", top), ("Ramp", ramp)):
        text += (f'\n[node name="{area}" type="Area2D" parent="."]\ncollision_layer = 0\ncollision_mask = 0\nmonitoring = false\n'
                 f'monitorable = false\n\n[node name="Shape" type="CollisionPolygon2D" parent="{area}"]\n{poly_line(poly)}\n')
    return text


def main(name: str) -> None:
    layout = LAYOUTS[name]
    rng = random.Random(layout["seed"])
    scene = scene_of(name)
    parts = scene.parent / "parts"
    parts.mkdir(parents=True, exist_ok=True)
    files: dict[str, str] = {}  # part file -> text
    placed: dict[str, list[tuple[str, str, Point]]] = {"Lava": [], "Props": [], "Plateaus": []}
    solid: list[tuple[str, list[Point]]] = []

    def place(group: str, node: str, file: str, text: str, at: Point) -> None:
        files[file] = text
        placed[group].append((node, file, at))

    centre_name, radius = layout["centre"]
    place("Props", centre_name, snake(centre_name), body(centre_name, circle((0, 0), radius)), CENTRE)
    solid.append((centre_name, circle(CENTRE, radius)))
    with Pool() as pool:
        shapes = pool.starmap(working_plateau, [(layout["seed"] * 100 + i, *p) for i, p in enumerate(layout["plateaus"], start=1)], 1)
    for i, shape in enumerate(shapes, start=1):
        if shape is None:
            raise SystemExit(f"Plateau{i}: no shape with a working gate; move it or turn its ramp")
        at, top, ramp = shape
        place("Plateaus", f"Plateau{i}", f"plateau_{i}", plateau_scene(f"Plateau{i}", top, ramp), at)
        solid += [(f"Plateau{i}", moved(top, at)), (f"Ramp{i}", moved(ramp, at))]
    for i, (at, half) in enumerate(layout["pools"], start=1):
        poly = blob(rng, half, 9, 0.12)
        node = f"{layout['pool']}{i}"
        place("Lava", node, snake(layout["pool"]) + f"_{i}", body(node, poly), at)
        solid.append((node, moved(poly, at)))
    for i, (a, pa) in enumerate(solid):
        for b, pb in solid[i + 1:]:
            if a[-1:] == b[-1:] and {a[:-1], b[:-1]} == {"Plateau", "Ramp"}:
                continue
            if between(pa, pb) < GAP:
                raise SystemExit(f"{a} and {b} are only {between(pa, pb):.0f} px apart (at least {GAP:.0f})")

    spawns = [(CENTRE[0] + math.cos(a) * SPAWN_RADIUS[0], CENTRE[1] + math.sin(a) * SPAWN_RADIUS[1])
              for a in (math.pi / 2 + math.tau * (i + 0.5) / RUNNERS for i in range(RUNNERS))]
    markers = [("Shop", SHOP, 330.0), ("Hunter", HUNTER, 130.0), *((f"Player{i}", p, 110.0) for i, p in enumerate(spawns, start=1))]
    for label, p, free in markers:
        for other, poly in solid:
            ## the shop only has to stand clear of the middle, not keep its whole sanctuary free of it
            if distance(p, poly) < (100.0 if other == centre_name else free):
                raise SystemExit(f"{label} is too close to {other}")

    def free_spot(clear: float, taken: list[Point], apart: float) -> Point | None:
        """The best of some random places: far from the edge, from solid things and from `taken`."""
        best, best_distance = None, apart
        for _ in range(60):
            p = (rng.uniform(110, SIZE[0] - 110), rng.uniform(110, SIZE[1] - 110))
            if any(distance(p, poly) < clear for _, poly in solid) or any(math.dist(p, m) < f + 40 for _, m, f in markers):
                continue
            nearest = min((math.dist(p, q) for q in taken), default=1e9)
            if nearest > best_distance:
                best, best_distance = p, nearest
        return best

    deposits: list[Point] = []
    while len(deposits) < DEPOSITS:
        p = free_spot(190.0, deposits + [CENTRE, CENTRE], 500.0)
        if p is None:
            raise SystemExit("no room for the deposits")
        deposits.append((round(p[0]), round(p[1])))
    solid += [("Deposit", circle(p, 34)) for p in deposits]
    taken: list[Point] = []
    for kind, (radius, count) in layout["props"].items():
        for i in range(1, count + 1):
            ## the ramps stay open: their foot is part of `solid`, props keep a Hunter's width away
            p = free_spot(radius + PROP_GAP + 80, taken, 190.0)
            if p is None:
                print(f"no room for {kind}{i}")
                continue
            taken.append(p)
            place("Props", f"{kind}{i}", snake(kind), body(kind, circle((0, 0), radius)), (round(p[0]), round(p[1])))

    root = f"{name.capitalize()}Map"
    text = '[gd_scene format=3]\n\n[ext_resource type="Script" uid="uid://jta5hvqlpv60" path="res://src/maps/arena_map.gd" id="1_script"]\n'
    for file in files:
        text += f'[ext_resource type="PackedScene" path="res://assets/maps/{name}_map/parts/{file}.tscn" id="p_{file}"]\n'
    text += f'\n[node name="{root}" type="Node2D"]\nscript = ExtResource("1_script")\n'
    for group, items in placed.items():
        text += f'\n[node name="{group}" type="Node2D" parent="."]\n'
        for node, file, (x, y) in items:
            text += f'\n[node name="{node}" parent="{group}" instance=ExtResource("p_{file}")]\nposition = Vector2({x:g}, {y:g})\n'
    text += '\n[node name="Obstacles" type="Node2D" parent="."]\n'
    w, h = SIZE
    for side, (x0, y0, x1, y1) in {"North": (-25, -25, w + 25, 0), "South": (-25, h, w + 25, h + 25), "West": (-25, 0, 0, h), "East": (w, 0, w + 25, h)}.items():
        text += (f'\n[node name="{side}" type="StaticBody2D" parent="Obstacles"]\ncollision_layer = 2\ncollision_mask = 0\n'
                 f'\n[node name="Shape" type="CollisionPolygon2D" parent="Obstacles/{side}"]\n{poly_line([(x0, y0), (x1, y0), (x1, y1), (x0, y1)])}\n')
    text += '\n[node name="Spawns" type="Node2D" parent="."]\n'
    marker = '\n[node name="{}" type="Marker2D" parent="{}"]\nposition = Vector2({:g}, {:g})\n'
    for i, (x, y) in enumerate(spawns, start=1):
        text += marker.format(f"Player{i}", "Spawns", round(x), round(y))
    text += marker.format("Hunter", "Spawns", *HUNTER) + marker.format("ShopSpot", ".", *SHOP)
    text += '\n[node name="Deposits" type="Node2D" parent="."]\n'
    for i, (x, y) in enumerate(deposits, start=1):
        text += marker.format(f"Deposit{i}", "Deposits", x, y)

    for old in parts.glob("*.tscn"):
        old.unlink()
    for file, part in files.items():
        (parts / f"{file}.tscn").write_text(part, encoding="utf-8", newline="\n")
    scene.write_text(text, encoding="utf-8", newline="\n")
    build_terrain(name)


if __name__ == "__main__":
    if sys.argv[1:2] == [] or sys.argv[1] not in LAYOUTS:
        raise SystemExit(f"usage: new_map.py {'|'.join(LAYOUTS)}")
    main(sys.argv[1])
