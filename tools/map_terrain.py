#!/usr/bin/env python3
"""Generate a match map's derived terrain collision from its plateau and ramp shapes (WP-38 B).

Source of truth: the plateau parts placed in assets/maps/<name>_map/<name>_map.tscn (map
coordinates, read through tools/map_scene.py, so a moved or scaled
part counts where it stands now):
  Plateaus/PlateauN -> parts/plateau_N.tscn  Top/Shape: walkable plateau top (traced over the art)
                                             Ramp/Shape: the stairs; the edge whose two points are
                                             plateau vertices is the mouth
  Lava/*, Props/*    their Body shapes (lava, the spire) count as obstacles for the door check.

Run it after moving or scaling a plateau (tests/maps/arena_maps_test fails until you do).

Generated (replaced on every run, so the script is idempotent):
  Obstacles/CliffN          the thin rim (RIM px, centred on the outline) along every plateau
                            edge except the ramp mouth.
  Obstacles/BandN           solid band around plateau N outside its rim: BAND px along every
                            outline edge (+ corner wedges) and CLIFF_HEIGHT px straight down under
                            the south-facing edges (the visible cliff face). Units cannot stand
                            right under / next to the rim, so the Hunter's melee (82 px + body)
                            never reaches structures on the plateau from below. Clipped to leave
                            the ramp free.
  Obstacles/RailN           the ramp's two side rails (entry only from the bottom).
  (Obstacles/PostN          removed 2026-12-02: gate posts narrowed small ramps so much that the
                            Hunter could not climb an OPEN ramp. Without posts the gaps left at
                            the ends of a full gate line are < one cell (64 px): the Hunter
                            (80 px) never fits, a Runner (44 px) may. Old Post bodies are deleted.)
  Plateaus/PlateauN metadata  gate_cells (Array of Vector2i build cells, 48 px grid whose origin is
                            the map's top-left = PlateauMap.world_bounds().position) and gate_axis: the
                            shortest straight Wall "row" / "column" across the ramp, or for a
                            diagonal ramp a 4-connected "stairs" line (consecutive cells share an
                            edge, so one missing cell still leaves only a 48 px hole).

  python tools/map_terrain.py           (volcano)
  python tools/map_terrain.py winter
"""
from __future__ import annotations

import math
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from map_scene import load_map, scene_of  # noqa: E402

CELL = 64.0  # ConstructionManager.CELL_SIZE
BAND = 80.0
CLIFF_HEIGHT = 80.0  # the visible cliff face at art x2.5
RAIL = 16.0
GENERATED_PREFIXES = ("Cliff", "Band", "Rail", "Post")
RIM = 16.0  # thickness of the rim line along the plateau outline

Point = tuple[float, float]


# --- tscn helpers -------------------------------------------------------------------------

def split_blocks(text: str) -> tuple[str, list[str]]:
    """Header (gd_scene + ext/sub resources) and one string per [node] block."""
    idx = text.index("[node ")
    header, rest = text[:idx], text[idx:]
    parts = re.split(r"(?m)^(?=\[node )", rest)
    return header, [p for p in parts if p.strip()]


def block_name(block: str) -> tuple[str, str]:
    m = re.match(r'\[node name="([^"]+)"(?: type="[^"]+")?(?: parent="([^"]*)")?', block)
    return m.group(1), (m.group(2) or "")


def block_polygon(block: str) -> list[Point]:
    m = re.search(r"(?m)^polygon = PackedVector2Array\(([^)]*)\)", block)
    nums = [float(v) for v in m.group(1).split(",")]
    return list(zip(nums[0::2], nums[1::2]))


def fmt(v: float) -> str:
    r = round(v, 2)
    return str(int(r)) if r == int(r) else str(r)


def poly_line(points: list[Point]) -> str:
    return "polygon = PackedVector2Array(" + ", ".join(f"{fmt(x)}, {fmt(y)}" for x, y in points) + ")"


# --- geometry -----------------------------------------------------------------------------

def signed_area(poly: list[Point]) -> float:
    return 0.5 * sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1]
                     for i in range(len(poly)))


def outward_normal(a: Point, b: Point, ccw: bool) -> Point:
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy) or 1.0
    # Godot / screen coordinates: y down. A polygon with positive signed area runs clockwise on
    # screen, and the outward normal of its edge a->b is (dy, -dx); otherwise (-dy, dx).
    nx, ny = (dy / length, -dx / length) if ccw else (-dy / length, dx / length)
    return nx, ny


def point_in_poly(p: Point, poly: list[Point]) -> bool:
    x, y = p
    inside = False
    n = len(poly)
    for i in range(n):
        (x1, y1), (x2, y2) = poly[i], poly[(i + 1) % n]
        if (y1 > y) != (y2 > y):
            if x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
                inside = not inside
    return inside


def clip_halfplane(poly: list[Point], a: Point, b: Point, keep_left: bool) -> list[Point]:
    """Sutherland–Hodgman: keep the part of `poly` on one side of the line a->b."""
    def side(p: Point) -> float:
        return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])

    def inside(p: Point) -> bool:
        s = side(p)
        return s <= 1e-9 if keep_left else s >= -1e-9

    out: list[Point] = []
    n = len(poly)
    for i in range(n):
        cur, nxt = poly[i], poly[(i + 1) % n]
        cin, nin = inside(cur), inside(nxt)
        if cin:
            out.append(cur)
        if cin != nin:
            sc, sn = side(cur), side(nxt)
            t = sc / (sc - sn)
            out.append((cur[0] + t * (nxt[0] - cur[0]), cur[1] + t * (nxt[1] - cur[1])))
    return out


def clip_convex(subject: list[Point], clipper: list[Point]) -> list[Point]:
    """subject ∩ convex clipper."""
    ccw = signed_area(clipper) > 0
    out = subject
    for i in range(len(clipper)):
        if not out:
            break
        out = clip_halfplane(out, clipper[i], clipper[(i + 1) % len(clipper)], keep_left=not ccw)
    return out


def minus_convex(subject: list[Point], hole: list[Point]) -> list[list[Point]]:
    """subject minus convex `hole`, as (overlapping) convex pieces; [] when nothing is left."""
    if not clip_convex(subject, hole):
        return [subject]
    ccw = signed_area(hole) > 0
    pieces = []
    for i in range(len(hole)):
        piece = clip_halfplane(subject, hole[i], hole[(i + 1) % len(hole)], keep_left=ccw)
        if len(piece) >= 3 and abs(signed_area(piece)) > 1.0:
            pieces.append(piece)
    return pieces


def grow(poly: list[Point], amount: float) -> list[Point]:
    cx = sum(p[0] for p in poly) / len(poly)
    cy = sum(p[1] for p in poly) / len(poly)
    out = []
    for x, y in poly:
        dx, dy = x - cx, y - cy
        d = math.hypot(dx, dy) or 1.0
        out.append((x + dx / d * amount, y + dy / d * amount))
    return out


def crossings(poly: list[Point], value: float, axis: int) -> list[tuple[float, int]]:
    """(coordinate on the other axis, edge index) where the line axis=value crosses the polygon."""
    hits = []
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        if (a[axis] > value) != (b[axis] > value):
            t = (value - a[axis]) / (b[axis] - a[axis])
            hits.append((a[1 - axis] + t * (b[1 - axis] - a[1 - axis]), i))
    return sorted(hits)


# --- generation ---------------------------------------------------------------------------

def mouth_of(ramp: list[Point], plateau: list[Point]) -> int:
    """Index i of the ramp edge ramp[i]->ramp[i+1] whose ends are plateau vertices."""
    def on_plateau(p: Point) -> bool:
        return any(math.hypot(p[0] - q[0], p[1] - q[1]) < 1.0 for q in plateau)

    for i in range(len(ramp)):
        if on_plateau(ramp[i]) and on_plateau(ramp[(i + 1) % len(ramp)]):
            return i
    raise ValueError("ramp has no mouth on its plateau")


def rim_pieces(plateau: list[Point], mouth: tuple[Point, Point]) -> list[list[Point]]:
    ccw = signed_area(plateau) > 0
    n = len(plateau)
    pieces = []
    for i in range(n):
        a, b = plateau[i], plateau[(i + 1) % n]
        if {a, b} == {mouth[0], mouth[1]}:
            continue
        nx, ny = outward_normal(a, b, ccw)
        h = RIM / 2.0
        pieces.append([(a[0] - nx * h, a[1] - ny * h), (b[0] - nx * h, b[1] - ny * h),
                       (b[0] + nx * h, b[1] + ny * h), (a[0] + nx * h, a[1] + ny * h)])
    return pieces


def band_pieces(plateau: list[Point], mouth: tuple[Point, Point], ramp: list[Point]) -> list[list[Point]]:
    ccw = signed_area(plateau) > 0
    n = len(plateau)
    pieces: list[list[Point]] = []
    mouth_set = {mouth[0], mouth[1]}
    normals = []
    for i in range(n):
        a, b = plateau[i], plateau[(i + 1) % n]
        normals.append(outward_normal(a, b, ccw))
    for i in range(n):
        a, b = plateau[i], plateau[(i + 1) % n]
        if {a, b} == mouth_set:
            continue
        nx, ny = normals[i]
        pieces.append([a, b, (b[0] + nx * BAND, b[1] + ny * BAND), (a[0] + nx * BAND, a[1] + ny * BAND)])
        if ny > 0.2:  # south-facing: the cliff face below the rim
            pieces.append([a, b, (b[0], b[1] + CLIFF_HEIGHT), (a[0], a[1] + CLIFF_HEIGHT)])
    for i in range(n):
        v = plateau[i]
        if v in mouth_set:
            continue
        prev_n, next_n = normals[i - 1], normals[i]
        # Convex corner (seen from outside): the outward normals diverge -> wedge gap to fill.
        cross = prev_n[0] * next_n[1] - prev_n[1] * next_n[0]
        convex = cross > 0 if ccw else cross < 0
        if convex:
            pieces.append([v, (v[0] + prev_n[0] * BAND, v[1] + prev_n[1] * BAND),
                           (v[0] + next_n[0] * BAND, v[1] + next_n[1] * BAND)])
    # Keep the ramp (slightly grown, so the rails sit on free ground) clear.
    hole = grow(ramp, 2.0)
    out: list[list[Point]] = []
    for piece in pieces:
        out.extend(minus_convex(piece, hole))
    return out


def rails(ramp: list[Point], mouth_index: int) -> list[list[Point]]:
    ccw = signed_area(ramp) > 0
    n = len(ramp)
    sides = [(mouth_index + 1) % n, (mouth_index + 3) % n]  # the two edges next to the mouth
    out = []
    for i in sides:
        a, b = ramp[i], ramp[(i + 1) % n]
        nx, ny = outward_normal(a, b, ccw)
        dx, dy = b[0] - a[0], b[1] - a[1]
        d = math.hypot(dx, dy)
        ex, ey = dx / d * RAIL, dy / d * RAIL  # run a little past both ends
        a2, b2 = (a[0] - ex, a[1] - ey), (b[0] + ex, b[1] + ey)
        out.append([a2, b2, (b2[0] + nx * RAIL, b2[1] + ny * RAIL), (a2[0] + nx * RAIL, a2[1] + ny * RAIL)])
    return out


def cell_square(cell: tuple[int, int]) -> list[Point]:
    x0, y0 = cell[0] * CELL, cell[1] * CELL
    return [(x0, y0), (x0 + CELL, y0), (x0 + CELL, y0 + CELL), (x0, y0 + CELL)]


def split_cells(ramp: list[Point], line_cells: list[tuple[int, int]]) -> tuple[list[tuple[int, int]], list[list[Point]]]:
    """Cells fully inside the ramp become Wall cells; the ramp part of the others becomes a post."""
    walls, posts = [], []
    grown = grow(ramp, 2.0)
    for cell in line_cells:
        square = cell_square(cell)
        if all(point_in_poly(p, ramp) for p in square):
            walls.append(cell)
            continue
        piece = clip_convex(square, grown)
        if len(piece) >= 3 and abs(signed_area(piece)) > 1.0:
            posts.append(piece)
    return walls, posts


def straight_lines(ramp: list[Point], mouth_index: int) -> list[tuple[str, list[tuple[int, int]], float]]:
    """Every row / column that only crosses the two side edges: (axis, Wall cells, depth), depth
    = distance of the line from the mouth along the ramp axis (0 = at the mouth)."""
    n = len(ramp)
    side_edges = {(mouth_index + 1) % n, (mouth_index + 3) % n}
    out = []
    for axis_name, axis in (("row", 1), ("column", 0)):
        lo = min(p[axis] for p in ramp)
        hi = max(p[axis] for p in ramp)
        mouth_mid = (ramp[mouth_index][axis] + ramp[(mouth_index + 1) % n][axis]) / 2.0
        for line in range(int(lo // CELL), int(hi // CELL) + 1):
            a0, a1 = line * CELL, (line + 1) * CELL
            spans = []
            for probe in (a0 + 1.0, a1 - 1.0):
                hits = crossings(ramp, probe, axis)
                if len(hits) != 2 or {h[1] for h in hits} != side_edges:
                    spans = []
                    break
                spans.append((hits[0][0], hits[1][0]))
            if not spans:
                continue
            k0 = int(math.floor(min(sp[0] for sp in spans) / CELL))
            k1 = int(math.floor(max(sp[1] for sp in spans) / CELL))
            cells = [((k, line) if axis_name == "row" else (line, k)) for k in range(k0, k1 + 1)]
            walls, _ = split_cells(ramp, cells)
            if walls:
                out.append((axis_name, walls, abs((a0 + a1) / 2.0 - mouth_mid)))
    return out


def raster_4(p: Point, q: Point) -> list[tuple[int, int]]:
    """4-connected cells along the segment p->q (consecutive cells share an edge)."""
    x, y = int(math.floor(p[0] / CELL)), int(math.floor(p[1] / CELL))
    x_end, y_end = int(math.floor(q[0] / CELL)), int(math.floor(q[1] / CELL))
    dx, dy = q[0] - p[0], q[1] - p[1]
    step_x = 1 if dx > 0 else -1
    step_y = 1 if dy > 0 else -1
    t_dx = abs(CELL / dx) if dx else math.inf
    t_dy = abs(CELL / dy) if dy else math.inf
    next_x = ((x + (step_x > 0)) * CELL - p[0]) / dx if dx else math.inf
    next_y = ((y + (step_y > 0)) * CELL - p[1]) / dy if dy else math.inf
    cells = [(x, y)]
    while (x, y) != (x_end, y_end) and len(cells) < 400:
        if next_x < next_y:
            x += step_x
            next_x += t_dx
        else:
            y += step_y
            next_y += t_dy
        cells.append((x, y))
    return cells


def line_hit(origin: Point, direction: Point, a: Point, b: Point) -> Point:
    """Intersection of the infinite line origin+t*direction with the infinite line a-b."""
    ex, ey = b[0] - a[0], b[1] - a[1]
    denom = direction[0] * ey - direction[1] * ex
    t = ((a[0] - origin[0]) * ey - (a[1] - origin[1]) * ex) / denom
    return origin[0] + t * direction[0], origin[1] + t * direction[1]


def stair_line(ramp: list[Point], mouth_index: int, fraction: float = 0.4):
    """Fallback for diagonal ramps: a 4-connected staircase across the ramp, perpendicular to
    its run, `fraction` of the way down from the mouth."""
    n = len(ramp)
    m0, m1 = ramp[mouth_index], ramp[(mouth_index + 1) % n]
    b0, b1 = ramp[(mouth_index + 2) % n], ramp[(mouth_index + 3) % n]
    mouth_mid = ((m0[0] + m1[0]) / 2.0, (m0[1] + m1[1]) / 2.0)
    bottom_mid = ((b0[0] + b1[0]) / 2.0, (b0[1] + b1[1]) / 2.0)
    run = (bottom_mid[0] - mouth_mid[0], bottom_mid[1] - mouth_mid[1])
    centre = (mouth_mid[0] + run[0] * fraction, mouth_mid[1] + run[1] * fraction)
    cross_dir = (-run[1], run[0])
    side_a = (ramp[(mouth_index + 1) % n], ramp[(mouth_index + 2) % n])
    side_b = (ramp[(mouth_index + 3) % n], ramp[mouth_index])
    p = line_hit(centre, cross_dir, *side_a)
    q = line_hit(centre, cross_dir, *side_b)
    length = math.hypot(q[0] - p[0], q[1] - p[1])
    ux, uy = (q[0] - p[0]) / length, (q[1] - p[1]) / length
    p = (p[0] - ux * CELL, p[1] - uy * CELL)
    q = (q[0] + ux * CELL, q[1] + uy * CELL)
    walls, posts = split_cells(ramp, raster_4(p, q))
    return ("stairs", walls, posts)


RUNNER_RADIUS = 22.0  # balance/units/runner.tres body_radius
HUNTER_RADIUS = 40.0  # balance/units/hunter.tres body_radius
PASS_STEP = 4.0
## Safety margin for the gate checks: a door must pass a Runner MARGIN px fatter, and a closed
## gate / door must stop a Hunter MARGIN px thinner, so no door works only "just about".
MARGIN = 4.0


def seg_distance(p: Point, a: Point, b: Point) -> float:
    abx, aby = b[0] - a[0], b[1] - a[1]
    t = ((p[0] - a[0]) * abx + (p[1] - a[1]) * aby) / ((abx * abx + aby * aby) or 1.0)
    t = max(0.0, min(1.0, t))
    return math.hypot(p[0] - (a[0] + t * abx), p[1] - (a[1] + t * aby))


def rect_distance(p: Point, cell: tuple[int, int]) -> float:
    x0, y0 = cell[0] * CELL, cell[1] * CELL
    dx = max(x0 - p[0], 0.0, p[0] - (x0 + CELL))
    dy = max(y0 - p[1], 0.0, p[1] - (y0 + CELL))
    return math.hypot(dx, dy)


def passable(ramp: list[Point], mouth_index: int, walls: list[tuple[int, int]], radius: float,
             obstacles: list[list[Point]], plateau: list[Point], terrain: dict | None = None) -> bool:
    """`terrain` remembers what is free of `obstacles` between calls that differ only in `walls`.
    Can a circle of `radius` get from the lowland below the ramp onto the plateau, past
    `walls` and the terrain `obstacles` (rims, bands, rails, lava) around the ramp? Geometric
    twin of the physics flood fill in tests/maps/arena_maps_test, limited to the ramp area."""
    n = len(ramp)
    mouth = (ramp[mouth_index], ramp[(mouth_index + 1) % n])
    bottom = (ramp[(mouth_index + 2) % n], ramp[(mouth_index + 3) % n])
    margin = 160.0
    xs = [p[0] for p in ramp]
    ys = [p[1] for p in ramp]
    x0, y0 = min(xs) - margin, min(ys) - margin
    x1, y1 = max(xs) + margin, max(ys) + margin
    near = []
    for poly in obstacles:
        px = [q[0] for q in poly]
        py = [q[1] for q in poly]
        if max(px) + radius >= x0 and min(px) - radius <= x1 and max(py) + radius >= y0 and min(py) - radius <= y1:
            near.append(poly)
    cols = int((x1 - x0) / PASS_STEP) + 1
    rows = int((y1 - y0) / PASS_STEP) + 1

    terrain = {} if terrain is None else terrain

    def open_ground(p: Point) -> bool:
        for poly in near:
            if point_in_poly(p, poly):
                return False
            for k in range(len(poly)):
                if seg_distance(p, poly[k], poly[(k + 1) % len(poly)]) < radius:
                    return False
        return True

    def free(p: Point) -> bool:
        if any(rect_distance(p, c) < radius for c in walls):
            return False
        if (radius, p) not in terrain:
            terrain[(radius, p)] = open_ground(p)
        return terrain[(radius, p)]

    bottom_mid = ((bottom[0][0] + bottom[1][0]) / 2.0, (bottom[0][1] + bottom[1][1]) / 2.0)
    mouth_mid = ((mouth[0][0] + mouth[1][0]) / 2.0, (mouth[0][1] + mouth[1][1]) / 2.0)
    run = (mouth_mid[0] - bottom_mid[0], mouth_mid[1] - bottom_mid[1])
    length = math.hypot(*run) or 1.0
    ux, uy = run[0] / length, run[1] / length
    cache: dict[tuple[int, int], bool] = {}

    def ok(i: int, j: int) -> bool:
        if (i, j) not in cache:
            cache[(i, j)] = free((x0 + i * PASS_STEP, y0 + j * PASS_STEP))
        return cache[(i, j)]

    def cell_of(p: Point) -> tuple[int, int]:
        return int(round((p[0] - x0) / PASS_STEP)), int(round((p[1] - y0) / PASS_STEP))

    ## start: free points in the lowland just beyond the ramp's bottom edge
    start = []
    for k in range(-20, 21):
        for back in (40.0, 60.0, 80.0, 100.0):
            p = (bottom_mid[0] - ux * back + uy * k * 4.0, bottom_mid[1] - uy * back - ux * k * 4.0)
            c = cell_of(p)
            if 0 <= c[0] < cols and 0 <= c[1] < rows and not point_in_poly(p, plateau) and ok(*c):
                start.append(c)
    seen = set(start)
    queue = list(start)
    while queue:
        i, j = queue.pop()
        p = (x0 + i * PASS_STEP, y0 + j * PASS_STEP)
        if point_in_poly(p, plateau) and seg_distance(p, *mouth) > radius + 30.0:
            return True
        for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ni, nj = i + di, j + dj
            if 0 <= ni < cols and 0 <= nj < rows and (ni, nj) not in seen and ok(ni, nj):
                seen.add((ni, nj))
                queue.append((ni, nj))
    return False


def gate(ramp: list[Point], mouth_index: int, obstacles: list[list[Point]], plateau: list[Point]):
    """Pick the Wall line across the ramp (decision 2026-12-02: 2–3 Walls). Candidates: every
    straight row / column, and 4-connected staircases at several depths. A full line must stop
    the Hunter (r - MARGIN); preferred is a line whose full build still leaves a Runner gap at an
    end (r + MARGIN passes), so a closed gate keeps the Hunter out and the Runners can still leave.
    Returns (axis, cells, door) — door = the cell to leave free, None when a full line already
    leaves the Runner gap."""
    terrain: dict = {}

    def through(walls, radius):
        return passable(ramp, mouth_index, walls, radius, obstacles, plateau, terrain)

    if not through([], HUNTER_RADIUS + MARGIN):
        raise ValueError("the open ramp is too narrow for the Hunter")
    candidates = {}
    for axis_name, walls, depth in straight_lines(ramp, mouth_index):
        candidates.setdefault(tuple(walls), (axis_name, walls, depth, 0))
    run = math.hypot(*(lambda m0, m1, b0, b1: ((b0[0] + b1[0] - m0[0] - m1[0]) / 2.0,
                                                  (b0[1] + b1[1] - m0[1] - m1[1]) / 2.0))(
        ramp[mouth_index], ramp[(mouth_index + 1) % len(ramp)],
        ramp[(mouth_index + 2) % len(ramp)], ramp[(mouth_index + 3) % len(ramp)]))
    for step in range(3, 18):
        fraction = step / 20.0
        axis_name, walls, _ = stair_line(ramp, mouth_index, fraction)
        if walls:
            candidates.setdefault(tuple(walls), (axis_name, walls, fraction * run, 1))
    scored = []
    for axis_name, walls, depth, kind in candidates.values():
        if len(walls) < 2 or len(walls) > 3:
            continue
        if through(walls, HUNTER_RADIUS - MARGIN):
            continue  # a full line must stop the Hunter
        runner_gap = through(walls, RUNNER_RADIUS + MARGIN)
        door = None
        if not runner_gap:
            ## The door: one cell to leave free that lets a Runner out but not the Hunter in.
            ## The middle of an L-shaped staircase only opens a corner point, so every cell is
            ## checked; chain ends first.
            for cell in [walls[0], walls[-1]] + walls[1:-1]:
                rest = [c for c in walls if c != cell]
                if through(rest, RUNNER_RADIUS + MARGIN) and not through(rest, HUNTER_RADIUS - MARGIN):
                    door = cell
                    break
            if door is None:
                continue
        scored.append(((not runner_gap, kind, len(walls), depth), axis_name, walls, door))
    if not scored:
        raise ValueError("no 2–3 Wall line across the ramp stops the Hunter and lets Runners out")
    scored.sort(key=lambda entry: entry[0])
    _, axis_name, walls, door = scored[0]
    return axis_name, walls, door


def body_block(name: str) -> str:
    return f'[node name="{name}" type="StaticBody2D" parent="Obstacles"]\ncollision_layer = 2\ncollision_mask = 0\n\n'


def shape_block(parent: str, index: int, poly: list[Point]) -> str:
    return f'[node name="Part{index}" type="CollisionPolygon2D" parent="Obstacles/{parent}"]\n{poly_line(poly)}\n\n'


def main(map_name: str = "volcano") -> None:
    scene = scene_of(map_name)
    with open(scene, encoding="utf-8", newline="") as handle:
        text = handle.read()
    header, blocks = split_blocks(text)
    # drop previously generated bodies (and their parts)
    kept = []
    for block in blocks:
        name, parent = block_name(block)
        top = parent.split("/")[1] if parent.startswith("Obstacles/") else (name if parent == "Obstacles" else "")
        if any(top.startswith(p) for p in GENERATED_PREFIXES) and top[len(top.rstrip("0123456789")):].isdigit():
            continue
        kept.append(block)
    blocks = kept
    data = load_map(map_name)
    plateaus = {}
    ramps = {}
    for index, part in enumerate(data.plateaus(), start=1):
        if part.name != f"Plateau{index}":
            raise SystemExit(f"Plateaus/ must hold Plateau1..N in order (found {part.name} at {index})")
        plateaus[index] = part.to_map(part.polygons["Top"])
        ramps[index] = part.to_map(part.polygons["Ramp"])
    ## blockers that stay (map border) and the parts' bodies (lava, spire) for the door check
    static_obstacles = list(data.hazards())
    for block in blocks:
        name, parent = block_name(block)
        if parent.startswith("Obstacles/") and "polygon = " in block:
            static_obstacles.append(block_polygon(block))
    generated = []
    gate_meta = {}
    for index in sorted(ramps):
        ramp, plateau = ramps[index], plateaus[index]
        m = mouth_of(ramp, plateau)
        mouth = (ramp[m], ramp[(m + 1) % len(ramp)])
        rim = rim_pieces(plateau, mouth)
        generated.append(body_block(f"Cliff{index}") + "".join(shape_block(f"Cliff{index}", i, p) for i, p in enumerate(rim)))
        band = band_pieces(plateau, mouth, ramp)
        generated.append(body_block(f"Band{index}") + "".join(shape_block(f"Band{index}", i, p) for i, p in enumerate(band)))
        rail = rails(ramp, m)
        generated.append(body_block(f"Rail{index}") + "".join(shape_block(f"Rail{index}", i, p) for i, p in enumerate(rail)))
        axis, cells, door = gate(ramp, m, rim + band + rail + static_obstacles, plateau)
        gate_meta[index] = (axis, cells, door)
        print(f"Ramp{index}: band {len(band)} parts, gate {axis} of {len(cells)} walls {cells}, "
              f"door {door if door else 'not needed (Runner gap at the end)'}")
    # insert generated bodies right before the Spawns node, write gate metadata on the plateaus
    out_blocks = []
    for block in blocks:
        name, parent = block_name(block)
        if name == "Spawns" and parent in ("", "."):  # after the Obstacles block and its children
            out_blocks.extend(generated)
        if parent == "Plateaus" and name.startswith("Plateau"):
            index = int(name.removeprefix("Plateau"))
            block = re.sub(r"(?m)^metadata/gate_(cells|axis|door|runner_gap) = .*\n", "", block)
            if index in gate_meta:
                axis, cells, door = gate_meta[index]
                cell_list = ", ".join(f"Vector2i({x}, {y})" for x, y in cells)
                door_text = f"Vector2i({door[0]}, {door[1]})" if door else "Vector2i(-1, -1)"
                block = (block.rstrip("\n") + f'\nmetadata/gate_axis = "{axis}"\nmetadata/gate_cells = [{cell_list}]'
                         + f'\nmetadata/gate_door = {door_text}\n\n')
        out_blocks.append(block)
    body = "".join(b if b.endswith("\n\n") else b.rstrip("\n") + "\n\n" for b in out_blocks)
    with open(scene, "w", encoding="utf-8", newline="") as handle:
        handle.write(header + body.rstrip("\n") + "\n")
    print(f"written -> {scene}")


if __name__ == "__main__":
    main(*sys.argv[1:2])
