"""Offline WP-19 checks — grid pathfinding around structures (no Godot).

Static checks on the GDScript wiring plus a small Python port of the NavGrid math
(cell mapping, solid footprints, A* with DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES,
snap-to-walkable, collinear removal, string pull with tapered clearance).

Run:  python -m pytest tools/test/test_wp19_nav.py -q
  or: python tools/test/test_wp19_nav.py
"""

from __future__ import annotations

import heapq
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

CELL = 48.0
MAP_POS = (-2560.0, -1792.0)
MAP_SIZE = (5120.0, 3584.0)
CLEARANCE = 15.0


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


# --- static wiring ----------------------------------------------------------------------


def test_nav_grid_api() -> None:
    src = _read("src/navigation/nav_grid.gd")
    assert "class_name NavGrid" in src
    assert "AStarGrid2D.new()" in src
    assert "DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES" in src
    for name in (
        "static func register",
        "static func unregister",
        "static func active",
        "static func mark_dirty",
        "func find_path",
        "func nearest_walkable_cell",
        "func segment_clear",
        "static func remove_collinear",
        "func repath_active_orders",
    ):
        assert name in src, name
    # update() keeps solids when the region is unchanged, so the rebuild must clear them.
    assert "fill_solid_region(astar.region, false)" in src
    assert 'get_nodes_in_group("buildings")' in src
    assert 'get_nodes_in_group("item_shop")' in src
    assert 'get_nodes_in_group("units")' in src
    assert "cells_in_footprint" in src
    assert "get_id_path(start, goal, true)" in src
    assert "is_server()" in src


def test_navigation_paths_uses_nav_grid_with_fallback() -> None:
    src = _read("src/navigation/navigation_paths.gd")
    assert "NavGrid.active()" in src
    assert "nav.find_path(from, to)" in src
    assert "PackedVector2Array([to])" in src


def test_movement_stores_destination_and_repaths() -> None:
    src = _read("src/navigation/movement.gd")
    assert "_destination = to" in src
    assert "func repath(from: Vector2)" in src
    assert "order_move(from, _destination)" in src
    assert "func path_points()" in src


def test_registration_and_dirty_hooks() -> None:
    cm = _read("src/construction/construction_manager.gd")
    assert "NavGrid.register(grid)" in cm
    assert "NavGrid.unregister(grid)" in cm
    building = _read("src/buildings/building.gd")
    assert building.count("NavGrid.mark_dirty()") == 2
    ready = building.split("func _ready() -> void:", 1)[1].split("\nfunc ", 1)[0]
    assert "NavGrid.mark_dirty()" in ready
    exit_tree = building.split("func _exit_tree() -> void:", 1)[1].split("\nfunc ", 1)[0]
    assert "NavGrid.mark_dirty()" in exit_tree


def test_headless_test_and_runner() -> None:
    gd = _read("tests/navigation/nav_grid_test.gd")
    for name in ("_test_single_wall", "_test_l_shape", "_test_closed_box", "_test_repath_after_change"):
        assert name in gd, name
    assert 'print("PASS: nav grid")' in gd
    tscn = _read("tests/navigation/nav_grid_test.tscn")
    ext = tscn.count("[ext_resource")
    sub = tscn.count("[sub_resource")
    assert f"load_steps={ext + sub + 1}" in tscn
    ps1 = _read("scripts/test/nav_grid_test.ps1")
    assert "res://tests/navigation/nav_grid_test.tscn" in ps1


# --- Python port of the grid math -------------------------------------------------------


class Grid:
    def __init__(self, cols: int, rows: int, origin=(0.0, 0.0), cell=CELL) -> None:
        self.cols, self.rows, self.origin, self.cell = cols, rows, origin, cell
        self.solid: set[tuple[int, int]] = set()

    def world_to_cell(self, p):
        return (math.floor((p[0] - self.origin[0]) / self.cell), math.floor((p[1] - self.origin[1]) / self.cell))

    def center(self, c):
        return (self.origin[0] + (c[0] + 0.5) * self.cell, self.origin[1] + (c[1] + 0.5) * self.cell)

    def in_bounds(self, c) -> bool:
        return 0 <= c[0] < self.cols and 0 <= c[1] < self.rows

    def is_solid(self, c) -> bool:
        return self.in_bounds(c) and c in self.solid

    def add_footprint(self, anchor, size) -> None:
        for y in range(size[1]):
            for x in range(size[0]):
                self.solid.add((anchor[0] + x, anchor[1] + y))

    def clamp(self, c):
        return (min(max(c[0], 0), self.cols - 1), min(max(c[1], 0), self.rows - 1))

    def neighbors(self, c):
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                n = (c[0] + dx, c[1] + dy)
                if not self.in_bounds(n) or n in self.solid:
                    continue
                if dx != 0 and dy != 0:
                    # ONLY_IF_NO_OBSTACLES: both orthogonal neighbours must be free.
                    if (c[0] + dx, c[1]) in self.solid or (c[0], c[1] + dy) in self.solid:
                        continue
                yield n, (math.sqrt(2) if dx and dy else 1.0)

    def astar(self, start, goal):
        """A* with octile heuristic; partial path to the closest node when unreachable."""

        def h(c):
            dx, dy = abs(c[0] - goal[0]), abs(c[1] - goal[1])
            return max(dx, dy) + (math.sqrt(2) - 1) * min(dx, dy)

        open_heap = [(h(start), 0.0, start)]
        came = {start: None}
        g = {start: 0.0}
        closest = start
        while open_heap:
            _, cost, cur = heapq.heappop(open_heap)
            if cost > g[cur]:
                continue
            if h(cur) < h(closest):
                closest = cur
            if cur == goal:
                closest = cur
                break
            for n, step in self.neighbors(cur):
                ng = cost + step
                if ng < g.get(n, math.inf):
                    g[n] = ng
                    came[n] = cur
                    heapq.heappush(open_heap, (ng + h(n), ng, n))
        path = []
        node = closest
        while node is not None:
            path.append(node)
            node = came[node]
        return path[::-1]

    def nearest_walkable(self, c, near):
        origin = self.clamp(c)
        if origin not in self.solid:
            return origin
        for ring in range(1, max(self.cols, self.rows) + 1):
            best, best_d = None, math.inf
            for dy in range(-ring, ring + 1):
                for dx in range(-ring, ring + 1):
                    if abs(dx) != ring and abs(dy) != ring:
                        continue
                    n = (origin[0] + dx, origin[1] + dy)
                    if not self.in_bounds(n) or n in self.solid:
                        continue
                    cc = self.center(n)
                    d = (cc[0] - near[0]) ** 2 + (cc[1] - near[1]) ** 2
                    if d < best_d:
                        best, best_d = n, d
            if best is not None:
                return best
        return None

    def box_touches_solid(self, p, r) -> bool:
        lo = self.world_to_cell((p[0] - r, p[1] - r))
        hi = self.world_to_cell((p[0] + r, p[1] + r))
        return any(self.is_solid((x, y)) for y in range(lo[1], hi[1] + 1) for x in range(lo[0], hi[0] + 1))

    def segment_clear(self, a, b) -> bool:
        length = math.dist(a, b)
        samples = max(math.ceil(length / (self.cell * 0.25)), 1)
        for k in range(samples + 1):
            t = k / samples
            p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
            r = min(CLEARANCE, math.dist(p, a), math.dist(p, b))
            if self.box_touches_solid(p, r):
                return False
        return True

    def find_path(self, frm, to):
        start = self.nearest_walkable(self.world_to_cell(frm), frm)
        goal = self.nearest_walkable(self.world_to_cell(to), to)
        ids = self.astar(start, goal)
        last = ids[-1]
        final = to
        if last != goal or self.is_solid(self.world_to_cell(to)):
            tl = (self.origin[0] + last[0] * self.cell, self.origin[1] + last[1] * self.cell)
            m = CLEARANCE + 1.0
            final = (
                min(max(to[0], tl[0] + m), tl[0] + self.cell - m),
                min(max(to[1], tl[1] + m), tl[1] + self.cell - m),
            )
        corners = remove_collinear(ids)
        snapped = self.clamp(self.world_to_cell(frm)) != start
        pts = [frm] + [self.center(c) for i, c in enumerate(corners) if i > 0 or snapped]
        if len(pts) > 1 and len(corners) > 1:
            pts[-1] = final
        else:
            pts.append(final)
        out, i = [], 0
        while i < len(pts) - 1:
            j = len(pts) - 1
            while j > i + 1 and not self.segment_clear(pts[i], pts[j]):
                j -= 1
            out.append(pts[j])
            i = j
        return out


def remove_collinear(ids):
    if len(ids) <= 2:
        return list(ids)
    out = [ids[0]]
    for i in range(1, len(ids) - 1):
        d0 = (ids[i][0] - ids[i - 1][0], ids[i][1] - ids[i - 1][1])
        d1 = (ids[i + 1][0] - ids[i][0], ids[i + 1][1] - ids[i][1])
        if d0 != d1:
            out.append(ids[i])
    out.append(ids[-1])
    return out


def _crosses_solid(grid: Grid, frm, path) -> bool:
    prev = frm
    start_cell = grid.world_to_cell(frm)
    for p in path:
        samples = max(math.ceil(math.dist(prev, p) / 4.0), 1)
        for k in range(samples + 1):
            t = k / samples
            q = (prev[0] + (p[0] - prev[0]) * t, prev[1] + (p[1] - prev[1]) * t)
            c = grid.world_to_cell(q)
            if c == start_cell and grid.is_solid(c):
                continue
            if grid.is_solid(c):
                return True
        prev = p
    return False


def test_match_grid_dimensions() -> None:
    cols, rows = int(MAP_SIZE[0] / CELL), int(MAP_SIZE[1] / CELL)
    assert (cols, rows) == (106, 74)
    g = Grid(cols, rows, MAP_POS)
    assert g.world_to_cell(MAP_POS) == (0, 0)
    assert g.center((0, 0)) == (MAP_POS[0] + 24.0, MAP_POS[1] + 24.0)
    # AStarGrid2D point position = offset + id * cell_size with offset = origin + half cell.
    assert g.world_to_cell(g.center((53, 37))) == (53, 37)


def test_open_grid_is_one_segment() -> None:
    g = Grid(24, 16)
    frm, to = g.center((2, 2)), g.center((20, 12))
    assert g.find_path(frm, to) == [to]


def test_path_around_single_wall() -> None:
    g = Grid(24, 16)
    g.add_footprint((10, 3), (1, 10))
    frm, to = g.center((4, 8)), g.center((16, 8))
    path = g.find_path(frm, to)
    assert len(path) >= 2
    assert path[-1] == to
    assert not _crosses_solid(g, frm, path)
    assert any(p[1] < 3 * CELL or p[1] > 13 * CELL for p in path)


def test_path_around_l_shape() -> None:
    g = Grid(24, 16)
    g.add_footprint((10, 3), (1, 8))
    g.add_footprint((4, 10), (6, 1))
    frm, to = g.center((7, 7)), g.center((14, 13))
    path = g.find_path(frm, to)
    assert path[-1] == to
    assert not _crosses_solid(g, frm, path)
    length = sum(math.dist(a, b) for a, b in zip([frm] + path[:-1], path))
    assert length > math.dist(frm, to) + 1.0


def test_closed_box_returns_closest_point() -> None:
    g = Grid(24, 16)
    g.add_footprint((14, 4), (5, 1))
    g.add_footprint((14, 8), (5, 1))
    g.add_footprint((14, 5), (1, 3))
    g.add_footprint((18, 5), (1, 3))
    frm, to = g.center((4, 6)), g.center((16, 6))
    path = g.find_path(frm, to)
    last = path[-1]
    inside = 14 * CELL <= last[0] < 19 * CELL and 4 * CELL <= last[1] < 9 * CELL
    assert not inside
    assert math.dist(last, to) <= 3.5 * CELL
    assert not _crosses_solid(g, frm, path)


def test_target_in_solid_snaps_to_walkable() -> None:
    g = Grid(24, 16)
    g.add_footprint((10, 3), (1, 10))
    frm, to = g.center((4, 8)), g.center((10, 8))
    path = g.find_path(frm, to)
    assert not g.is_solid(g.world_to_cell(path[-1]))
    assert math.dist(path[-1], to) <= 1.5 * CELL


def test_repath_after_removal_goes_straight() -> None:
    g = Grid(24, 16)
    g.add_footprint((10, 3), (1, 10))
    frm, to = g.center((4, 8)), g.center((16, 8))
    assert len(g.find_path(frm, to)) >= 2
    g.solid.clear()
    assert g.find_path(frm, to) == [to]


def test_no_corner_cutting_diagonal() -> None:
    g = Grid(6, 6)
    g.add_footprint((2, 2), (1, 1))
    ns = dict(g.neighbors((1, 1)))
    assert (2, 2) not in ns  # the diagonal itself is solid
    g.solid = {(2, 1)}
    ns = dict(g.neighbors((1, 1)))
    assert (2, 2) not in ns  # orthogonal blocker forbids the diagonal
    assert (1, 2) in ns


def test_remove_collinear() -> None:
    ids = [(0, 0), (1, 0), (2, 0), (3, 1), (4, 2), (4, 3)]
    assert remove_collinear(ids) == [(0, 0), (2, 0), (4, 2), (4, 3)]


def _main() -> int:
    tests = [v for k, v in sorted(globals().items()) if k.startswith("test_") and callable(v)]
    failed = 0
    for fn in tests:
        try:
            fn()
            print(f"PASS {fn.__name__}")
        except AssertionError as exc:
            failed += 1
            print(f"FAIL {fn.__name__}: {exc}")
    print(f"{len(tests) - failed}/{len(tests)} passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(_main())
