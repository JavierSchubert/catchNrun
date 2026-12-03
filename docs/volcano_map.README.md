# Volcano map

The default match arena since WP-38 (2026-12-02): a lava lowland with four plateaus. Runners climb a plateau over its ramp and seal the ramp with Walls. Once the gate is built, the Hunter cannot follow, but the Runners can still get out through a one-cell door.

## 1. Files

| What | Where |
| --- | --- |
| Scene + script (`VolcanoMap`) | `game/maps/volcano_map/volcano_map.{tscn,gd}` |
| Art | `assets/sprites/maps/volcano_map/map.png` (1536×1024, shown ×2.5 since the rescale 2026-12-02; was ×4) |
| Bounds (single source of truth) | `src/maps/plateau_map.gd` (`PlateauMap.WORLD_BOUNDS`, `MAP_ORIGIN`); `Unit.MAP_BOUNDS` reads it |
| Derived terrain generator | `tools/volcano_map_terrain.py` |
| Overlay check (shapes over the art) | `tools/volcano_map_overlay.py` → `build/reports/volcano_map_overlay.png` |
| Test | `tests/maps/volcano_map_test.tscn` |

## 2. Coordinates

- The scene is authored in its own coordinates, **0..3840 × 0..2560** (`Artwork` = `map.png`, `scale ×2.5`, `centered = false`).
- `match.tscn` instances it at **`PlateauMap.MAP_ORIGIN` = (−1920, −1280)**, so world (0, 0) is the map centre and `Unit.MAP_BOUNDS = Rect2(−1920, −1280, 3840, 2560)`.
- Camera, minimap, build grid, vision / fog and the unit clamp all read those bounds.
- The build grid (**64 px** cells, `ConstructionManager.CELL_SIZE`; 48 before the rescale) starts at the map's top-left corner, so a build cell `(x, y)` covers map-local `[64x, 64x + 64) × [64y, 64y + 64)`.
- Every `VolcanoMap` getter returns **world** positions.

## 3. Nodes

| Node | Type | Meaning |
| --- | --- | --- |
| `Obstacles/Cliff1…4` | StaticBody2D, layer `obstacle` (2) | **generated**: 16 px rim along each plateau outline, open at the ramp mouth |
| `Obstacles/Band1…4` | StaticBody2D, layer 2 | **generated**: 80 px band outside the rim and 80 px straight down under the south-facing rim (the visible cliff face), ramp kept clear |
| `Obstacles/Rail1…4` | StaticBody2D, layer 2 | **generated**: the ramp's side rails, so a ramp is only entered from its bottom |
| `Obstacles/Hazard0…4` | StaticBody2D, layer 2 | lava pools and the lava spire in the centre |
| `Obstacles/North/South/West/East` | StaticBody2D, layer 2 | map border |
| `Plateaus/Plateau1…4` | Area2D, layer 0 (data) | walkable plateau tops (`plateau_at`, `plateau_point`) |
| `Ramps/Ramp1…4` | Area2D, layer 0 (data) | the stairs; metadata `gate_cells`, `gate_axis`, `gate_door` (generated) |
| `Spawns/Player1…4`, `Spawns/Hunter` | Marker2D | Runner spawns (more players share them in a small ring) and the Hunter spawn |
| `ShopSpot` | Marker2D | Item Shop centre, south of the lava spire |
| `Loot` | Marker2D | reserved for resource deposits (WP-29) |

Units collide with `obstacle | building`, and `PlacementValidator` rejects footprints on `obstacle`, so nothing walks or builds on cliffs, bands, rails, posts or lava. **Building is allowed everywhere else**, in the lowland and on the plateaus (decision 2026-12-02).

To change the terrain, edit the `Plateaus` / `Ramps` polygons (the only hand-maintained terrain, traced over the art; a ramp's mouth edge must use two plateau vertices) in the editor, then run `python tools/volcano_map_terrain.py` (idempotent, ~25 s) and look at the overlay. The tool refuses a ramp whose open stairs are too narrow for the Hunter or whose gate would not work. Ramp 4 was re-traced on 2026-12-02: the delivered polygon covered only the upper half of the stairs.

## 4. Body sizes and the base door

Rescaled on 2026-12-02 (user decision: a ramp should be sealed with 2–3 Walls, the figures bigger relative to the map).

| | Value |
| --- | --- |
| Build cell / Wall | **64 px** (1×1); Towers / Mines 128 px, Item Shop 192 px |
| Runner body radius | **22** (`balance/units/runner.tres` `body_radius`), 44 px wide |
| Hunter body radius | **40** (`balance/units/hunter.tres`), 80 px wide; melee range **100** (keeps the old 38 px gap between bodies) |
| Sprite / weapon / name / health bar | scale with `body_radius / 16` (`Unit._apply_body_size`) |

**The gate:**
- Each ramp has a generated gate of **2 Walls** (`VolcanoMap.gate_cells`): a row on ramp 1, 4-connected staircases on the diagonal ramps 2–4 (consecutive cells share an edge).
- A gate line never fills the ramp completely. At its ends less than one cell (< 64 px) stays free: too narrow for the Hunter (80 px), wide enough for a Runner (44 px) on some ramps.

**What `tools/volcano_map_terrain.py` checks geometrically for every ramp:**
- The open ramp lets the Hunter through.
- The full gate stops him.
- Runners can still get out: either through the end gap of the full gate (ramp 4), or through the **door** `VolcanoMap.gate_door`. That is the one gate cell to leave free (ramps 1–3), so a **single Wall in the right spot** already keeps the Hunter out.
- The check is a circle flood fill, with a 4 px margin on both body sizes.
- Not every free cell is a door: leaving out the middle of an L-shaped staircase only opens a corner point.

**Probed on real physics** (every single missing gate cell): the Hunter never got up. Forgetting one Wall is therefore not a security hole; he can still break Walls.

The cliff band keeps the Hunter away from the rim, so his melee never reaches structures standing on the plateau.

## 5. Spawns and shop

- Runners spawn on `Spawns/Player1…4`, the Hunter on `Spawns/Hunter` (`match.gd _position_for`).
- In the sandbox, the Runner takes the spawn furthest from the Hunter's (> 500 px, outside his acquisition range).
- The Item Shop stands on `ShopSpot`: the map centre is the lava spire.
- **Sanctuary** (WP-39): a 300 px circle around the shop, drawn as a faint cyan ring on the ground. The Hunter regenerates ×10 there while out of combat, and nothing can be built in it. 300 px stays clear of the plateau 4 cliff band (~270 px north of `ShopSpot`, the ring touches only the band, not the plateau top at ~335 px).

## 6. Tests

`tests/maps/volcano_map_test` loads the map on real Godot physics and checks:

- Every obstacle body is on the `obstacle` layer, and the art covers exactly `Unit.MAP_BOUNDS`.
- The shop spot and all spawns are free lowland, even for the Hunter's body.
- Every gate cell is placeable for a Wall.
- Reachability, as a flood fill from the shop over circle-shaped bodies (step 8 px):
  - open map → both bodies reach every plateau
  - all gates built → the Hunter reaches no plateau (Runners may pass the end gaps)
  - gates built with their `gate_door` left free → the Runner reaches every plateau, the Hunter none

## 7. Camera

Mouse wheel zooms between **0.5×** (far out: a whole plateau with its surroundings) and **1.5×**, 10 % per notch, eased, towards the cursor (the world point under the mouse stays put). Wheel over UI lists never zooms (`game/camera/match_camera.gd`, `tests/camera/camera_zoom_test`).

## 8. Open

- **Pathfinding** (WP-26 + terrain addition): movement is still a straight line. A click from the lowland onto a plateau slides along the cliff band, and the Hunter bot does not find ramps yet.
- **No high-ground vision:** plateaus do not change vision ranges.
- **Hunter sanctuary** around the shop (WP-39).
